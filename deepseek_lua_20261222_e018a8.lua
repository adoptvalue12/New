-- language: Luau, file: Baka.lua, target: Delta Executor (mobile + PC)
-- logger remotes -> remotes_log.txt, spoof via remotes_spoof.txt, UI, bypass Adonis sans getgc.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local CoreGui = game:GetService("CoreGui")
local StarterPlayer = game:GetService("StarterPlayer")
local LocalPlayer = Players.LocalPlayer

local LOG_FILE   = "remotes_log.txt"
local SPOOF_FILE = "remotes_spoof.txt"
local MAX_VIEW   = 80

local genv = (type(getgenv) == "function" and getgenv()) or {}

-- ============ cleanup précédent ============
if genv.__DeltaRemoteLoggerUI then
    pcall(function() genv.__DeltaRemoteLoggerUI:Destroy() end)
    genv.__DeltaRemoteLoggerUI = nil
end
if genv.__smith_restore_namecall then
    pcall(genv.__smith_restore_namecall)
    genv.__smith_restore_namecall = nil
end
if genv.__smith_restore_getmetatable then
    pcall(genv.__smith_restore_getmetatable)
    genv.__smith_restore_getmetatable = nil
end

-- ============ état ============
local State = {
    enabled = true,
    entries = {},
    total = 0,
    filter = "",
}
local queue = {}
local blockedRemotes = {}
local pushEntry

-- ============ spoof table ============
local SPOOF = {}
if type(isfile) == "function" and type(readfile) == "function" then
    local ok, exists = pcall(isfile, SPOOF_FILE)
    if ok and exists then
        local ok2, data = pcall(readfile, SPOOF_FILE)
        if ok2 and type(data) == "string" and #data > 0 then
            local fn = loadstring("return " .. data)
            if fn then
                local ok3, tbl = pcall(fn)
                if ok3 and type(tbl) == "table" then SPOOF = tbl end
            end
        end
    end
end

-- ============ helpers ============
local function lower(s)
    return string.lower(tostring(s))
end

