-- language: Luau, file: delta_remote_logger_ui.lua, target: Delta Executor (mobile + PC)
-- self-contained ScreenGui panel, no external UI library; touch + mouse drag; live log view.

-- ============ config ============
local LOG_FILE   = "remotes_log.txt"
local SPOOF_FILE = "remotes_spoof.txt"
local MAX_VIEW   = 60  -- max rows shown in the panel

-- ============ guards ============
local genv = type(getgenv) == "function" and getgenv() or nil
if genv and genv.__DeltaRemoteLoggerUI then
    pcall(function() genv.__DeltaRemoteLoggerUI:Destroy() end)
end

local player  = game:GetService("Players").LocalPlayer
local ts      = game:GetService("TweenService")
local uis     = game:GetService("UserInputService")
local rs      = game:GetService("RunService")

-- ============ palette ============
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

-- ============ state ============
local State = {
    enabled = true,
    entries = {},      -- { t, name, method, argsStr, spoofed }
    total   = 0,
    filter  = "",
    panelOpen = true,
}

-- ============ remote hook ============
local SPOOF = {}
if type(isfile) == "function" and isfile(SPOOF_FILE) then
    local ok, data = pcall(readfile, SPOOF_FILE)
    if ok and type(data) == "string" and #data > 0 then
        local fn = loadstring("return " .. data)
        if fn then
            local ok2, tbl = pcall(fn)
            if ok2 and type(tbl) == "table" then SPOOF = tbl end
        end
    end
end

local function serialize(v, depth)
    depth = depth or 0
    if depth > 3 then return "..." end
    local t = typeof(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
    if t == "Instance" then return v:GetFullName() end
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

local function applySpoof(remote, args)
    local entry = SPOOF[remote.Name] or SPOOF[remote:GetFullName()]
    if not entry then return args, nil end
    if entry.args then args = entry.args end
    return args, entry.returnValue
end

-- forward-declared UI push (assigned after UI is built)
local pushEntry

local function record(remote, method, args, spoofed)
    local argsStr = serialize(args)
    local line = string.format("[%s] %s:%s | %s | spoof=%s\n",
        os.date("%H:%M:%S"), remote:GetFullName(), method, argsStr, tostring(spoofed))
    if type(appendfile) == "function" then pcall(appendfile, LOG_FILE, line) end
    State.total = State.total + 1
    local e = { t = os.date("%H:%M:%S"), name = remote:GetFullName(), method = method, args = argsStr, spoofed = spoofed }
    table.insert(State.entries, 1, e)
    if #State.entries > MAX_VIEW then State.entries[#State.entries] = nil end
    if pushEntry then pushEntry(e) end
end

local function installHook()
    local installed = false
    if type(hookmetamethod) == "function" then
        local oldNamecall
        oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            local method = getnamecallmethod()
            if State.enabled and (method == "FireServer" or method == "InvokeServer") then
                local args = {...}
                local spoofedArgs, spoofReturn = applySpoof(self, args)
                record(self, method, spoofedArgs, spoofReturn ~= nil)
                if method == "FireServer" then
                    return oldNamecall(self, table.unpack(spoofedArgs))
                else
                    local ret = oldNamecall(self, table.unpack(spoofedArgs))
                    if spoofReturn ~= nil then return spoofReturn end
                    return ret
                end
            end
            return oldNamecall(self, ...)
        end))
        installed = true
    elseif type(getrawmetatable) == "function" and type(setreadonly) == "function" then
        local mt = getrawmetatable(game)
        if mt then
            local old = mt.__namecall
            setreadonly(mt, false)
            mt.__namecall = newcclosure(function(self, ...)
                local method = getnamecallmethod()
                if State.enabled and (method == "FireServer" or method == "InvokeServer") then
                    local args = {...}
                    local spoofedArgs, spoofReturn = applySpoof(self, args)
                    record(self, method, spoofedArgs, spoofReturn ~= nil)
                    if method == "FireServer" then
                        return old(self, table.unpack(spoofedArgs))
                    else
                        local ret = old(self, table.unpack(spoofedArgs))
                        return spoofReturn ~= nil and spoofReturn or ret
                    end
                end
                return old(self, ...)
            end)
            setreadonly(mt, true)
            installed = true
        end
    end
    return installed
