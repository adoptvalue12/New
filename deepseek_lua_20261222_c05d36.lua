-- language: Luau, file: baka_final.lua, target: Delta Executor (mobile + PC)
-- menu final construit depuis le log Cobalt : votes, rejoin après élimination, ESP perso/équipe, auto-win.

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

-- ===== refs internes (silencieuses) =====
local Events = RS:FindFirstChild("Events")
local GUI = Events and Events:FindFirstChild("GUI")
local Playerlist = Events and Events:FindFirstChild("Playerlist")
local CharacterSelect = Events and Events:FindFirstChild("CharacterSelect")
local PrivateServer = Events and Events:FindFirstChild("PrivateServer")
local netRemote
for _, v in ipairs(RS:GetChildren()) do
    if v:IsA("RemoteEvent") and v:FindFirstChild("__FUNCTION") then
        netRemote = v
        break
    end
end

-- ===== state =====
local State = {
    autoRefresh = true,
    autoRejoin = true,
    spyVotes = true,
    autoVoteSpam = false,
    autoWin = false,
    noclip = false,
    infJump = false,
    esp = false,
    speed = 16,
    jump = 50,
}

local playerData = {}          -- username -> {character, team, class}
local localSpectator = false
local lastCharacter = "Izzy"
local lastSelectionPacket = nil -- {args, n}
local lastVotePacket = nil      -- {args, n}
local capturedVotes = {}
local capturedEvents = {}
local logLines = {}
local espGuis = {}
local checkpointCFrame

local UI = {} -- paragraphes / contrôles

-- ===== utils =====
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

local function pushLog(tag, msg)
    local line = string.format("[%s] %s | %s", os.date("%H:%M:%S"), tag, msg)
    table.insert(logLines, line)
    if #logLines > 80 then table.remove(logLines, 1) end
    if UI.logPara then
        UI.logPara:Set({ Title = "Journal", Content = table.concat(logLines, "\n") })
    end
    if type(appendfile) == "function" then
        pcall(appendfile, "baka_events.txt", line .. "\n")
    end
end

local function isVoteText(s)
    if type(s) ~= "string" then return false end
    local l = string.lower(s)
    return l:find("vote", 1, true) ~= nil
        or l:find("elimin", 1, true) ~= nil
        or l:find("jury", 1, true) ~= nil
        or l:find("spectat", 1, true) ~= nil
        or l:find("kick", 1, true) ~= nil
end

local function recordVote(kind, args)
    local entry = string.format("[%s] %s | %s", os.date("%H:%M:%S"), kind, serialize(args))
    table.insert(capturedVotes, entry)
    if #capturedVotes > 50 then table.remove(capturedVotes, 1) end
    if UI.votePara then
        UI.votePara:Set({ Title = "Votes détectés", Content = table.concat(capturedVotes, "\n") })
    end
    pushLog("VOTE", entry)
end

local function recordEvent(name, args)
    table.insert(capturedEvents, string.format("%s | %s", name, serialize(args)))
    if #capturedEvents > 60 then table.remove(capturedEvents, 1) end
    if UI.eventPara then
        UI.eventPara:Set({ Title = "Événements récents", Content = table.concat(capturedEvents, "\n") })
    end
end

-- ===== lecture des joueurs =====
local function findLocalEntry()
    for uname, info in pairs(playerData) do
        if uname == LocalPlayer.Name then return info end
    end
    return nil
end

