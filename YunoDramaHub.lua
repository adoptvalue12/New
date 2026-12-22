--[[
    Yuno Drama Hub  (Rayfield)
    Built from the Cobalt log 2026-12-22T15_08_05Z (one match, local player = capibara57310 / "Dave").

    Everything marked [LOG] comes from that log. Everything marked [GUESS] is runtime discovery,
    not from the log, and is off by default.
]]

--[[LOGIC_BEGIN]]
-- Pure functions. No Roblox APIs in here, so they can be checked outside the game.
local Logic = {}

-- [LOG] PresetChat incoming: ("Send", <character model>, "[SYSTEM PRESET] Dawn: ", Color3, "Vote Dave")
function Logic.parseVoteChat(prefix, text)
    if type(prefix) ~= "string" or type(text) ~= "string" then return nil end
    local voterChar = prefix:match("^%[SYSTEM PRESET%]%s*(.-):%s*$")
    local target = text:match("^Vote%s+(.-)%s*$")
    if not voterChar or voterChar == "" or not target or target == "" then return nil end
    return voterChar, target
end

-- ballots[voterUsername] = { voterChar = "Dawn", target = "Dave" }  (last announcement wins)
function Logic.tally(ballots)
    local counts = {}
    for _, b in pairs(ballots) do
        counts[b.target] = (counts[b.target] or 0) + 1
    end
    return counts
end