end

-- ============ UI builder helpers ============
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
    return mk("UIStroke", { Color = col or C.stroke, Thickness = thick or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = parent })
end

local function pad(parent, all)
    return mk("UIPadding", {
        PaddingTop = UDim.new(0, all), PaddingBottom = UDim.new(0, all),
        PaddingLeft = UDim.new(0, all), PaddingRight = UDim.new(0, all),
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
    corner(b, 6); stroke(b, C.stroke, 1)
    return b
end

-- ============ main panel ============
local sg = mk("ScreenGui", {
    Name = "DeltaRemoteLoggerUI",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    IgnoreGuiInset = true,
    Parent = player:WaitForChild("PlayerGui"),
})
if genv then genv.__DeltaRemoteLoggerUI = sg end

local root = mk("Frame", {
    Name = "Root",
    Size = UDim2.new(0, 460, 0, 380),
    Position = UDim2.new(0.5, -230, 0.5, -190),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    Parent = sg,
})
corner(root, 12); stroke(root, C.stroke, 1.5)

-- header
local header = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 44),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Parent = root,
})
corner(header, 12); stroke(header, C.stroke, 1)

local dot = mk("Frame", {
    Size = UDim2.new(0, 10, 0, 10),
    Position = UDim2.new(0, 14, 0.5, -5),
    BackgroundColor3 = C.ok,
    BorderSizePixel = 0,
    Parent = header,
})
corner(dot, 5)

local title = label(header, "remote logger", 15, C.text, true)
title.Position = UDim2.new(0, 32, 0, 12); title.Size = UDim2.new(0, 200, 0, 20)

local countLbl = label(header, "0 captured", 12, C.dim, false)
countLbl.Position = UDim2.new(0, 140, 0, 15); countLbl.Size = UDim2.new(0, 120, 0, 14)

local collapseBtn = button(header, "−", 16)
collapseBtn.Size = UDim2.new(0, 28, 0, 28)
collapseBtn.Position = UDim2.new(1, -38, 0.5, -14)
collapseBtn.TextColor3 = C.dim

-- search bar
local searchWrap = mk("Frame", {
    Size = UDim2.new(1, -24, 0, 30),
    Position = UDim2.new(0, 12, 0, 54),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Parent = root,
})
corner(searchWrap, 6); stroke(searchWrap, C.stroke, 1)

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

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    State.filter = searchBox.Text:lower()
    -- repaint list
    if pushEntry and State._repaint then State._repaint() end
end)

-- list container
local listWrap = mk("Frame", {
    Size = UDim2.new(1, -24, 1, -186),
    Position = UDim2.new(0, 12, 0, 92),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Parent = root,
})
corner(listWrap, 8); stroke(listWrap, C.stroke, 1)

local listLayout = mk("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 4),
    Parent = listWrap,
})
pad(listWrap, 8)

-- footer buttons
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

local toggleBtn  = fbtn("● logging on", 0, 108)
local clearBtn   = fbtn("clear view", 116, 90)
local copyBtn    = fbtn("copy log", 214, 82)
local spoofBtn   = fbtn("copy spoof tpl", 304, 112)

-- ============ row builder ============
local rowProto = {}  -- not used; built per entry