local function refreshPlayers()
    if not Playerlist then return end
    local ok, res = pcall(function() return Playerlist:InvokeServer("GetPlayerList") end)
    if not ok or type(res) ~= "table" then return end
    local newData = {}
    for _, entry in ipairs(res) do
        if type(entry) == "table" and entry[2] then
            local uname = tostring(entry[2])
            newData[uname] = {
                class = tostring(entry[1]),
                character = tostring(entry[3]),
                team = tostring(entry[4]),
            }
        end
    end
    playerData = newData

    local me = findLocalEntry()
    if me then
        local spec = (me.team == "Spectator") or (me.character == LocalPlayer.Name and me.team == "Spectator")
        localSpectator = spec
        if not spec and me.character and me.character ~= "" then
            lastCharacter = me.character
        end
        if UI.rejoinPara then
            UI.rejoinPara:Set({
                Title = "État",
                Content = string.format(
                    "Statut : %s\nDernier perso : %s\nÉquipe : %s",
                    spec and "SPECTATEUR (éliminé / hors jeu)" or "EN JEU",
                    tostring(lastCharacter),
                    tostring(me.team)
                ),
            })
        end
    end

    if UI.playerPara then
        local lines = {}
        for uname, info in pairs(playerData) do
            lines[#lines + 1] = string.format("%s — %s | %s | %s", uname, info.class, info.character, info.team)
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

-- ===== rejoin =====
local function fireSignalSafe(remote, ...)
    if not remote then return false end
    if type(firesignal) == "function" then
        local ok = pcall(firesignal, remote.OnClientEvent, ...)
        return ok
    end
    return false
end

local function replaySelection()
    if not CharacterSelect then return false end
    if lastSelectionPacket then
        local ok = pcall(function()
            CharacterSelect:FireServer(table.unpack(lastSelectionPacket.args, 1, lastSelectionPacket.n))
        end)
        if ok then
            pushLog("REJOIN", "sélection rejouée: " .. serialize(lastSelectionPacket.args))
            return true
        end
    end
    if lastCharacter and lastCharacter ~= "" then
        local patterns = {
            function() CharacterSelect:FireServer(lastCharacter) end,
            function() CharacterSelect:FireServer("Select", lastCharacter) end,
            function() CharacterSelect:FireServer("SelectCharacter", lastCharacter) end,
        }
        for _, fn in ipairs(patterns) do
            if pcall(fn) then
                pushLog("REJOIN", "tentative sélection " .. lastCharacter)
                return true
            end
        end
    end
    return false
end

local function forceRejoin()
    -- ouvre le menu local puis tente la sélection
    fireSignalSafe(GUI, "Give", "CharacterSelect")
    task.wait(0.15)
    return replaySelection()
end

-- ===== hook sortant / capture =====
local function installHook()
    if type(hookmetamethod) ~= "function" then return end
    local nc = (type(newcclosure) == "function" and newcclosure) or function(f) return f end
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", nc(function(self, ...)
        local method = getnamecallmethod()
        if method == "FireServer" then
            local argc = select("#", ...)
            local args = {...}
            if self == CharacterSelect then
                lastSelectionPacket = { args = args, n = argc }
                pushLog("SELECT", "capturé: " .. serialize(args))
            elseif self == netRemote then
                -- arg3 = nom d'événement (ex "HumanoidState", "Vote"...)
                local evName = args[3]
                if type(evName) == "string" and isVoteText(evName) then
                    lastVotePacket = { args = args, n = argc }
                    recordVote("OUT", args)
                end
            end
        end
        return oldNamecall(self, ...)
    end))
end

-- ===== spy entrant =====
local function connectSpy(r, label)
    if not r then return end
    pcall(function()
        r.OnClientEvent:Connect(function(...)
            local args = {...}
            if State.spyVotes then
                recordEvent(label, args)
            end
            local hit = false
            for i = 1, #args do
                if isVoteText(args[i]) then hit = true break end
            end
            if hit and State.spyVotes then
                recordVote("IN " .. label, args)
            end
        end)
    end)
end

local function startSpy()
    connectSpy(GUI, "GUI")
    connectSpy(CharacterSelect, "CharacterSelect")
    connectSpy(PrivateServer, "PrivateServer")
    connectSpy(netRemote, "NET")
end

-- ===== obby =====
local finishCache, finishCacheTime = nil, 0
local function getFinishPart()
    if finishCache and finishCache.Parent then return finishCache end
    if os.clock() - finishCacheTime < 3 then return finishCache end
    finishCacheTime = os.clock()
    local keywords = {"finish", "goal", "win", "victory", "finishline", "endline"}
    local ok, list = pcall(function() return WS:GetDescendants() end)
    if not ok or not list then return nil end
    for _, d in ipairs(list) do
        if d:IsA("BasePart") then
            local n = string.lower(d.Name)
            for _, k in ipairs(keywords) do
                if n:find(k, 1, true) then
                    finishCache = d
                    return d
                end
            end
        end
    end
    return nil
end

local function getHRP()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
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

-- ===== Rayfield =====
local Window = Rayfield:CreateWindow({
    Name = "Baka Final",
    LoadingTitle = "Baka Final",
    LoadingSubtitle = "chargement…",
    ConfigurationSaving = { Enabled = false },
    KeySystem = false,
})

Rayfield:Notify({ Title = "Baka Final", Content = "Menu chargé", Duration = 3 })

-- ===== Accueil =====
local HomeTab = Window:CreateTab("Accueil", 4483362458)
HomeTab:CreateSection("Statut")
UI.homePara = HomeTab:CreateParagraph({ Title = "Baka", Content = "Prêt. Onglet Rejoindre pour le retour après vote." })
HomeTab:CreateButton({ Name = "Rafraîchir joueurs", Callback = function() refreshPlayers() end })
HomeTab:CreateToggle({
    Name = "Auto-refresh joueurs (2s)",
    CurrentValue = true,
    Flag = "auto_refresh",
    Callback = function(v) State.autoRefresh = v end,
})

