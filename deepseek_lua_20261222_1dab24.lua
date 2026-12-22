-- language: Luau, file: baka_spy_revamp.lua, target: Delta Executor (mobile + PC)
-- Spy passif sans hook. Utilise Events.Buy pour le comeback (Male/Female) et tente une lecture
-- multi-source pour les votes (attributs, ReplicatedStorage, dossiers de saison).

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
local BuyRemote = Events and Events:FindFirstChild("Buy") -- remote clé pour le comeback/changement de perso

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
    comebackGender = "Female", -- "Female" ou "Male" pour le comeback
}

local playerData = {}
local localSpectator = false
local wasInGame = false
local lastCharacter = "Izzy"
local voteLog = {}
local eventLog = {}
local espGuis = {}
local checkpointCFrame
local UI = {}
local spyConnections = {}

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
    if #eventLog > 40 then table.remove(eventLog, 1) end
    if UI.eventPara then
        UI.eventPara:Set({ Title = "Événements récents", Content = table.concat(eventLog, "\n") })
    end
end

local function renderVotes()
    if not UI.votePara then return end
    if #voteLog == 0 then
        UI.votePara:Set({ Title = "Votes", Content = "(aucun vote détecté)" })
        return
    end
    local lines = {}
    for i = #voteLog, 1, -1 do
        local v = voteLog[i]
        lines[#lines + 1] = string.format("[%s] %s → %s  (%s)", v.t, v.voter, v.target, v.source)
    end
    UI.votePara:Set({ Title = "Votes (" .. #voteLog .. ")", Content = table.concat(lines, "\n") })
end

local function pushVote(voter, target, source)
    -- éviter les doublons exacts
    for _, existing in ipairs(voteLog) do
        if existing.voter == voter and existing.target == target and existing.source == source then
            return
        end
    end
    table.insert(voteLog, { t = fmtTime(), voter = voter or "?", target = target or "?", source = source or "?" })
    if #voteLog > 60 then table.remove(voteLog, 1) end
    if type(appendfile) == "function" then
        pcall(appendfile, "baka_votes.txt",
            string.format("[%s] %s -> %s (%s)\n",
                fmtTime(), voter or "?", target or "?", source or "?"))
    end
    renderVotes()
end

-- ===== lecture multi-source des votes =====
local function tryReadVotesFromRoot(root, label)
    if not root then return end
    -- 1) recherche de dossiers nommés "Votes"
    local votesFolder = root:FindFirstChild("Votes", true)
    if votesFolder then
        for _, obj in ipairs(votesFolder:GetChildren()) do
            local voter = obj.Name
            local target = nil
            if obj:IsA("StringValue") or obj:IsA("ObjectValue") then
                target = obj.Value
            elseif obj:IsA("Folder") then
                local tv = obj:FindFirstChild("Target") or obj:FindFirstChild("VotedFor")
                if tv then target = tv.Value end
            end
            if type(target) == "string" and target ~= "" then
                pushVote(voter, target, label .. ".Votes")
            end
        end
    end
    -- 2) recherche de dossiers "Players" contenant des attributs de vote
    local playersFolder = root:FindFirstChild("Players", true)
    if playersFolder then
        for _, plr in ipairs(playersFolder:GetChildren()) do
            -- les attributs peuvent contenir le nombre de votes ou la cible
            local votesAttr = plr:GetAttribute("Votes") or plr:GetAttribute("VoteCount")
            if type(votesAttr) == "number" and votesAttr > 0 then
                pushVote("Système", plr.Name, label .. " | total=" .. tostring(votesAttr))
            end
            local targetAttr = plr:GetAttribute("VotedFor") or plr:GetAttribute("VoteTarget")
            if type(targetAttr) == "string" and targetAttr ~= "" then
                pushVote(plr.Name, targetAttr, label .. " | attr")
            end
        end
    end
end

local function readVotesMulti()
    -- ReplicatedStorage
    tryReadVotesFromRoot(RS, "RS")
    -- Workspace (certains jeux stockent les votes côté client dans le workspace)
    tryReadVotesFromRoot(WS, "WS")
    -- PlayerGui (parfois les votes sont affichés dans des UI locales)
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        tryReadVotesFromRoot(pg, "PlayerGui")
    end
end

-- ===== spy passif des remotes =====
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
        end)
    end)
    if ok and conn then table.insert(spyConnections, conn) end
end

local function startSpy()
    attachSpy(GUI, "GUI")
    attachSpy(CharacterSelect, "CharacterSelect")
    for _, d in ipairs(RS:GetDescendants()) do
        if d:IsA("RemoteEvent") and d ~= GUI and d ~= CharacterSelect then
            attachSpy(d, d.Name)
        end
    end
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
                    "Statut : %s\nDernier perso : %s\nÉquipe : %s\nAuto-rejoin : %s",
                    spec and "SPECTATEUR" or "EN JEU",
                    tostring(lastCharacter),
                    tostring(me.team),
                    State.autoRejoin and "ON" or "OFF"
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

-- ===== comeback via Events.Buy =====
local function fireBuy(gender)
    if not BuyRemote then
        pushEvent("[COMEBACK] Events.Buy introuvable")
        return false
    end
    local ok = pcall(function()
        BuyRemote:FireServer("Character", gender)
    end)
    if ok then
        pushEvent("[COMEBACK] Buy:FireServer('Character', '" .. gender .. "')")
        return true
    else
        pushEvent("[COMEBACK] échec Buy:FireServer")
        return false
    end
end

local function doComeback()
    local gender = State.comebackGender -- "Female" ou "Male"
    return fireBuy(gender)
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

