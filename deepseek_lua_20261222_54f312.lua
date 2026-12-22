-- language: Luau, file: baka_spy_fix.lua, target: Delta Executor (mobile + PC)
-- Spy passif (aucun hook __namecall), votes lus depuis ReplicatedStorage.Season,
-- rejoin via CharacterSelect:FireServer, obby sur "ObbyFinish".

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
        UI.votePara:Set({ Title = "Votes", Content = "(aucun vote)" })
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
    table.insert(voteLog, { t = fmtTime(), voter = voter or "?", target = target or "?", source = source or "?" })
    if #voteLog > 60 then table.remove(voteLog, 1) end
    if type(appendfile) == "function" then
        pcall(appendfile, "baka_votes.txt",
            string.format("[%s] %s -> %s (%s)\n",
                fmtTime(), voter or "?", target or "?", source or "?"))
    end
    renderVotes()
end

-- ===== lecture des votes dans ReplicatedStorage.Season =====
local function readVotesFromSeason()
    local season = RS:FindFirstChild("Season")
    if not season then return end

    -- votes agrégés par joueur
    local playersFolder = season:FindFirstChild("Players")
    if playersFolder then
        for _, plrVal in ipairs(playersFolder:GetChildren()) do
            local uname = plrVal.Name
            local votes = plrVal:FindFirstChild("Votes")
            if votes and votes:IsA("IntValue") then
                local count = votes.Value
                if count > 0 then
                    pushVote("Système", uname, string.format("Total: %d", count))
                end
            end
        end
    end

    -- votes individuels (qui a voté pour qui)
    local votesFolder = season:FindFirstChild("Votes")
    if votesFolder then
        for _, voteObj in ipairs(votesFolder:GetChildren()) do
            local whoVoted = voteObj.Name
            local votedFor = voteObj.Value
            if type(votedFor) == "string" then
                pushVote(whoVoted, votedFor, "Season.Votes")
            end
        end
    end
end

-- ===== spy passif des remotes (pour le journal) =====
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
    attachSpy(PrivateServer, "PrivateServer")
    for _, d in ipairs(RS:GetDescendants()) do
        if d:IsA("RemoteEvent") and d ~= GUI and d ~= CharacterSelect and d ~= PrivateServer then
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

-- ===== rejoin via CharacterSelect =====
local function rejoinCharacter(characterName)
    if not CharacterSelect then
        pushEvent("[REJOIN] CharacterSelect introuvable")
        return false
    end
    local name = characterName or lastCharacter
    if not name or name == "" then
        pushEvent("[REJOIN] aucun nom de perso")
        return false
    end

    -- méthode 1 : FireServer("Select", name)
    local ok1 = pcall(function()
        CharacterSelect:FireServer("Select", name)
    end)
    if ok1 then
        pushEvent("[REJOIN] FireServer('Select', '" .. name .. "')")
        return true
    end

    -- méthode 2 : FireServer(name) direct
    local ok2 = pcall(function()
        CharacterSelect:FireServer(name)
    end)
    if ok2 then
        pushEvent("[REJOIN] FireServer('" .. name .. "')")
        return true
    end

    pushEvent("[REJOIN] échec des deux méthodes")
    return false
end

local function rejoinNow()
    if os.clock() < State.rejoinCooldown then return end
    State.rejoinCooldown = os.clock() + 4
    rejoinCharacter(lastCharacter)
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

-- ===== obby finish =====
local finishCache, finishCacheTime = nil, 0
local function getFinishPart()
    if finishCache and finishCache.Parent then return finishCache end
    if os.clock() - finishCacheTime < 3 then return finishCache end
    finishCacheTime = os.clock()

    -- noms exacts utilisés dans Total Roblox Drama
    local names = { "ObbyFinish", "GoldenFinishMat", "FinishMat", "Finish" }
    for _, nm in ipairs(names) do
        local ok, found = pcall(function()
            return WS:FindFirstChild(nm, true)
        end)
        if ok and found and found:IsA("BasePart") then
            finishCache = found
            return found
        end
    end

    -- fallback : recherche large
    local keywords = { "obbyfinish", "goldenfinish", "finishmat" }
    local ok, list = pcall(function() return WS:GetDescendants() end)
    if not ok or not list then return nil end
    for _, d in ipairs(list) do
        if d:IsA("BasePart") then
            local n = string.lower(d.Name)
            for _, k in ipairs(keywords) do
                if n:find(k, 1, true) then finishCache = d return d end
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
        return true
    end
    return false
end

-- ===== Rayfield =====
local Window = Rayfield:CreateWindow({
    Name = "Baka Spy",
    LoadingTitle = "Baka Spy",
    LoadingSubtitle = "sans hook, indétectable",
    ConfigurationSaving = { Enabled = false },
    KeySystem = false,
})

Rayfield:Notify({ Title = "Baka Spy", Content = "Chargé — aucun hook", Duration = 3 })

-- ===== Accueil =====
local HomeTab = Window:CreateTab("Accueil", 4483362458)
HomeTab:CreateSection("Statut")
HomeTab:CreateParagraph({
    Title = "Mode",
    Content = "Spy passif — aucun hook __namecall. Votes lus dans Season.Players / Season.Votes.",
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
UI.votePara = VotesTab:CreateParagraph({ Title = "Votes", Content = "(aucun vote)" })
VotesTab:CreateToggle({
    Name = "Lire les votes (passif)",
    CurrentValue = true,
    Flag = "spy_votes",
    Callback = function(v) State.spyVotes = v end,
})
VotesTab:CreateButton({
    Name = "Lire maintenant",
    Callback = function()
        readVotesFromSeason()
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
RejoinTab:CreateSection("Retour après vote")
UI.rejoinPara = RejoinTab:CreateParagraph({ Title = "État", Content = "Chargement…" })
RejoinTab:CreateToggle({
    Name = "Auto-rejoin quand Spectator",
    CurrentValue = false,
    Flag = "auto_rejoin",
    Callback = function(v)
        State.autoRejoin = v
        refreshPlayers()
    end,
})
RejoinTab:CreateInput({
    Name = "Nom du personnage",
    PlaceholderText = "Izzy",
    CurrentValue = "Izzy",
    RemoveTextAfterFocusLost = false,
    Flag = "char_name",
    Callback = function(txt)
        if txt and #txt > 0 then lastCharacter = txt end
    end,
})
RejoinTab:CreateButton({
    Name = "Forcer le rejoin maintenant",
    Callback = function()
        State.rejoinCooldown = 0
        local ok = rejoinCharacter(lastCharacter)
        Rayfield:Notify({
            Title = "Rejoin",
            Content = ok and ("Tenté sur " .. lastCharacter) or "Échec — CharacterSelect introuvable",
            Duration = 2,
        })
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
        Rayfield:Notify({ Title = "Obby", Content = ok and "Téléporté" or "Aucun ObbyFinish trouvé", Duration = 2 })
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
            if State.spyVotes then pcall(readVotesFromSeason) end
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
    readVotesFromSeason()
end)

print("[Baka Spy] prêt — aucun hook, votes via Season, rejoin via CharacterSelect")