local function pathOf(inst, depth)
    local parts = {}
    local cur = inst
    for i = 1, (depth or 5) do
        if not cur then break end
        parts[#parts + 1] = tostring(cur.Name)
        cur = cur.Parent
    end
    return table.concat(parts, "/")
end

local function isAdonisPath(inst)
    local p = lower(pathOf(inst, 6))
    return p:find("adonis", 1, true) ~= nil
        or p:find("anti cheat", 1, true) ~= nil
        or p:find("anticheat", 1, true) ~= nil
        or p:find("anti_cheat", 1, true) ~= nil
end

local DETECT_MARKERS = {
    "namecallinstance",
    "fireserver function hooks detected",
    "invokeserver function hooks detected",
    "function hooks detected",
    "adonis anti cheat",
    "namecallinstance detector",
}

local function containsDetectValue(v, depth, counter)
    depth = depth or 0
    counter = counter or { n = 0 }
    if depth > 2 or counter.n > 60 then return false end
    local t = typeof(v)
    if t == "string" then
        local l = string.lower(v)
        for i = 1, #DETECT_MARKERS do
            if l:find(DETECT_MARKERS[i], 1, true) then return true end
        end
    elseif t == "table" then
        for _, val in pairs(v) do
            counter.n = counter.n + 1
            if counter.n > 60 then break end
            if containsDetectValue(val, depth + 1, counter) then return true end
        end
    end
    return false
end

local function applySpoof(remote, args)
    local entry = SPOOF[remote.Name] or SPOOF[pathOf(remote, 6)]
    if not entry then return args, nil end
    local newArgs = entry.args or args
    return newArgs, entry.returnValue
end

local function serialize(v, depth)
    depth = depth or 0
    if depth > 3 then return "..." end
    local t = typeof(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
    if t == "Instance" then
        local ok, p = pcall(function() return v:GetFullName() end)
        return ok and p or tostring(v)
    end
    if t == "Vector3" or t == "CFrame" or t == "Color3" then return tostring(v) end
    if t == "table" then
        local parts = {}
        for k, val in pairs(v) do
            parts[#parts + 1] = string.format("[%s]=%s", serialize(k, depth + 1), serialize(val, depth + 1))
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return tostring(v)
end

-- ============ capture metatable originale + spoof getmetatable ============
local rawMt = getrawmetatable(game)
local origNamecall = rawMt.__namecall
local origIndex = rawMt.__index
local origNewindex = rawMt.__newindex

local fakeMt = {}
pcall(function()
    for k, v in next, rawMt do fakeMt[k] = v end
end)
fakeMt.__namecall = origNamecall
fakeMt.__index = origIndex
fakeMt.__newindex = origNewindex

local oldGetMetatable
if type(hookfunction) == "function" then
    local ok, result = pcall(hookfunction, getmetatable, function(target)
        if target == game or typeof(target) == "Instance" then
            return fakeMt
        end
        if oldGetMetatable then
            return oldGetMetatable(target)
        end
        return nil
    end)
    if ok and result then
        oldGetMetatable = result
        genv.__smith_restore_getmetatable = function()
            pcall(hookfunction, getmetatable, oldGetMetatable)
        end
    end
end

-- ============ neutralisation Adonis client (léger, sans getgc) ============
local function neutralizeAdonisClient()
    local roots = {
        LocalPlayer:FindFirstChild("PlayerScripts"),
        StarterPlayer:FindFirstChild("StarterPlayerScripts"),
        StarterPlayer:FindFirstChild("StarterCharacterScripts"),
        ReplicatedStorage,
        ReplicatedFirst,
    }
    for _, root in ipairs(roots) do
        if root then
            local ok, children = pcall(function() return root:GetChildren() end)
            if ok and children then
                for _, d in ipairs(children) do
                    local n = lower(d.Name)
                    if n:find("adonis") or n:find("anticheat") or n:find("anti cheat") or n:find("anti_cheat") then
                        pcall(function()
                            if d:IsA("LocalScript") or d:IsA("ModuleScript") or d:IsA("Folder") then
                                d:Destroy()
                            end
                        end)
                    end
                end
            end
        end
    end
end

-- ============ hook __namecall ============
local function installHook()
    if type(hookmetamethod) ~= "function" then return false end
    local nc = (type(newcclosure) == "function" and newcclosure) or function(f) return f end

    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", nc(function(self, ...)
        local method = getnamecallmethod()

        -- bloque Kick sur LocalPlayer (Adonis client kick)
        if method == "Kick" then
            if self == LocalPlayer then
                return nil
            end
            return oldNamecall(self, ...)
        end

        if method ~= "FireServer" and method ~= "InvokeServer" then
            return oldNamecall(self, ...)
        end

        local argc = select("#", ...)
        local args = {...}

        -- bloque remotes Adonis + rapports de détection
        if blockedRemotes[self] or isAdonisPath(self) then
            return
        end
        for i = 1, argc do
            if containsDetectValue(args[i], 0) then
                return
            end
        end

        local spoofedArgs, spoofReturn = applySpoof(self, args)
        local didSpoof = (spoofedArgs ~= args) or (spoofReturn ~= nil)

        if State.enabled then
            queue[#queue + 1] = {
                remote = self,
                method = method,
                args = spoofedArgs,
                spoofed = didSpoof,
            }
            State.total = State.total + 1
        end

        if method == "FireServer" then
            return oldNamecall(self, table.unpack(spoofedArgs, 1, argc))
        else
            local ret = oldNamecall(self, table.unpack(spoofedArgs, 1, argc))
            if spoofReturn ~= nil then return spoofReturn end
            return ret
        end
    end))

    genv.__smith_restore_namecall = function()
        pcall(function() hookmetamethod(game, "__namecall", oldNamecall) end)
    end
    return true
end

-- backup: hook la méthode Kick directement si possible
pcall(function()
    local kickFn = LocalPlayer.Kick
    if type(kickFn) == "function" and type(hookfunction) == "function" then
        local oldKick = hookfunction(kickFn, function() return end)
        genv.__smith_old_kick = oldKick
    end
end)

-- ============ flush queue -> fichier + UI ============
local flushBusy = false
local function flushQueue()
    if flushBusy or #queue == 0 then return end
    flushBusy = true
    local batch = queue
    queue = {}

    local lines = {}
    local now = os.date("%H:%M:%S")
    local entries = {}

    for i = 1, #batch do
        local item = batch[i]
        local path = "?"
        pcall(function() path = item.remote:GetFullName() end)
        local argsStr = serialize(item.args)
        local line = string.format("[%s] %s:%s | %s | spoof=%s",
            now, path, item.method, argsStr, tostring(item.spoofed))
        lines[#lines + 1] = line
        entries[#entries + 1] = {
            t = now,
            name = path,
            method = item.method,
            args = argsStr,
            spoofed = item.spoofed,
        }
    end

    if #lines > 0 and type(appendfile) == "function" then
        pcall(appendfile, LOG_FILE, table.concat(lines, "\n") .. "\n")
    end

    for i = 1, #entries do
        local e = entries[i]
        table.insert(State.entries, 1, e)
        if #State.entries > MAX_VIEW then
            State.entries[#State.entries] = nil
        end
        if pushEntry then pushEntry(e) end
    end

    flushBusy = false
end

-- ============ UI ============
local C = {
    bg      = Color3.fromRGB(18, 18, 22),
    panel   = Color3.fromRGB(26, 26, 32),
    panel2  = Color3.fromRGB(34, 34, 42),
    stroke  = Color3.fromRGB(52, 52, 64),
    text    = Color3.fromRGB(232, 232, 240),
    dim     = Color3.fromRGB(140, 140, 160),
    accent  = Color3.fromRGB(120, 90, 255),
    accent2 = Color3.fromRGB(90, 180, 255),
    ok      = Color3.fromRGB(90, 220, 140),
    warn    = Color3.fromRGB(255, 180, 90),
}

local function mk(inst, props, children)
    local obj = Instance.new(inst)
    for k, v in pairs(props or {}) do obj[k] = v end
    for _, c in ipairs(children or {}) do c.Parent = obj end
    return obj
end

local function corner(parent, r)
    return mk("UICorner", { CornerRadius = UDim.new(0, r or 8), Parent = parent })
end

local function stroke(parent, col, thick)
    return mk("UIStroke", {
        Color = col or C.stroke,
        Thickness = thick or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
end

local function pad(parent, all)
    return mk("UIPadding", {
        PaddingTop = UDim.new(0, all),
        PaddingBottom = UDim.new(0, all),
        PaddingLeft = UDim.new(0, all),
        PaddingRight = UDim.new(0, all),
        Parent = parent,
    })
end

local function label(parent, text, size, color, bold)
    return mk("TextLabel", {
        BackgroundTransparency = 1,
        Text = text,
        TextSize = size or 14,
        TextColor3 = color or C.text,
        Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = parent,
    })
end

local function button(parent, text, size, color)
    local b = mk("TextButton", {
        BackgroundColor3 = C.panel2,
        Text = text,
        TextSize = size or 14,
        TextColor3 = color or C.text,
        Font = Enum.Font.GothamMedium,
        AutoButtonColor = false,
        BorderSizePixel = 0,
        Parent = parent,
    })
    corner(b, 6)
    stroke(b, C.stroke, 1)
    return b
end

local sg = mk("ScreenGui", {
    Name = "DeltaRemoteLoggerUI",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    IgnoreGuiInset = true,
    Parent = LocalPlayer:WaitForChild("PlayerGui"),
})
genv.__DeltaRemoteLoggerUI = sg

local root = mk("Frame", {
    Name = "Root",
    Size = UDim2.new(0, 460, 0, 380),
    Position = UDim2.new(0.5, -230, 0.5, -190),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    Parent = sg,
})
corner(root, 12)
stroke(root, C.stroke, 1.5)

local header = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 44),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Parent = root,
})
corner(header, 12)
stroke(header, C.stroke, 1)

local dot = mk("Frame", {
    Size = UDim2.new(0, 10, 0, 10),
    Position = UDim2.new(0, 14, 0.5, -5),
    BackgroundColor3 = C.ok,
    BorderSizePixel = 0,
    Parent = header,
})
corner(dot, 5)

local title = label(header, "remote logger", 15, C.text, true)
title.Position = UDim2.new(0, 32, 0, 12)
title.Size = UDim2.new(0, 200, 0, 20)

local countLbl = label(header, "0 captured", 12, C.dim, false)
countLbl.Position = UDim2.new(0, 140, 0, 15)
countLbl.Size = UDim2.new(0, 120, 0, 14)

local collapseBtn = button(header, "−", 16)
collapseBtn.Size = UDim2.new(0, 28, 0, 28)
collapseBtn.Position = UDim2.new(1, -38, 0.5, -14)
collapseBtn.TextColor3 = C.dim

local searchWrap = mk("Frame", {
    Size = UDim2.new(1, -24, 0, 30),
    Position = UDim2.new(0, 12, 0, 54),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Parent = root,
})
corner(searchWrap, 6)
stroke(searchWrap, C.stroke, 1)

local searchBox = mk("TextBox", {
    Size = UDim2.new(1, -16, 1, 0),
    Position = UDim2.new(0, 8, 0, 0),
    BackgroundTransparency = 1,
    Text = "",
    PlaceholderText = "filter remotes…",
    PlaceholderColor3 = C.dim,
    TextColor3 = C.text,
    TextSize = 13,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Left,
    ClearTextOnFocus = false,
    Parent = searchWrap,
})

local listWrap = mk("Frame", {
    Size = UDim2.new(1, -24, 1, -186),
    Position = UDim2.new(0, 12, 0, 92),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Parent = root,
})
corner(listWrap, 8)
stroke(listWrap, C.stroke, 1)
mk("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 4),
    Parent = listWrap,
})
pad(listWrap, 8)

local footer = mk("Frame", {
    Size = UDim2.new(1, -24, 0, 40),
    Position = UDim2.new(0, 12, 1, -52),
    BackgroundTransparency = 1,
    Parent = root,
})

local function fbtn(text, xOff, w)
    local b = button(footer, text, 13)
    b.Size = UDim2.new(0, w, 1, 0)
    b.Position = UDim2.new(0, xOff, 0, 0)
    return b
end

local toggleBtn = fbtn("● logging on", 0, 108)
local clearBtn  = fbtn("clear view", 116, 90)
local copyBtn   = fbtn("copy log", 214, 82)
local spoofBtn  = fbtn("copy spoof tpl", 304, 112)

local function makeRow(e)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 44),
        BackgroundColor3 = C.panel2,
        BorderSizePixel = 0,
        Visible = true,
    })
    corner(row, 6)
    stroke(row, C.stroke, 1)

    local dotc = mk("Frame", {
        Size = UDim2.new(0, 6, 0, 6),
        Position = UDim2.new(0, 8, 0, 8),
        BackgroundColor3 = e.spoofed and C.warn or C.accent,
        BorderSizePixel = 0,
        Parent = row,
    })
    corner(dotc, 3)

    local tLbl = label(row, e.t, 10, C.dim, false)
    tLbl.Position = UDim2.new(0, 20, 0, 4)
    tLbl.Size = UDim2.new(0, 60, 0, 12)

    local mLbl = label(row, e.method, 10, C.accent2, true)
    mLbl.Position = UDim2.new(0, 78, 0, 4)
    mLbl.Size = UDim2.new(0, 90, 0, 12)

    local nLbl = label(row, e.name, 12, C.text, true)
    nLbl.Position = UDim2.new(0, 10, 0, 18)
    nLbl.Size = UDim2.new(1, -20, 0, 14)
    nLbl.TextTruncate = Enum.TextTruncate.AtEnd

    local aLbl = label(row, e.args, 10, C.dim, false)
    aLbl.Position = UDim2.new(0, 10, 0, 32)
    aLbl.Size = UDim2.new(1, -20, 0, 10)
    aLbl.TextTruncate = Enum.TextTruncate.AtEnd

    return row