-- ===== Obby auto-win =====
local function tpToFinish()
    local hrp = getHRP()
    if not hrp then return false end

    -- 1) recherche de noms de parts connus (revamp et pré-revamp)
    local names = { "ObbyFinish", "GoldenFinishMat", "FinishMat", "Finish", "EndZone", "Goal" }
    for _, nm in ipairs(names) do
        local ok, found = pcall(function() return WS:FindFirstChild(nm, true) end)
        if ok and found and found:IsA("BasePart") then
            hrp.CFrame = found.CFrame + Vector3.new(0, 4, 0)
            return true
        end
    end

    -- 2) recherche par mots-clés
    local ok, list = pcall(function() return WS:GetDescendants() end)
    if not ok or not list then return false end
    local keywords = { "obbyfinish", "goldenfinish", "finishmat", "finishline", "endzone", "goal" }
    for _, d in ipairs(list) do
        if d:IsA("BasePart") then
            local n = string.lower(d.Name)
            for _, k in ipairs(keywords) do
                if n:find(k, 1, true) then
                    hrp.CFrame = d.CFrame + Vector3.new(0, 4, 0)
                    return true
                end
            end
        end
    end

    -- 3) fallback : téléport au joueur le plus avancé (si un joueur est déjà à la fin)
    local farthest, maxZ = nil, -math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local root = p.Character:FindFirstChild("HumanoidRootPart")
            if root and root.Position.Z > maxZ then
                maxZ = root.Position.Z
                farthest = root
            end
        end
    end
    if farthest then
        hrp.CFrame = farthest.CFrame
        return true
    end

    return false
end

-- ===== Rayfield =====
local Window = Rayfield:CreateWindow({
    Name = "Baka Spy Revamp",
    LoadingTitle = "Baka Spy Revamp",
    LoadingSubtitle = "comeback via Events.Buy, votes multi-source",
    ConfigurationSaving = { Enabled = false },
    KeySystem = false,
})

Rayfield:Notify({ Title = "Baka Spy Revamp", Content = "Chargé — comeback via Buy", Duration = 3 })

-- ===== Accueil =====
local HomeTab = Window:CreateTab("Accueil", 4483362458)
HomeTab:CreateSection("Statut")
HomeTab:CreateParagraph({
    Title = "Mode",
    Content = "Spy passif. Comeback via Events.Buy('Character', 'Female'/'Male'). Votes lus dans RS/WS/PlayerGui.",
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
VotesTab:CreateSection("Qui vote pour qui")
UI.votePara = VotesTab:CreateParagraph({ Title = "Votes", Content = "(aucun vote détecté)" })
VotesTab:CreateToggle({
    Name = "Lire les votes (multi-source)",
    CurrentValue = true,
    Flag = "spy_votes",
    Callback = function(v) State.spyVotes = v end,
})
VotesTab:CreateButton({
    Name = "Lire maintenant",
    Callback = function()
        readVotesMulti()
        Rayfield:Notify({ Title = "Votes", Content = "Lecture effectuée", Duration = 2 })
    end,
})
VotesTab:CreateButton({
    Name = "Vider la liste",
    Callback = function()
        voteLog = {}
        renderVotes()
    end,
})
VotesTab:CreateButton({
    Name = "Copier les votes",
    Callback = function()
        local txt = ""
        if type(readfile) == "function" and type(isfile) == "function" then
            local ok, ex = pcall(isfile, "baka_votes.txt")
            if ok and ex then
                local ok2, data = pcall(readfile, "baka_votes.txt")
                if ok2 and type(data) == "string" then txt = data end
            end
        end
        if txt == "" then
            local buf = {}
            for _, v in ipairs(voteLog) do
                buf[#buf + 1] = string.format("[%s] %s -> %s (%s)", v.t, v.voter, v.target, v.source)
            end
            txt = table.concat(buf, "\n")
        end
        if type(setclipboard) == "function" then pcall(setclipboard, txt) end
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
    Name = "Genre pour le comeback",
    Options = { "Female", "Male" },
    CurrentOption = "Female",
    Flag = "comeback_gender",
    Callback = function(opt)
        State.comebackGender = opt
    end,
})
RejoinTab:CreateButton({
    Name = "Forcer le comeback maintenant",
    Callback = function()
        State.rejoinCooldown = 0
        local ok = doComeback()
        Rayfield:Notify({
            Title = "Comeback",
            Content = ok and ("Tenté avec " .. State.comebackGender) or "Échec — Events.Buy introuvable",
            Duration = 2,
        })
    end,
})
RejoinTab:CreateButton({
    Name = "Tenter comeback Male",
    Callback = function()
        State.comebackGender = "Male"
        doComeback()
    end,
})
RejoinTab:CreateButton({
    Name = "Tenter comeback Female",
    Callback = function()
        State.comebackGender = "Female"
        doComeback()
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
ObbyTab:CreateSection("Auto-win")
ObbyTab:CreateButton({
    Name = "Téléport au Finish",
    Callback = function()
        local ok = tpToFinish()
        Rayfield:Notify({ Title = "Obby", Content = ok and "Téléporté" or "Aucun finish trouvé", Duration = 2 })
    end,
})
ObbyTab:CreateToggle({
    Name = "Auto-Win (teleport auto 1.5s)",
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
        task.wait(3)
        if State.autoRefresh then
            pcall(refreshPlayers)
            if State.spyVotes then pcall(readVotesMulti) end
        end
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
        if State.autoWin then pcall(tpToFinish) end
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
    task.wait(2)
    readVotesMulti()
end)

print("[Baka Spy Revamp] prêt — comeback via Events.Buy, votes multi-source")