function Logic.votersFor(ballots, target)
    local out = {}
    for user, b in pairs(ballots) do
        if b.target == target then out[#out + 1] = b.voterChar .. " (" .. user .. ")" end
    end
    table.sort(out)
    return out
end

-- [LOG] Playerlist:InvokeServer("GetPlayerList") returns ONE value: an array of
-- { "Player", username, characterName, status }. status is "Spectator", a tribe name
-- ("Bass"/"Trout"/"Frogs"), "Merge" or "Jury". In the log a player became "Jury" right after being voted out.
function Logic.parsePlayerList(raw)
    local rows = {}
    if type(raw) ~= "table" then return rows end
    for _, r in ipairs(raw) do
        if type(r) == "table" and r[1] == "Player" and type(r[2]) == "string"
            and type(r[3]) == "string" and type(r[4]) == "string" then
            rows[#rows + 1] = { user = r[2], char = r[3], status = r[4] }
        end
    end
    return rows
end

function Logic.isActive(status)
    return status ~= "Spectator" and status ~= "Jury"
end

-- returns list of rows that were not Jury before and are Jury now
function Logic.newlyEliminated(prevStatusByUser, rows)
    local out = {}
    for _, r in ipairs(rows) do
        local before = prevStatusByUser[r.user]
        if r.status == "Jury" and before ~= nil and before ~= "Jury" then
            out[#out + 1] = r
        end
    end
    return out
end

-- candidates = { {user=, char=}, ... } from the Voting GUI event.
-- strategy: "Crowd favourite" | "Random (not me)" | "Fixed target"
function Logic.pickVote(candidates, counts, selfUser, strategy, fixedUser, rand)
    local pool = {}
    for _, c in ipairs(candidates) do
        if c.user ~= selfUser then pool[#pool + 1] = c end
    end
    if #pool == 0 then return nil end
    if strategy == "Fixed target" then
        for _, c in ipairs(pool) do
            if c.user == fixedUser then return c.user end
        end
        return nil
    end
    if strategy == "Crowd favourite" then
        local best, bestN = {}, 0
        for _, c in ipairs(pool) do
            local n = counts[c.char] or 0
            if n > bestN then best, bestN = { c }, n
            elseif n == bestN then best[#best + 1] = c end
        end
        if bestN > 0 then return best[rand(1, #best)].user end
    end
    return pool[rand(1, #pool)].user
end

-- [GUESS] name scoring for the obby finish finder
function Logic.scoreName(fullNameLower, partNameLower, hasTouch)
    local score = 0
    local strong = { "finish", "winpad", "victory", "goal", "complete" }
    local weak = { "win", "end", "checkpoint" }
    for _, k in ipairs(strong) do
        if partNameLower:find(k, 1, true) then score = score + 10 end
    end
    for _, k in ipairs(weak) do
        if partNameLower:find(k, 1, true) then score = score + 4 end
    end
    if score == 0 then return 0 end
    if hasTouch then score = score + 5 end
    if fullNameLower:find("obby", 1, true) or fullNameLower:find("challenge", 1, true) then score = score + 3 end
    return score
end
--[[LOGIC_END]]

-- ------------------------------------------------------------------------------------------------
-- Roblox side
-- ------------------------------------------------------------------------------------------------
if getgenv and getgenv().YunoDramaHubUnload then pcall(getgenv().YunoDramaHubUnload) end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

local connections, alive = {}, true
local function track(c) connections[#connections + 1] = c; return c end

-- Rayfield loader. [NOT VERIFIED HERE] I had no network; this is the standard Rayfield loader URL.
local okLoad, Rayfield = pcall(function()
    return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
end)
if not okLoad or type(Rayfield) ~= "table" then
    warn("[YunoDramaHub] Rayfield failed to load: " .. tostring(Rayfield))
    return
end

-- [LOG] remotes: ReplicatedStorage.Events.{Vote, PresetChat, GUI, Playerlist, Notify, PrivateServer, ...}
local Events = ReplicatedStorage:WaitForChild("Events", 10)
local function remote(name)
    return Events and Events:WaitForChild(name, 5) or nil
end
local R = {
    Vote = remote("Vote"),
    PresetChat = remote("PresetChat"),
    GUI = remote("GUI"),
    Playerlist = remote("Playerlist"),
    Notify = remote("Notify"),
    PrivateServer = remote("PrivateServer"),
}

local State = {
    ballots = {},            -- voter username -> {voterChar, target}
    candidates = {},         -- current voting GUI list
    votingOpen = false,
    votedThisRound = false,
    rows = {},               -- last parsed player list
    statusByUser = {},
    charByUser = {},
    userByChar = {},
    selfChar = nil,
    comebacks = "unknown",   -- [LOG] PrivateServer("Comebacks", "Off")
    xp = 0, gems = 0,
    autoVote = false, strategy = "Crowd favourite", fixedUser = nil, voteDelay = 3,
    dangerAlerts = true, elimAlerts = true,
    campaignCooldown = 3, lastCampaign = 0,
    obbyCandidates = {}, obbySelected = nil, obbyAuto = false,
    recording = false, recLines = {},
}

local function firstOf(opt)
    if type(opt) == "table" then return opt[1] end
    return opt
end

local function notify(title, content, dur)
    pcall(function() Rayfield:Notify({ Title = title, Content = content, Duration = dur or 4 }) end)
end

local Window = Rayfield:CreateWindow({
    Name = "Yuno Drama Hub",
    LoadingTitle = "Yuno Drama Hub",
    LoadingSubtitle = "built from your Cobalt log",
    ConfigurationSaving = { Enabled = false },
    KeySystem = false,
})

local TabVotes = Window:CreateTab("Vote Spy", "eye")
local TabVote = Window:CreateTab("Voting", "check")
local TabPlayers = Window:CreateTab("Players", "users")
local TabObby = Window:CreateTab("Obby", "flag")
local TabRec = Window:CreateTab("Recorder", "circle")
local TabInfo = Window:CreateTab("Info", "info")

-- ---------------------------------------------------------------- Vote Spy
TabVotes:CreateSection("Announced votes (preset chat)")
local spyPara = TabVotes:CreateParagraph({ Title = "Nobody has announced a vote yet", Content = "-" })
local dangerLabel = TabVotes:CreateLabel("Votes against you: 0")

local function selfCharName()
    return State.selfChar or State.charByUser[LocalPlayer.Name]
end

local function refreshSpy()
    local counts = Logic.tally(State.ballots)
    local names = {}
    for t in pairs(counts) do names[#names + 1] = t end
    table.sort(names, function(a, b) return counts[a] > counts[b] end)
    local lines = {}
    for _, t in ipairs(names) do
        lines[#lines + 1] = string.format("%s: %d  <-  %s", t, counts[t],
            table.concat(Logic.votersFor(State.ballots, t), ", "))
    end
    local title = (#names == 0) and "Nobody has announced a vote yet" or "Announced votes"
    pcall(function() spyPara:Set({ Title = title, Content = (#lines == 0) and "-" or table.concat(lines, "\n") }) end)
    local me = selfCharName()
    local against = me and counts[me] or 0
    pcall(function() dangerLabel:Set("Votes against you: " .. tostring(against)) end)
    return counts
end

TabVotes:CreateToggle({
    Name = "Alert when someone announces a vote on you",
    CurrentValue = true,
    Flag = "DangerAlerts",
    Callback = function(v) State.dangerAlerts = v end,
})
TabVotes:CreateButton({
    Name = "Clear announced votes",
    Callback = function() State.ballots = {}; refreshSpy() end,
})
TabVotes:CreateParagraph({
    Title = "What this shows",
    Content = "The log only broadcasts the preset-chat messages ('Vote Dave'). The real ballot (Events.Vote) goes "
        .. "to the server and is never sent back to clients, so this is what players announced, not what they cast.",
})

if R.PresetChat then
    track(R.PresetChat.OnClientEvent:Connect(function(kind, who, prefix, _color, text)
        if kind == "Fail" then
            notify("Preset chat rejected", "Server refused the last preset message (cooldown or chat locked).", 3)
            return
        end
        if kind ~= "Send" then return end
        local voterChar, target = Logic.parseVoteChat(prefix, text)
        if not voterChar then return end
        local voterUser = (typeof(who) == "Instance") and who.Name or voterChar
        State.ballots[voterUser] = { voterChar = voterChar, target = target }
        State.charByUser[voterUser] = State.charByUser[voterUser] or voterChar
        State.userByChar[voterChar] = State.userByChar[voterChar] or voterUser
        if voterUser == LocalPlayer.Name then State.selfChar = voterChar end
        refreshSpy()
        local me = selfCharName()
        if State.dangerAlerts and me and target == me and voterUser ~= LocalPlayer.Name then
            notify("Vote on you", voterChar .. " announced a vote for you.", 4)
        end
    end))
end

-- ---------------------------------------------------------------- Voting
local candidateNames = {}
local function candidateLabel(c) return c.char .. " (" .. c.user .. ")" end
local function candidateUserFromLabel(label)
    for _, c in ipairs(State.candidates) do
        if candidateLabel(c) == label then return c.user end
    end
    return nil
end

TabVote:CreateSection("Cast a vote")
local candDropdown = TabVote:CreateDropdown({
    Name = "Candidate (fills when a vote opens)",
    Options = { "-" },
    CurrentOption = { "-" },
    MultipleOptions = false,
    Flag = "VoteCandidate",
    Callback = function(opt) State.fixedUser = candidateUserFromLabel(firstOf(opt)) end,
})

local function refreshCandidates()
    local opts = {}
    for _, c in ipairs(State.candidates) do opts[#opts + 1] = candidateLabel(c) end
    if #opts == 0 then opts = { "-" } end
    pcall(function() candDropdown:Refresh(opts) end)
end

local function castVote(username)
    if not R.Vote then notify("Vote", "Events.Vote was not found.", 4); return false end
    if not State.votingOpen then notify("Vote", "No vote is open right now.", 3); return false end
    local valid = false
    for _, c in ipairs(State.candidates) do if c.user == username then valid = true end end
    if not valid then notify("Vote", "That player is not on the ballot.", 3); return false end
    R.Vote:FireServer(username)   -- [LOG] Event:FireServer("<username>")
    State.votedThisRound = true
    notify("Vote sent", username, 3)
    return true
end

TabVote:CreateButton({
    Name = "Vote for selected candidate",
    Callback = function()
        if State.fixedUser then castVote(State.fixedUser) else notify("Vote", "Pick a candidate first.", 3) end
    end,
})

TabVote:CreateSection("Auto vote")
TabVote:CreateToggle({
    Name = "Auto vote when a vote opens",
    CurrentValue = false,
    Flag = "AutoVote",
    Callback = function(v) State.autoVote = v end,
})
TabVote:CreateDropdown({
    Name = "Auto vote strategy",
    Options = { "Crowd favourite", "Random (not me)", "Fixed target" },
    CurrentOption = { "Crowd favourite" },
    MultipleOptions = false,
    Flag = "AutoStrategy",
    Callback = function(opt) State.strategy = firstOf(opt) end,
})
TabVote:CreateSlider({
    Name = "Delay before auto vote",
    Range = { 0, 15 },
    Increment = 1,
    Suffix = " s",
    CurrentValue = 3,
    Flag = "AutoDelay",
    Callback = function(v) State.voteDelay = v end,
})
TabVote:CreateParagraph({
    Title = "Strategies",
    Content = "Crowd favourite: the non-you candidate with the most announced votes, random if nobody announced.\n"
        .. "Random (not me): random candidate except you.\nFixed target: the candidate selected above.\n"
        .. "Auto vote never votes for you.",
})

TabVote:CreateSection("Sway the table (preset chat)")
local campaignTarget
local campaignDropdown = TabVote:CreateDropdown({
    Name = "Character to announce a vote on",
    Options = { "-" },
    CurrentOption = { "-" },
    MultipleOptions = false,
    Flag = "CampaignTarget",
    Callback = function(opt) campaignTarget = firstOf(opt) end,
})
TabVote:CreateSlider({
    Name = "Cooldown between announcements (uncalibrated)",
    Range = { 1, 15 },
    Increment = 1,
    Suffix = " s",
    CurrentValue = 3,
    Flag = "CampaignCooldown",
    Callback = function(v) State.campaignCooldown = v end,
})
TabVote:CreateButton({
    Name = "Announce 'Vote <character>'",
    Callback = function()
        if not R.PresetChat then notify("Chat", "Events.PresetChat was not found.", 4); return end
        if not campaignTarget or campaignTarget == "-" then notify("Chat", "Pick a character first.", 3); return end
        if os.clock() - State.lastCampaign < State.campaignCooldown then
            notify("Chat", "Cooldown still running.", 2); return
        end
        State.lastCampaign = os.clock()
        R.PresetChat:FireServer("Vote Target", campaignTarget)   -- [LOG] FireServer("Vote Target", "<character>")
    end,
})
TabVote:CreateParagraph({
    Title = "Why a cooldown",
    Content = "In the log the server answered 13 of 15 rapid 'Vote Target' messages with 'Fail'. The server's real "
        .. "limit is not in the log, so the default is a guess.",
})

if R.GUI then
    track(R.GUI.OnClientEvent:Connect(function(action, name, sub, list)
        -- [LOG] ("Give","Voting","Voting",{{user,char},...})  and  ("Remove","Voting")
        if action == "Give" and name == "Voting" and sub == "Voting" and type(list) == "table" then
            State.candidates = {}
            for _, e in ipairs(list) do
                if type(e) == "table" and type(e[1]) == "string" and type(e[2]) == "string" then
                    State.candidates[#State.candidates + 1] = { user = e[1], char = e[2] }
                    State.charByUser[e[1]] = e[2]
                    State.userByChar[e[2]] = e[1]
                    if e[1] == LocalPlayer.Name then State.selfChar = e[2] end
                end
            end
            State.votingOpen = true
            State.votedThisRound = false
            refreshCandidates()
            notify("Vote open", #State.candidates .. " on the ballot", 3)
            if State.autoVote then
                task.delay(State.voteDelay, function()
                    if not alive or not State.autoVote or not State.votingOpen or State.votedThisRound then return end
                    local pick = Logic.pickVote(State.candidates, Logic.tally(State.ballots), LocalPlayer.Name,
                        State.strategy, State.fixedUser, math.random)
                    if pick then castVote(pick) else notify("Auto vote", "No valid pick (fixed target not on ballot?).", 4) end
                end)
            end
        elseif action == "Remove" and name == "Voting" then
            State.votingOpen = false
        end
    end))
end

-- ---------------------------------------------------------------- Players
TabPlayers:CreateSection("Match state")
local alivePara = TabPlayers:CreateParagraph({ Title = "Waiting for player list", Content = "-" })
local comebackLabel = TabPlayers:CreateLabel("Server comebacks setting: unknown")
TabPlayers:CreateToggle({
    Name = "Alert when someone is eliminated (moves to Jury)",
    CurrentValue = true,
    Flag = "ElimAlerts",
    Callback = function(v) State.elimAlerts = v end,
})

local function rebuildCampaignOptions()
    local opts = {}
    for _, r in ipairs(State.rows) do
        if Logic.isActive(r.status) and r.user ~= LocalPlayer.Name then opts[#opts + 1] = r.char end
    end
    table.sort(opts)
    if #opts == 0 then opts = { "-" } end
    pcall(function() campaignDropdown:Refresh(opts) end)
end

local function pollPlayerList()
    if not R.Playerlist then return end
    local ok, raw = pcall(function() return R.Playerlist:InvokeServer("GetPlayerList") end)
    if not ok then return end
    local rows = Logic.parsePlayerList(raw)
    if #rows == 0 then return end
    local out = Logic.newlyEliminated(State.statusByUser, rows)
    State.rows = rows
    local lines, groups = {}, {}
    for _, r in ipairs(rows) do
        State.statusByUser[r.user] = r.status
        State.charByUser[r.user] = r.char
        State.userByChar[r.char] = r.user
        if r.user == LocalPlayer.Name and r.char ~= r.user then State.selfChar = r.char end
        if r.status ~= "Spectator" then
            groups[r.status] = groups[r.status] or {}
            table.insert(groups[r.status], r.char .. " (" .. r.user .. ")")
        end
    end
    local order = {}
    for k in pairs(groups) do order[#order + 1] = k end
    table.sort(order)
    for _, k in ipairs(order) do
        table.sort(groups[k])
        lines[#lines + 1] = k .. ": " .. table.concat(groups[k], ", ")
    end
    pcall(function()
        alivePara:Set({ Title = "Players by status", Content = (#lines == 0) and "Nobody is in a match." or table.concat(lines, "\n") })
    end)
    rebuildCampaignOptions()
    if #out > 0 then
        State.ballots = {}
        refreshSpy()
        for _, r in ipairs(out) do
            if State.elimAlerts then notify("Eliminated", r.char .. " (" .. r.user .. ") went to the jury", 5) end
        end
    end
end

TabPlayers:CreateButton({ Name = "Refresh player list now", Callback = pollPlayerList })

if R.PrivateServer then
    track(R.PrivateServer.OnClientEvent:Connect(function(setting, value)
        if setting == "Comebacks" then   -- [LOG] ("Comebacks","Off")
            State.comebacks = tostring(value)
            pcall(function() comebackLabel:Set("Server comebacks setting: " .. State.comebacks) end)
        end
    end))
end

if R.Notify then
    track(R.Notify.OnClientEvent:Connect(function(kind, amount)
        if kind == "XP" and type(amount) == "number" then State.xp = State.xp + amount end
        if kind == "Gems" and type(amount) == "number" then State.gems = State.gems + amount end
    end))
end
local statsLabel = TabPlayers:CreateLabel("Session: +0 XP, +0 gems")
task.spawn(function()
    while alive do
        pcall(function() statsLabel:Set(string.format("Session: +%d XP, +%d gems", State.xp, State.gems)) end)
        task.wait(2)
    end
end)

task.spawn(function()
    while alive do
        pollPlayerList()
        task.wait(5)   -- the game itself polls about every 6 s in the log
    end
end)

-- ---------------------------------------------------------------- Obby  [GUESS]
TabObby:CreateParagraph({
    Title = "Not from the log",
    Content = "The log contains no obby remote and no finish event. This tab scans the workspace for parts whose names "
        .. "look like a finish pad and lets you teleport or fire a touch on one. It is a heuristic: it may find "
        .. "nothing or the wrong part. Use the Recorder tab during an obby to get the real answer.",
})
local obbyDropdown = TabObby:CreateDropdown({
    Name = "Finish candidates",
    Options = { "-" },
    CurrentOption = { "-" },
    MultipleOptions = false,
    Flag = "ObbyCandidate",
    Callback = function(opt)
        local label = firstOf(opt)
        for _, c in ipairs(State.obbyCandidates) do
            if c.label == label then State.obbySelected = c.part end
        end
    end,
})

local function rootPart()
    local ch = LocalPlayer.Character
    return ch and ch:FindFirstChild("HumanoidRootPart")
end

local function scanObby()
    local found, n = {}, 0
    for _, d in ipairs(workspace:GetDescendants()) do
        n = n + 1
        if n % 1000 == 0 then task.wait() end
        if d:IsA("BasePart") then
            local hasTouch = d:FindFirstChildOfClass("TouchInterest") ~= nil
            local score = Logic.scoreName(d:GetFullName():lower(), d.Name:lower(), hasTouch)
            if score > 0 then
                found[#found + 1] = { part = d, score = score,
                    label = string.format("[%d] %s", score, d:GetFullName()) }
            end
        end
    end
    table.sort(found, function(a, b) return a.score > b.score end)
    while #found > 25 do table.remove(found) end
    State.obbyCandidates = found
    local opts = {}
    for _, c in ipairs(found) do opts[#opts + 1] = c.label end
    if #opts == 0 then opts = { "-" } end
    pcall(function() obbyDropdown:Refresh(opts) end)
    notify("Obby scan", #found .. " candidate(s)", 3)
end

local function validPart(p) return p and p.Parent ~= nil end
TabObby:CreateButton({ Name = "Scan workspace for finish candidates", Callback = function() task.spawn(scanObby) end })
TabObby:CreateButton({
    Name = "Teleport to selected",
    Callback = function()
        local hrp = rootPart()
        if not hrp then notify("Obby", "No character.", 3); return end
        if not validPart(State.obbySelected) then notify("Obby", "Select a candidate first.", 3); return end
        hrp.CFrame = State.obbySelected.CFrame + Vector3.new(0, 4, 0)
    end,
})
local function touchSelected()
    local hrp = rootPart()
    if not hrp or not validPart(State.obbySelected) then return false end
    if type(firetouchinterest) ~= "function" then notify("Obby", "Executor has no firetouchinterest.", 4); return false end
    firetouchinterest(hrp, State.obbySelected, 0)
    task.wait(0.1)
    firetouchinterest(hrp, State.obbySelected, 1)
    return true
end
TabObby:CreateButton({ Name = "Touch selected (firetouchinterest)", Callback = touchSelected })
TabObby:CreateToggle({
    Name = "Auto touch selected every 2 s",
    CurrentValue = false,
    Flag = "ObbyAuto",
    Callback = function(v) State.obbyAuto = v end,
})
task.spawn(function()
    while alive do
        if State.obbyAuto then pcall(touchSelected) end
        task.wait(2)
    end
end)

-- ---------------------------------------------------------------- Recorder
-- Passive: connects to OnClientEvent of every RemoteEvent under ReplicatedStorage.Events and writes what the
-- server sends. Use it while you get eliminated, during a comeback round and during an obby.
local function ser(v, depth)
    depth = depth or 0
    local t = typeof(v)
    if t == "string" then return string.format("%q", v) end
    if t == "Instance" then return "<" .. v.ClassName .. " " .. v:GetFullName() .. ">" end
    if t == "table" then
        if depth >= 3 then return "{...}" end
        local parts, n = {}, 0
        for k, x in pairs(v) do
            n = n + 1
            if n > 30 then parts[#parts + 1] = "..."; break end
            parts[#parts + 1] = "[" .. ser(k, depth + 1) .. "]=" .. ser(x, depth + 1)
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return tostring(v)
end

local recCount = 0
local function record(remoteName, ...)
    if not State.recording then return end
    local a = { ... }
    -- noise seen in the log: Camera "Fix", ClientOnlyChange "DirectionBeam"
    if remoteName == "Camera" and a[1] == "Fix" then return end
    if remoteName == "ClientOnlyChange" and a[1] == "DirectionBeam" then return end
    local args = {}
    for i = 1, select("#", ...) do args[i] = ser(a[i]) end
    State.recLines[#State.recLines + 1] = string.format("%s  %s(%s)", os.date("%H:%M:%S"), remoteName, table.concat(args, ", "))
    recCount = recCount + 1
    if #State.recLines > 3000 then table.remove(State.recLines, 1) end
end

local hooked = {}
local function hookRemote(inst)
    if hooked[inst] or not inst:IsA("RemoteEvent") then return end
    hooked[inst] = true
    track(inst.OnClientEvent:Connect(function(...) record(inst.Name, ...) end))
end
if Events then
    for _, c in ipairs(Events:GetChildren()) do hookRemote(c) end
    track(Events.ChildAdded:Connect(hookRemote))
end

local recLabel = TabRec:CreateLabel("Recorded: 0 lines")
TabRec:CreateToggle({
    Name = "Record server events",
    CurrentValue = false,
    Flag = "Recording",
    Callback = function(v) State.recording = v end,
})
TabRec:CreateButton({
    Name = "Save recording to a file",
    Callback = function()
        if type(writefile) ~= "function" then notify("Recorder", "Executor has no writefile.", 4); return end
        pcall(function() if makefolder and not isfolder("YunoDramaHub") then makefolder("YunoDramaHub") end end)
        local path = "YunoDramaHub/recording_" .. os.time() .. ".txt"
        local ok, err = pcall(writefile, path, table.concat(State.recLines, "\n"))
        notify("Recorder", ok and ("Saved " .. path) or ("Save failed: " .. tostring(err)), 5)
    end,
})
TabRec:CreateButton({ Name = "Clear recording", Callback = function() State.recLines = {}; recCount = 0 end })
task.spawn(function()
    while alive do
        pcall(function() recLabel:Set("Recorded: " .. #State.recLines .. " lines") end)
        task.wait(1)
    end
end)

-- ---------------------------------------------------------------- Info
TabInfo:CreateParagraph({
    Title = "Built from the log",
    Content = "Vote Spy, Voting, auto vote, preset-chat announcements, player list, elimination alerts, server comebacks "
        .. "setting, XP/gem totals.",
})
TabInfo:CreateParagraph({
    Title = "Not possible from this log",
    Content = "Staying in the game when everyone votes you out, and coming back after elimination: elimination and "
        .. "comebacks are decided by the server. The log shows no remote that asks for either, and the match's "
        .. "private-server setting 'Comebacks' was Off. Auto win obby: the log has no obby at all. Record one with "
        .. "the Recorder tab (and Cobalt for outgoing calls) and I can wire the real remote.",
})
TabInfo:CreateParagraph({
    Title = "Left untouched on purpose",
    Content = "ReplicatedStorage['a4b97850-...'] is an obfuscated remote wrapper (Loader/Client module, 'Mode = Fire'). "
        .. "No feature here needs it, so the hub does not touch or connect to it.",
})

local function unload()
    alive = false
    State.autoVote, State.obbyAuto, State.recording = false, false, false
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    connections = {}
    pcall(function() Rayfield:Destroy() end)
end
TabInfo:CreateButton({ Name = "Unload hub", Callback = unload })
if getgenv then getgenv().YunoDramaHubUnload = unload end

pollPlayerList()
notify("Yuno Drama Hub", "Loaded. Open the Players tab to check the match state.", 5)