-- ===== Votes =====
local VotesTab = Window:CreateTab("Votes", 4483362458)
VotesTab:CreateSection("Détection")
UI.votePara = VotesTab:CreateParagraph({ Title = "Votes détectés", Content = "(aucun)" })
UI.eventPara = VotesTab:CreateParagraph({ Title = "Événements récents", Content = "(vide)" })
VotesTab:CreateToggle({
    Name = "Spy votes/événements",
    CurrentValue = true,
    Flag = "spy_votes",
    Callback = function(v) State.spyVotes = v end,
})
VotesTab:CreateSection("Auto-vote")
VotesTab:CreateButton({
    Name = "Spam dernier vote capturé",
    Callback = function()
        if not lastVotePacket or not netRemote then
            Rayfield:Notify({ Title = "Votes", Content = "Aucun vote capturé — vote une fois normalement", Duration = 3 })
            return
        end
        local ok = pcall(function()
            netRemote:FireServer(table.unpack(lastVotePacket.args, 1, lastVotePacket.n))
        end)
        Rayfield:Notify({ Title = "Votes", Content = ok and "Vote renvoyé" or "Échec", Duration = 2 })
    end,
})
VotesTab:CreateToggle({
    Name = "Auto-spam dernier vote (1s)",
    CurrentValue = false,
    Flag = "auto_vote",
    Callback = function(v) State.autoVoteSpam = v end,
})
VotesTab:CreateButton({
    Name = "Vider les votes",
    Callback = function()
        capturedVotes = {}
        if UI.votePara then UI.votePara:Set({ Title = "Votes détectés", Content = "(aucun)" }) end
    end,
})

-- ===== Rejoindre =====
local RejoinTab = Window:CreateTab("Rejoindre", 4483362458)
RejoinTab:CreateSection("Retour après vote / élimination")
UI.rejoinPara = RejoinTab:CreateParagraph({ Title = "État", Content = "Chargement…" })
RejoinTab:CreateToggle({
    Name = "Auto-rejoin quand Spectator",
    CurrentValue = true,
    Flag = "auto_rejoin",
    Callback = function(v) State.autoRejoin = v end,
})
RejoinTab:CreateButton({
    Name = "Forcer le retour maintenant",
    Callback = function()
        local ok = forceRejoin()
        Rayfield:Notify({ Title = "Rejoin", Content = ok and "Tentative envoyée" or "Aucune sélection connue", Duration = 2 })
    end,
})
RejoinTab:CreateButton({
    Name = "Ouvrir menu CharacterSelect",
    Callback = function()
        fireSignalSafe(GUI, "Give", "CharacterSelect")
        Rayfield:Notify({ Title = "Rejoin", Content = "Menu ouvert (local)", Duration = 2 })
    end,
})
RejoinTab:CreateButton({
    Name = "Rejouer dernière sélection",
    Callback = function()
        local ok = replaySelection()
        Rayfield:Notify({ Title = "Rejoin", Content = ok and "Sélection rejouée" or "Aucune sélection capturée", Duration = 2 })
    end,
})
RejoinTab:CreateInput({
    Name = "Nom du personnage (fallback)",
    PlaceholderText = "Izzy",
    CurrentValue = "Izzy",
    RemoveTextAfterFocusLost = false,
    Flag = "char_name",
    Callback = function(txt)
        if txt and #txt > 0 then lastCharacter = txt end
    end,
})

-- ===== Joueurs =====
local PlayersTab = Window:CreateTab("Joueurs", 4483362458)
UI.playerPara = PlayersTab:CreateParagraph({ Title = "Joueurs", Content = "(rafraîchir)" })
PlayersTab:CreateButton({ Name = "Rafraîchir", Callback = function() refreshPlayers() end })
PlayersTab:CreateToggle({
    Name = "ESP (nom | perso | équipe)",
    CurrentValue = false,
    Flag = "esp",
    Callback = function(v)
        State.esp = v
        updateESP()
    end,
})

-- ===== Obby / Mouvement =====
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

-- ===== Journal =====
local LogTab = Window:CreateTab("Journal", 4483362458)
UI.logPara = LogTab:CreateParagraph({ Title = "Journal", Content = "(vide)" })
LogTab:CreateButton({
    Name = "Copier le journal",
    Callback = function()
        local txt = table.concat(logLines, "\n")
        if type(setclipboard) == "function" then pcall(setclipboard, txt) end
    end,
})

-- ===== boucles =====
installHook()
startSpy()

task.spawn(function()
    while true do
        task.wait(2)
        if State.autoRefresh then pcall(refreshPlayers) end
    end
end)

task.spawn(function()
    while true do
        task.wait(1.5)
        if State.autoRejoin and localSpectator then
            pcall(forceRejoin)
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(1)
        if State.autoVoteSpam and lastVotePacket and netRemote then
            pcall(function()
                netRemote:FireServer(table.unpack(lastVotePacket.args, 1, lastVotePacket.n))
            end)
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
end)

print("[Baka Final] prêt")