local function makeRow(e)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 44),
        BackgroundColor3 = C.panel2,
        BorderSizePixel = 0,
        Visible = true,
    })
    corner(row, 6)
    local st = stroke(row, C.stroke, 1)

    local dotc = mk("Frame", {
        Size = UDim2.new(0, 6, 0, 6),
        Position = UDim2.new(0, 8, 0, 8),
        BackgroundColor3 = e.spoofed and C.warn or C.accent,
        BorderSizePixel = 0,
        Parent = row,
    })
    corner(dotc, 3)

    local tLbl = label(row, e.t, 10, C.dim, false)
    tLbl.Position = UDim2.new(0, 20, 0, 4); tLbl.Size = UDim2.new(0, 60, 0, 12)

    local mLbl = label(row, e.method, 10, C.accent2, true)
    mLbl.Position = UDim2.new(0, 78, 0, 4); mLbl.Size = UDim2.new(0, 90, 0, 12)

    local nLbl = label(row, e.name, 12, C.text, true)
    nLbl.Position = UDim2.new(0, 10, 0, 18); nLbl.Size = UDim2.new(1, -20, 0, 14)
    nLbl.TextTruncate = Enum.TextTruncate.AtEnd

    local aLbl = label(row, e.args, 10, C.dim, false)
    aLbl.Position = UDim2.new(0, 10, 0, 32); aLbl.Size = UDim2.new(1, -20, 0, 10)
    aLbl.TextTruncate = Enum.TextTruncate.AtEnd

    -- dim old rows slightly
    return row, st, dotc
end

local function repaintList()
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

State._repaint = repaintList

pushEntry = function(e)
    -- insert row at top only if it matches filter
    local filter = State.filter
    if filter ~= "" and not (e.name:lower():find(filter, 1, true) or e.method:lower():find(filter, 1, true)) then
        countLbl.Text = string.format("%d captured", State.total)
        return
    end
    local row = makeRow(e)
    row.LayoutOrder = -1
    row.Parent = listWrap
    -- bump others' order
    for _, c in ipairs(listWrap:GetChildren()) do
        if c:IsA("Frame") and c ~= row then
            c.LayoutOrder = c.LayoutOrder + 1
        end
    end
    -- cull excess
    local frames = {}
    for _, c in ipairs(listWrap:GetChildren()) do
        if c:IsA("Frame") then table.insert(frames, c) end
    end
    while #frames > MAX_VIEW do
        table.remove(frames)  -- last is oldest
        frames[#frames + 1].Parent = nil
    end
    countLbl.Text = string.format("%d captured", State.total)
end

-- ============ interactions ============
local function flash(b, col)
    local orig = b.BackgroundColor3
    b.BackgroundColor3 = col or C.accent
    ts:Create(b, TweenInfo.new(0.25), { BackgroundColor3 = orig }):Play()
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
    repaintList()
    flash(clearBtn, C.warn)
end)

copyBtn.MouseButton1Click:Connect(function()
    local buf = {}
    for _, e in ipairs(State.entries) do
        table.insert(buf, string.format("[%s] %s:%s | %s | spoof=%s",
            e.t, e.name, e.method, e.args, tostring(e.spoofed)))
    end
    local payload = table.concat(buf, "\n")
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
    -- example:
    -- BuyItem = { args = { "Sword", 1 }, returnValue = true },
}]]
    if type(setclipboard) == "function" then pcall(setclipboard, tpl) end
    local orig = spoofBtn.Text
    spoofBtn.Text = "copied!"
    task.delay(1.2, function() spoofBtn.Text = orig end)
    flash(spoofBtn, C.ok)
end)

-- collapse / expand
local collapsed = false
local origSize = root.Size
local origListVisible = true
collapseBtn.MouseButton1Click:Connect(function()
    collapsed = not collapsed
    if collapsed then
        origSize = root.Size
        ts:Create(root, TweenInfo.new(0.2), { Size = UDim2.new(0, 460, 0, 44) }):Play()
        searchWrap.Visible = false
        listWrap.Visible = false
        footer.Visible = false
        collapseBtn.Text = "+"
    else
        ts:Create(root, TweenInfo.new(0.2), { Size = origSize }):Play()
        searchWrap.Visible = true
        listWrap.Visible = true
        footer.Visible = true
        collapseBtn.Text = "−"
    end
end)

-- drag (mouse + touch)
local dragging, dragStart, startPos
local function bindDrag(handle)
    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = root.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
end
bindDrag(header)

uis.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

-- ============ boot ============
installHook()
repaintList()
toggleBtn.TextColor3 = C.ok

print("[delta_remote_logger] ui up — log: " .. LOG_FILE .. " | spoof: " .. SPOOF_FILE)
