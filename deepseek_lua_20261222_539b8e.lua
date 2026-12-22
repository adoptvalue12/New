-- language: Luau, file: baka_spy_vote.lua, target: Delta Executor (mobile + PC)
-- Aucun hook. Vote via ReplicatedStorage.Events.Vote.
-- Comeback par Events.Buy / Events.CharacterSelect / clic panneau.
-- Obby : scan des parts finish nommées au lieu d'un TP random.

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

-- ===== refs =====
local Events = RS:FindFirstChild("Events")
local GUI = Events and Events:FindFirstChild("GUI")
local Playerlist = Events and Events:FindFirstChild("Playerlist")
local CharacterSelect = Events and Events:FindFirstChild("CharacterSelect")
local PrivateServer = Events and Events:FindFirstChild("PrivateServer")
local Vote = Events and Events:FindFirstChild("Vote")
local Buy = Events and Events:FindFirstChild("Buy")
local CameraRemote = Events and Events:FindFirstChild("Camera")

-- ===== state =====
local State = {
    autoRefresh = true,
    spyVotes = true,
    autoRejoin = false,
    autoWin = false,
    noclip = false,
    infJump = false,
    esp = false,
    speed = 16,
    jump = 50,
    rejoinCooldown = 0,
    comebackGender = "Female",
    comebackMethod = "Buy",
    selectedFinish = nil,
    voteTarget = nil,
}

local playerData = {}
local localSpectator = false
local wasInGame = false
local lastCharacter = "Izzy"
local voteLog = {}
local tallyLog = {}
local eventLog = {}
local espGuis = {}
local checkpointCFrame
local UI = {}
local spyConnections = {}
local finishCandidates = {}
local finishOptionMap = {}