end

local function renderList()
    for _, c in ipairs(listWrap:GetChildren()) do
        if c:IsA("Frame") then c:Destroy() end
    end
    local filter = State.filter
    local shown = 0
    for _, e in ipairs(State.entries) do
        if filter == "" or e.name:lower():find(filter, 1, true) or e.method:lower():find(filter, 1, true) then
            local row = makeRow(e)
            row.LayoutOrder = shown
            row.Parent = listWrap
            shown = shown + 1
            if shown >= MAX_VIEW then break end
        end
    end
    countLbl.Text = string.format("%d captured", State.total)
end

pushEntry = function(e)
    local filter = State.filter
    if filter ~= "" and not (e.name:lower():find(filter, 1, true) or e.method:lower():find(filter, 1, true)) then
        countLbl.Text = string.format("%d captured", State.total)
        return
    end

    local row = makeRow(e)
    row.LayoutOrder = -1
    row.Parent = listWrap

    for _, c in ipairs(listWrap:GetChildren()) do
        if c:IsA("Frame") and c ~= row then
            c.LayoutOrder = c.LayoutOrder + 1
        end
    end

    local frames = {}
    for _, c in ipairs(listWrap:GetChildren()) do
        if c:IsA("Frame") then frames[#frames + 1] = c end
    end
    table.sort(frames, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
    while #frames > MAX_VIEW do
        local old = table.remove(frames)
        if old then old:Destroy() end
    end

    countLbl.Text = string.format("%d captured", State.total)
end

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    State.filter = searchBox.Text:lower()
    renderList()
end)

local function flash(b, col)
    local orig = b.BackgroundColor3
    b.BackgroundColor3 = col or C.accent
    TweenService:Create(b, TweenInfo.new(0.25), { BackgroundColor3 = orig }):Play()
end

toggleBtn.MouseButton1Click:Connect(function()
    State.enabled = not State.enabled
    toggleBtn.Text = State.enabled and "● logging on" or "○ logging off"
    toggleBtn.TextColor3 = State.enabled and C.ok or C.dim
    dot.BackgroundColor3 = State.enabled and C.ok or C.dim
    flash(toggleBtn)
end)

clearBtn.MouseButton1Click:Connect(function()
    State.entries = {}
    State.total = 0
    renderList()
    flash(clearBtn, C.warn)
end)

copyBtn.MouseButton1Click:Connect(function()
    local payload
    if type(readfile) == "function" and type(isfile) == "function" then
        local ok, exists = pcall(isfile, LOG_FILE)
        if ok and exists then
            local ok2, data = pcall(readfile, LOG_FILE)
            if ok2 and type(data) == "string" then payload = data end
        end
    end
    if not payload then
        local buf = {}
        for _, e in ipairs(State.entries) do
            buf[#buf + 1] = string.format("[%s] %s:%s | %s | spoof=%s",
                e.t, e.name, e.method, e.args, tostring(e.spoofed))
        end
        payload = table.concat(buf, "\n")
    end

    if type(setclipboard) == "function" then
        pcall(setclipboard, payload)
    else
        print(payload)
    end

    local orig = copyBtn.Text
    copyBtn.Text = "copied!"
    task.delay(1.2, function() copyBtn.Text = orig end)
    flash(copyBtn, C.ok)
end)

spoofBtn.MouseButton1Click:Connect(function()
    local tpl = [[
{
    -- RemoteName = { args = { ... }, returnValue = ... }
    -- BuyItem = { args = { "Sword", 1 }, returnValue = true },
}]]
    if type(setclipboard) == "function" then pcall(setclipboard, tpl) end
    local orig = spoofBtn.Text
    spoofBtn.Text = "copied!"
    task.delay(1.2, function() spoofBtn.Text = orig end)
    flash(spoofBtn, C.ok)
end)

local collapsed = false
local origSize = root.Size
collapseBtn.MouseButton1Click:Connect(function()
    collapsed = not collapsed
    if collapsed then
        origSize = root.Size
        TweenService:Create(root, TweenInfo.new(0.2), { Size = UDim2.new(0, 460, 0, 44) }):Play()
        searchWrap.Visible = false
        listWrap.Visible = false
        footer.Visible = false
        collapseBtn.Text = "+"
    else
        TweenService:Create(root, TweenInfo.new(0.2), { Size = origSize }):Play()
        searchWrap.Visible = true
        listWrap.Visible = true
        footer.Visible = true
        collapseBtn.Text = "−"
    end
end)

local dragging, dragStart, startPos
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = root.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

-- ============ boot ============
installHook()

task.spawn(function()
    neutralizeAdonisClient()
end)

task.spawn(function()
    while true do
        task.wait(0.1)
        flushQueue()
    end
end)

renderList()
toggleBtn.TextColor3 = C.ok
print("[Baka] logger + bypass Adonis actifs — log: " .. LOG_FILE .. " | spoof: " .. SPOOF_FILE)