-- ===== utils =====
local function serialize(v, depth)
    depth = depth or 0
    if depth > 2 then return "..." end
    local t = typeof(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
    if t == "Instance" then return tostring(v.Name) end
    if t == "table" then
        local parts = {}
        for k, val in pairs(v) do
            parts[#parts + 1] = string.format("[%s]=%s", tostring(k), serialize(val, depth + 1))
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return tostring(v)
end

local function fmtTime() return os.date("%H:%M:%S") end

local function pushEvent(line)
    table.insert(eventLog, line)
    if #eventLog > 60 then table.remove(eventLog, 1) end
    if UI.eventPara then
        UI.eventPara:Set({ Title = "Événements récents", Content = table.concat(eventLog, "\n") })
    end
end

local function renderVotes()
    if not UI.votePara then return end
    local lines = {}
    if #tallyLog > 0 then
        lines[#lines + 1] = "-- Tally --"
        for i = #tallyLog, 1, -1 do
            lines[#lines + 1] = tallyLog[i]
        end
        lines[#lines + 1] = "-- Paires --"
    end
    for i = #voteLog, 1, -1 do
        local v = voteLog[i]
        lines[#lines + 1] = string.format("[%s] %s → %s (%s)", v.t, v.voter, v.target, v.source)
    end
    if #lines == 0 then
        UI.votePara:Set({ Title = "Votes", Content = "(aucun vote capté)" })
    else
        UI.votePara:Set({ Title = "Votes (" .. (#voteLog + #tallyLog) .. ")", Content = table.concat(lines, "\n") })
    end
end

local function pushVote(voter, target, source)
    for _, existing in ipairs(voteLog) do
        if existing.voter == voter and existing.target == target and existing.source == source then
            return
        end
    end
    table.insert(voteLog, { t = fmtTime(), voter = voter or "?", target = target or "?", source = source or "?" })
    if #voteLog > 80 then table.remove(voteLog, 1) end
    if type(appendfile) == "function" then
        pcall(appendfile, "baka_votes.txt",
            string.format("[%s] %s -> %s (%s)\n", fmtTime(), voter or "?", target or "?", source or "?"))
    end
    renderVotes()
end

local function pushTally(label, count)
    local line = string.format("[%s] %s : %s", fmtTime(), tostring(label), tostring(count))
    table.insert(tallyLog, line)
    if #tallyLog > 60 then table.remove(tallyLog, 1) end
    renderVotes()
end

-- ===== parse des événements Vote =====
local function parseVoteArgs(args, source)
    -- 1) table de tally { [charName] = count }
    for i = 1, #args do
        local v = args[i]
        if type(v) == "table" then
            local tallyFound = false
            for k, val in pairs(v) do
                if type(k) == "string" and type(val) == "number" then
                    pushTally(k, val)
                    tallyFound = true
                elseif type(val) == "table" then
                    -- { name, count }
                    local nm = val.Name or val[1] or val.Character
                    local ct = val.Votes or val.Count or val[2]
                    if type(nm) == "string" and type(ct) == "number" then
                        pushTally(nm, ct)
                        tallyFound = true
                    end
                end
            end
            if tallyFound then return end
        end
    end

    -- 2) deux usernames -> paire voter -> target
    local names = {}
    for i = 1, #args do
        local v = args[i]
        if type(v) == "string" and (playerData[v] or Players:FindFirstChild(v)) then
            names[#names + 1] = v
        elseif type(v) == "table" then
            for _, val in pairs(v) do
                if type(val) == "string" and (playerData[val] or Players:FindFirstChild(val)) then
                    names[#names + 1] = val
                end
            end
        end
    end
    if #names >= 2 then
        pushVote(names[1], names[2], source)
    elseif #names == 1 then
        pushVote(names[1], "?", source)
    end
end

-- ===== spy passif =====
local function attachSpy(remote, label)
    if not remote or not remote:IsA("RemoteEvent") then return end
    local ok, conn = pcall(function()
        return remote.OnClientEvent:Connect(function(...)
            local argc = select("#", ...)
            local args = {...}
            local parts = {}
            for i = 1, math.min(argc, 4) do
                parts[i] = serialize(args[i], 1)
            end
            pushEvent(string.format("[%s] %s %s", fmtTime(), label, table.concat(parts, ", ")))

            if State.spyVotes and (remote == Vote or string.lower(label):find("vote")) then
                parseVoteArgs(args, "IN " .. label)
            end
        end)
    end)
    if ok and conn then table.insert(spyConnections, conn) end
end

local function startSpy()
    local seen = {}
    local function once(r, label)
        if not r or seen[r] then return end
        seen[r] = true
        attachSpy(r, label)
    end
    once(GUI, "GUI")
    once(CharacterSelect, "CharacterSelect")
    once(PrivateServer, "PrivateServer")
    once(Vote, "Vote")
    once(CameraRemote, "Camera")
    for _, d in ipairs(RS:GetDescendants()) do
        if d:IsA("RemoteEvent") and not seen[d] then
            once(d, d.Name)
        end
    end
    RS.DescendantAdded:Connect(function(d)
        if d:IsA("RemoteEvent") and not seen[d] then
            task.wait(0.1)
            once(d, d.Name)
        end
    end)
end

-- ===== lecture des joueurs =====
local function refreshPlayers()
    if not Playerlist then return end
    local ok, res = pcall(function() return Playerlist:InvokeServer("GetPlayerList") end)
    if not ok or type(res) ~= "table" then return end
    local newData = {}
    for _, entry in ipairs(res) do
        if type(entry) == "table" and entry[2] then
            newData[tostring(entry[2])] = {
                class = tostring(entry[1]),
                character = tostring(entry[3]),
                team = tostring(entry[4]),
            }
        end
    end
    playerData = newData

    local me = newData[LocalPlayer.Name]
    if me then
        local spec = (me.team == "Spectator")
        localSpectator = spec
        if not spec and me.character and me.character ~= "" and me.character ~= LocalPlayer.Name then
            lastCharacter = me.character
            wasInGame = true
        end
        if UI.rejoinPara then
            UI.rejoinPara:Set({
                Title = "État",
                Content = string.format(
                    "Statut : %s\nDernier perso : %s\nÉquipe : %s\nMéthode comeback : %s (%s)",
                    spec and "SPECTATEUR" or "EN JEU",
                    tostring(lastCharacter),
                    tostring(me.team),
                    State.comebackMethod,
                    State.comebackGender
                ),
            })
        end
    end

    if UI.playerPara then
        local lines = {}
        for uname, info in pairs(newData) do
            local marker = (uname == LocalPlayer.Name) and " ←" or ""
            lines[#lines + 1] = string.format("%s%s | %s | %s | %s",
                uname, marker, info.class, info.character, info.team)
        end
        table.sort(lines)
        UI.playerPara:Set({ Title = "Joueurs (" .. #lines .. ")", Content = table.concat(lines, "\n") })

        -- maj dropdown cible de vote
        if UI.voteDropdown then
            local opts = {}
            for uname, _ in pairs(newData) do opts[#opts + 1] = uname end
            table.sort(opts)
            if #opts > 0 then
                pcall(function() UI.voteDropdown:Refresh(opts, State.voteTarget or opts[1]) end)
            end
        end
    end
end

-- ===== ESP =====
local function updateESP()
    for _, p in ipairs(Players:GetPlayers()) do
        local gui = espGuis[p]
        if State.esp and p ~= LocalPlayer then
            local char = p.Character
            local head = char and char:FindFirstChild("Head")
            if head then
                if not gui or not gui.Parent then
                    gui = Instance.new("BillboardGui")
                    gui.Name = "BakaESP"
                    gui.Size = UDim2.new(0, 220, 0, 44)
                    gui.StudsOffset = Vector3.new(0, 3, 0)
                    gui.AlwaysOnTop = true
                    gui.Parent = head
                    local label = Instance.new("TextLabel")
                    label.Name = "Label"
                    label.Size = UDim2.new(1, 0, 1, 0)
                    label.BackgroundTransparency = 1
                    label.TextColor3 = Color3.fromRGB(255, 255, 255)
                    label.TextStrokeTransparency = 0
                    label.Font = Enum.Font.GothamBold
                    label.TextSize = 14
                    label.Parent = gui
                    espGuis[p] = gui
                end
                local info = playerData[p.Name]
                local label = gui:FindFirstChild("Label")
                if label then
                    if info then
                        label.Text = string.format("%s\n%s | %s", p.Name, info.character, info.team)
                    else
                        label.Text = p.Name
                    end
                end
            end
        else
            if gui then gui:Destroy() espGuis[p] = nil end
        end
    end
end

-- ===== vote =====
local function fireVote(target)
    if not Vote then
        pushEvent("[VOTE] Events.Vote introuvable")
        return false, "Vote introuvable"
    end
    if not target or target == "" then
        return false, "aucune cible"
    end
    local attempts = {
        function() Vote:FireServer(target) end,
        function() Vote:FireServer("Vote", target) end,
        function() Vote:FireServer("VotePlayer", target) end,
    }
    for idx, fn in ipairs(attempts) do
        local ok = pcall(fn)
        pushEvent(string.format("[VOTE] tentative %d sur %s -> %s", idx, target, tostring(ok)))
        if ok then
            pushVote(LocalPlayer.Name, target, "OUT Vote#" .. idx)
            return true, "envoyé (méthode " .. idx .. ")"
        end
    end
    return false, "toutes les tentatives ont échoué"
end

-- ===== comeback =====
local function fireBuy(gender)
    if not Buy then return false, "Events.Buy introuvable" end
    local ok = pcall(function() Buy:FireServer("Character", gender) end)
    pushEvent("[COMEBACK] Buy('Character', '" .. gender .. "') -> " .. tostring(ok))
    return ok, ok and "Buy envoyé" or "Buy échoué"
end

local function fireCharSelect(kind, value)
    if not CharacterSelect then return false, "Events.CharacterSelect introuvable" end
    local ok
    if kind == "two" then
        ok = pcall(function() CharacterSelect:FireServer("Select", value) end)
    elseif kind == "selectchar" then
        ok = pcall(function() CharacterSelect:FireServer("SelectCharacter", value) end)
    else
        ok = pcall(function() CharacterSelect:FireServer(value) end)
    end
    pushEvent(string.format("[COMEBACK] CharacterSelect %s %s -> %s", kind, tostring(value), tostring(ok)))
    return ok, ok and ("CharacterSelect " .. kind .. " envoyé") or "CharacterSelect échoué"
end

local function clickPanelButtons(targets)
    if type(firesignal) ~= "function" or not GUI then
        return false, "firesignal indisponible"
    end
    local ok = pcall(firesignal, GUI.OnClientEvent, "Give", "CharacterSelect")
    pushEvent("[COMEBACK] Give CharacterSelect -> " .. tostring(ok))
    if not ok then return false, "give échoué" end
    task.wait(0.4)
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local panel = pg and pg:FindFirstChild("CharacterSelect")
    if not panel then return false, "panneau introuvable" end
    local clicked = 0
    for _, d in ipairs(panel:GetDescendants()) do
        if d:IsA("TextButton") or d:IsA("ImageButton") then
            local txt = string.lower(tostring(d.Name) .. " " .. tostring(d.Text or ""))
            for _, t in ipairs(targets) do
                if t ~= "" and txt:find(string.lower(t), 1, true) then
                    pcall(function() if d.MouseButton1Click then firesignal(d.MouseButton1Click) end end)
                    pcall(function() if d.Activated then firesignal(d.Activated) end end)
                    pushEvent("[COMEBACK] clic UI: " .. d.Name .. " / " .. tostring(d.Text))
                    clicked = clicked + 1
                end
            end
        end
    end
    task.wait(0.2)
    pcall(firesignal, GUI.OnClientEvent, "Remove", "CharacterSelect")
    if clicked == 0 then return false, "aucun bouton correspondant" end
    return true, clicked .. " bouton(s) cliqué(s)"
end

local function doComeback()
    local method = State.comebackMethod
    local gender = State.comebackGender
    if method == "Buy" then
        return fireBuy(gender)
    elseif method == "CharSelectSelect" then
        return fireCharSelect("two", gender)
    elseif method == "CharSelectDirect" then
        return fireCharSelect("direct", gender)
    elseif method == "CharSelectByName" then
        return fireCharSelect("two", lastCharacter)
    elseif method == "PanelClick" then
        return clickPanelButtons({ "male", "female", gender, lastCharacter })
    elseif method == "PanelCharClick" then
        return clickPanelButtons({ lastCharacter })
    elseif method == "All" then
        local r1, m1 = fireBuy(gender)
        task.wait(0.15)
        local r2, m2 = fireCharSelect("two", gender)
        task.wait(0.15)
        local r3, m3 = fireCharSelect("direct", gender)
        task.wait(0.15)
        local r4, m4 = clickPanelButtons({ "male", "female", gender, lastCharacter })
        return (r1 or r2 or r3 or r4), string.format("Buy:%s | Select:%s | Direct:%s | Panel:%s", tostring(r1), tostring(r2), tostring(r3), tostring(r4))
    end
    return false, "méthode inconnue"
end

local function rejoinNow()
    if os.clock() < State.rejoinCooldown then return end
    State.rejoinCooldown = os.clock() + 4
    doComeback()
end

-- ===== mouvement =====
local function getHRP()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function applySpeed()
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.WalkSpeed = State.speed end
end
local function applyJump()
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.UseJumpPower = true
        hum.JumpPower = State.jump
    end
end

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.5)
    applySpeed()
    applyJump()
end)

UIS.JumpRequest:Connect(function()
    if State.infJump then
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end)

local noclipConn
local function setNoclip(on)
    State.noclip = on
    if on then
        if noclipConn then return end
        noclipConn = RunService.Stepped:Connect(function()
            local char = LocalPlayer.Character
            if char then
                for _, p in ipairs(char:GetDescendants()) do
                    if p:IsA("BasePart") then p.CanCollide = false end
                end
            end
        end)
    else
        if noclipConn then noclipConn:Disconnect() noclipConn = nil end
        local char = LocalPlayer.Character
        if char then
            for _, p in ipairs(char:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = true end
            end
        end
    end
end

-- ===== obby : scan candidats finish =====
local function scanFinishCandidates()
    finishCandidates = {}
    finishOptionMap = {}
    local ok, list = pcall(function() return WS:GetDescendants() end)
    if not ok or not list then return end
    local strong, weak = {}, {}
    for _, d in ipairs(list) do
        if d:IsA("BasePart") then
            local n = string.lower(d.Name)
            local path = d:GetFullName()
            if n:find("finish", 1, true) or n:find("goal", 1, true)
               or n:find("win", 1, true) or n:find("victory", 1, true) then
                strong[#strong + 1] = d
            elseif n:find("end", 1, true) or n:find("mat", 1, true)
                or n:find("checkpoint", 1, true) then
                weak[#weak + 1] = d
            end
        end
    end
    for _, d in ipairs(strong) do finishCandidates[#finishCandidates + 1] = d end
    for _, d in ipairs(weak) do
        if #finishCandidates < 40 then finishCandidates[#finishCandidates + 1] = d end
    end

    local lines = {}
    local opts = {}
    for i, d in ipairs(finishCandidates) do
        local label = string.format("%d) %s", i, d:GetFullName())
        opts[#opts + 1] = label
        finishOptionMap[label] = d
        if i <= 20 then lines[#lines + 1] = label end
    end
    if UI.finishPara then
        if #lines == 0 then
            UI.finishPara:Set({ Title = "Candidats finish", Content = "(aucun trouvé — envoie le nom exact de la part de fin)" })
        else
            UI.finishPara:Set({ Title = "Candidats finish (" .. #finishCandidates .. ")", Content = table.concat(lines, "\n") })
        end
    end
    if UI.finishDropdown and #opts > 0 then
        pcall(function() UI.finishDropdown:Refresh(opts, opts[1]) end)
        State.selectedFinish = finishOptionMap[opts[1]]
    end
end

local function getFinishPart()
    if State.selectedFinish and State.selectedFinish.Parent then
        return State.selectedFinish
    end
    -- fallback : premier candidat fort contenant finish/goal
    for _, d in ipairs(finishCandidates) do
        if d.Parent then
            local n = string.lower(d.Name)
            if n:find("finish", 1, true) or n:find("goal", 1, true) then
                return d
            end
        end
    end
    return nil
end

local function tpToFinish()
    local part = getFinishPart()
    local hrp = getHRP()
    if part and hrp then
        hrp.CFrame = part.CFrame + Vector3.new(0, 4, 0)
        return true, part:GetFullName()
    end
    return false, "aucune part finish sélectionnée"
end

-- ===== Rayfield =====
local Window = Rayfield:CreateWindow({
    Name = "Baka Spy Vote",
    LoadingTitle = "Baka Spy Vote",
    LoadingSubtitle = "Vote + comeback + scan finish",
    ConfigurationSaving = { Enabled = false },
    KeySystem = false,
})

Rayfield:Notify({ Title = "Baka Spy Vote", Content = "Events.Vote câblé", Duration = 3 })

-- ===== Accueil =====
local HomeTab = Window:CreateTab("Accueil", 4483362458)
HomeTab:CreateSection("Statut")
HomeTab:CreateParagraph({
    Title = "Refs",
    Content = string.format("Vote : %s\nBuy : %s\nCharacterSelect : %s\nGUI : %s",
        tostring(Vote ~= nil), tostring(Buy ~= nil),
        tostring(CharacterSelect ~= nil), tostring(GUI ~= nil)),
})
HomeTab:CreateButton({ Name = "Rafraîchir joueurs", Callback = refreshPlayers })
HomeTab:CreateToggle({
    Name = "Auto-refresh joueurs (5s)",
    CurrentValue = true,
    Flag = "auto_refresh",
    Callback = function(v) State.autoRefresh = v end,
})

-- ===== Votes =====
local VotesTab = Window:CreateTab("Votes", 4483362458)
VotesTab:CreateSection("Spy Events.Vote")
UI.votePara = VotesTab:CreateParagraph({ Title = "Votes", Content = "(aucun vote capté)" })
VotesTab:CreateToggle({
    Name = "Spy Vote (passif)",
    CurrentValue = true,
    Flag = "spy_votes",
    Callback = function(v) State.spyVotes = v end,
})
VotesTab:CreateButton({
    Name = "Vider votes/tally",
    Callback = function()
        voteLog = {}
        tallyLog = {}
        renderVotes()
    end,
})
VotesTab:CreateButton({
    Name = "Copier votes",
    Callback = function()
        local buf = {}
        for _, l in ipairs(tallyLog) do buf[#buf + 1] = l end
        for _, v in ipairs(voteLog) do
            buf[#buf + 1] = string.format("[%s] %s -> %s (%s)", v.t, v.voter, v.target, v.source)
        end
        local txt = table.concat(buf, "\n")
        if type(setclipboard) == "function" then pcall(setclipboard, txt) end
    end,
})

VotesTab:CreateSection("Voter via Events.Vote")
UI.voteDropdown = VotesTab:CreateDropdown({
    Name = "Cible du vote",
    Options = { "(rafraîchir joueurs)" },
    CurrentOption = "(rafraîchir joueurs)",
    Flag = "vote_target",
    Callback = function(opt)
        State.voteTarget = opt
    end,
})
VotesTab:CreateButton({
    Name = "Fire Vote sur la cible",
    Callback = function()
        local target = State.voteTarget
        if not target or target == "(rafraîchir joueurs)" then
            Rayfield:Notify({ Title = "Vote", Content = "Choisis une cible dans la liste", Duration = 2 })
            return
        end
        local ok, msg = fireVote(target)
        Rayfield:Notify({ Title = "Vote", Content = tostring(msg), Duration = 3 })
    end,
})
VotesTab:CreateButton({
    Name = "Lire les votes maintenant",
    Callback = function()
        renderVotes()
    end,
})

VotesTab:CreateSection("Événements récents")
UI.eventPara = VotesTab:CreateParagraph({ Title = "Événements récents", Content = "(vide)" })

-- ===== Rejoindre =====
local RejoinTab = Window:CreateTab("Rejoindre", 4483362458)
RejoinTab:CreateSection("Comeback")
UI.rejoinPara = RejoinTab:CreateParagraph({ Title = "État", Content = "Chargement…" })
RejoinTab:CreateToggle({
    Name = "Auto-comeback quand Spectator",
    CurrentValue = false,
    Flag = "auto_rejoin",
    Callback = function(v)
        State.autoRejoin = v
        refreshPlayers()
    end,
})
RejoinTab:CreateDropdown({
    Name = "Méthode",
    Options = { "Buy", "CharSelectSelect", "CharSelectDirect", "CharSelectByName", "PanelClick", "PanelCharClick", "All" },
    CurrentOption = "Buy",
    Flag = "comeback_method",
    Callback = function(opt)
        State.comebackMethod = opt
        refreshPlayers()
    end,
})
RejoinTab:CreateDropdown({
    Name = "Genre / perso",
    Options = { "Female", "Male", "Izzy", "Gwen", "Heather", "Owen", "Eva", "Rodney" },
    CurrentOption = "Female",
    Flag = "comeback_gender",
    Callback = function(opt)
        State.comebackGender = opt
        refreshPlayers()
    end,
})
RejoinTab:CreateInput({
    Name = "Nom perso custom",
    PlaceholderText = "Izzy",
    CurrentValue = "Izzy",
    RemoveTextAfterFocusLost = false,
    Flag = "char_name",
    Callback = function(txt)
        if txt and #txt > 0 then lastCharacter = txt end
    end,
})
RejoinTab:CreateButton({
    Name = "Tenter le comeback maintenant",
    Callback = function()
        State.rejoinCooldown = 0
        local ok, msg = doComeback()
        Rayfield:Notify({ Title = "Comeback", Content = tostring(msg), Duration = 3 })
    end,
})
RejoinTab:CreateButton({
    Name = "Essayer toutes les méthodes",
    Callback = function()
        State.comebackMethod = "All"
        local ok, msg = doComeback()
        Rayfield:Notify({ Title = "Comeback", Content = tostring(msg), Duration = 3 })
    end,
})

-- ===== Joueurs =====
local PlayersTab = Window:CreateTab("Joueurs", 4483362458)
UI.playerPara = PlayersTab:CreateParagraph({ Title = "Joueurs", Content = "(rafraîchir)" })
PlayersTab:CreateButton({ Name = "Rafraîchir", Callback = refreshPlayers })
PlayersTab:CreateToggle({
    Name = "ESP (nom | perso | équipe)",
    CurrentValue = false,
    Flag = "esp",
    Callback = function(v)
        State.esp = v
        updateESP()
    end,
})

-- ===== Obby =====
local ObbyTab = Window:CreateTab("Obby", 4483362458)
ObbyTab:CreateSection("Finish")
UI.finishPara = ObbyTab:CreateParagraph({ Title = "Candidats finish", Content = "(scanner)" })
ObbyTab:CreateButton({
    Name = "Scanner les parts finish",
    Callback = function()
        scanFinishCandidates()
        Rayfield:Notify({ Title = "Obby", Content = #finishCandidates .. " candidat(s)", Duration = 2 })
    end,
})
UI.finishDropdown = ObbyTab:CreateDropdown({
    Name = "Part finish",
    Options = { "(scanner d'abord)" },
    CurrentOption = "(scanner d'abord)",
    Flag = "finish_part",
    Callback = function(opt)
        local d = finishOptionMap[opt]
        if d then State.selectedFinish = d end
    end,
})
ObbyTab:CreateButton({
    Name = "Téléport à la part sélectionnée",
    Callback = function()
        local ok, info = tpToFinish()
        Rayfield:Notify({ Title = "Obby", Content = ok and ("TP -> " .. info) or info, Duration = 3 })
    end,
})
ObbyTab:CreateToggle({
    Name = "Auto-Win (TP auto sur part sélectionnée)",
    CurrentValue = false,
    Flag = "auto_win",
    Callback = function(v) State.autoWin = v end,
})
ObbyTab:CreateSection("Mouvement")
ObbyTab:CreateToggle({
    Name = "Noclip",
    CurrentValue = false,
    Flag = "noclip",
    Callback = function(v) setNoclip(v) end,
})
ObbyTab:CreateToggle({
    Name = "Infinite Jump",
    CurrentValue = false,
    Flag = "inf_jump",
    Callback = function(v) State.infJump = v end,
})
ObbyTab:CreateSlider({
    Name = "WalkSpeed",
    Range = {16, 250},
    Increment = 1,
    Suffix = "",
    CurrentValue = 16,
    Flag = "speed",
    Callback = function(v) State.speed = v applySpeed() end,
})
ObbyTab:CreateSlider({
    Name = "JumpPower",
    Range = {50, 350},
    Increment = 1,
    Suffix = "",
    CurrentValue = 50,
    Flag = "jump",
    Callback = function(v) State.jump = v applyJump() end,
})
ObbyTab:CreateSection("Checkpoint")
ObbyTab:CreateButton({
    Name = "Sauvegarder checkpoint",
    Callback = function()
        local hrp = getHRP()
        if hrp then
            checkpointCFrame = hrp.CFrame
            Rayfield:Notify({ Title = "Checkpoint", Content = "Sauvegardé", Duration = 2 })
        end
    end,
})
ObbyTab:CreateButton({
    Name = "Retour au checkpoint",
    Callback = function()
        local hrp = getHRP()
        if hrp and checkpointCFrame then hrp.CFrame = checkpointCFrame end
    end,
})

-- ===== boucles =====
startSpy()

task.spawn(function()
    while true do
        task.wait(4)
        if State.autoRefresh then pcall(refreshPlayers) end
    end
end)

task.spawn(function()
    while true do
        task.wait(4)
        if State.autoRejoin and localSpectator and wasInGame and os.clock() >= State.rejoinCooldown then
            pcall(rejoinNow)
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(1.5)
        if State.autoWin then
            pcall(function()
                local ok, info = tpToFinish()
                if not ok then return end
            end)
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(2)
        if State.esp then pcall(updateESP) end
    end
end)

-- ===== boot =====
task.spawn(function()
    refreshPlayers()
    applySpeed()
    applyJump()
    task.wait(1)
    scanFinishCandidates()
end)

print("[Baka Spy Vote] prêt — Vote=" .. tostring(Vote ~= nil) .. " Buy=" .. tostring(Buy ~= nil))