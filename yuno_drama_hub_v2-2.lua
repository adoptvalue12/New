--[[
    Yuno Drama Hub v2  (Rayfield)
    Built from the Cobalt log 2026-12-22T15_08_05Z (one match, local player = capibara57310 / "Dave").

    MEASURED in the log:
      Events.PresetChat  OnClientEvent("Send", char, prefix, color, text) | ("Fail")
      Events.PresetChat  FireServer("Vote Target", "<Character>") and FireServer("Placement", "6th")
      Events.GUI         OnClientEvent("Give"/"Remove", name [, sub, list]); Voting/Voting = ballot, Voting/JuryList = jurors
      Events.Playerlist  InvokeServer("GetPlayerList") -> { {"Player", user, char, status}, ... }
                         statuses seen: Spectator, Merge, Trout, Frogs, Bass, Jury
      Events.Vote        FireServer("<username>")
      Events.PrivateServer OnClientEvent("Comebacks", "Off")
    NOT in the log: any obby remote or finish event, any revive/comeback remote, any server-side sound remote.
    Those parts are heuristic or local-only and are labelled that way in the UI.
]]

--[[LOGIC_BEGIN]]
local Logic = {}

function Logic.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function Logic.parseVoteChat(prefix, text)
    if type(prefix) ~= "string" or type(text) ~= "string" then return nil end
    local voterChar = prefix:match("^%[SYSTEM PRESET%]%s*(.-):%s*$")
    local target = text:match("^Vote%s+(.-)%s*$")
    if not voterChar or voterChar == "" or not target or target == "" then return nil end
    return voterChar, target
end

function Logic.formatVoteLine(voterChar, voterUser, target)
    return string.format("%s (%s) announced: Vote %s", voterChar, voterUser, target)
end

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

-- Rows come as {"Player", user, user, "Spectator"} (the lobby entry) and {"Player", user, char, status}.
function Logic.isActive(status)
    return status ~= "Spectator" and status ~= "Jury"
end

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

-- Parses the {{user, char}, ...} list used by Voting/Voting and Voting/JuryList.
function Logic.parsePairList(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for _, e in ipairs(list) do
        if type(e) == "table" and type(e[1]) == "string" and type(e[2]) == "string" then
            out[#out + 1] = { user = e[1], char = e[2] }
        end
    end
    return out
end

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

-- Heuristic only: nothing in the log names a finish part. Names are normalised (lowercase, letters and digits only).
local PAD_STRONG = { "finish", "winpad", "winner", "victory", "endpad", "finalpad", "completed", "wincircle",
    "winzone", "winarea", "winbrick", "winpart", "winplate", "winbutton", "podium", "trophy", "goalpad",
    "obbyend", "obbywin", "endofobby", "courseend", "wintouch", "wincheckpoint", "touchtowin", "touchwin" }
local PAD_MEDIUM = { "complete", "final", "reward", "prize", "portal", "endzone", "winning", "goal", "summit",
    "congrat", "celebrat" }
local PAD_EXACT = { "win", "end", "pad", "flag", "exit", "top", "last", "touch", "button", "goal", "finish",
    "victory", "winner", "done" }
local PAD_BAD = { "spawn", "start", "kill", "lava", "death", "trap", "damage", "hazard", "jumppad", "bouncepad",
    "speedpad", "boost", "window", "checkpoint", "respawn", "spike", "void", "acid", "poison", "fire", "shop" }

local function normName(s) return (tostring(s):lower():gsub("[^%a%d]", "")) end
local function hasAny(s, list)
    for _, k in ipairs(list) do
        if s:find(k, 1, true) then return k end
    end
    return nil
end
-- exact word, optionally followed by digits ("pad", "pad2", "end1")
local function exactAny(s, list)
    local base = s:gsub("%d+$", "")
    for _, k in ipairs(list) do
        if base == k then return k end
    end
    return nil
end

function Logic.normName(s) return normName(s) end

function Logic.scoreName(fullNameLower, partNameLower, hasTouch)
    local name = normName(partNameLower)
    local path = normName(fullNameLower)
    local strong = hasAny(name, PAD_STRONG)
    if hasAny(name, PAD_BAD) and not strong then return 0 end
    local score = 0
    if strong then
        score = 10
    elseif hasAny(name, PAD_MEDIUM) then
        score = 5
    elseif exactAny(name, PAD_EXACT) then
        score = 4
    end
    if score == 0 then
        -- a touch trigger inside a model/folder named like a finish ("Finish/Part")
        local parentPath = path:sub(1, math.max(0, #path - #name))
        if hasTouch and hasAny(parentPath, PAD_STRONG) and not hasAny(parentPath, PAD_BAD) then score = 6 end
    end
    if score == 0 then return 0 end
    if hasTouch then score = score + 5 end
    if fullNameLower:find("obby", 1, true) or fullNameLower:find("challenge", 1, true) then score = score + 3 end
    return score
end

-- Parts inside workspace.Assets.Challenge (the only challenge path the log shows) that are touch triggers
-- get a small base score even when their name says nothing.
function Logic.scoreTouchInChallenge(fullNameLower, hasTouch)
    if hasTouch and fullNameLower:find("assets.challenge", 1, true) then return 2 end
    return 0
end

-- Higher score first; ties broken by higher Y (obby finish pads are usually the highest touch part).
function Logic.compareCandidates(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return (a.y or 0) > (b.y or 0)
end

function Logic.finite(n)
    return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end
--[[LOGIC_END]]

if getgenv and getgenv().YunoDramaHubUnload then pcall(getgenv().YunoDramaHubUnload) end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")
local LocalPlayer = Players.LocalPlayer

local connections, alive = {}, true
local function track(c) connections[#connections + 1] = c; return c end

local okLoad, Rayfield = pcall(function()
    return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
end)
if not okLoad or type(Rayfield) ~= "table" then
    warn("[YunoDramaHub] Rayfield failed to load: " .. tostring(Rayfield))
    return
end

-- Non-blocking remote resolution
local Events = ReplicatedStorage:FindFirstChild("Events")
local R = { Vote = nil, PresetChat = nil, GUI = nil, Playerlist = nil, Notify = nil, PrivateServer = nil, Sprint = nil }
local function refreshRemotes()
    if not Events then Events = ReplicatedStorage:FindFirstChild("Events") end
    if not Events then return end
    R.Vote = R.Vote or Events:FindFirstChild("Vote")
    R.PresetChat = R.PresetChat or Events:FindFirstChild("PresetChat")
    R.GUI = R.GUI or Events:FindFirstChild("GUI")
    R.Playerlist = R.Playerlist or Events:FindFirstChild("Playerlist")
    R.Notify = R.Notify or Events:FindFirstChild("Notify")
    R.PrivateServer = R.PrivateServer or Events:FindFirstChild("PrivateServer")
    R.Sprint = R.Sprint or Events:FindFirstChild("Sprint")
end
refreshRemotes()

local State = {
    ballots = {},
    candidates = {},
    votingOpen = false,
    votedThisRound = false,
    rows = {},
    statusByUser = {},
    charByUser = {},
    userByChar = {},
    selfChar = nil,
    comebacks = "unknown",
    xp = 0, gems = 0,
    autoVote = false, strategy = "Crowd favourite", fixedUser = nil, voteDelay = 3,
    dangerAlerts = true, elimAlerts = true, voteAlerts = true, consoleLog = true, soundAlerts = true,
    campaignCooldown = 3, lastCampaign = 0,
    obbyCandidates = {}, obbySelected = nil, obbyAuto = false, obbyInterval = 2, obbyLastFire = 0,
    recording = false, recLines = {},
    iAmJury = false,
    -- movement
    walkEnabled = false, walkSpeed = 32, origWalkSpeed = nil,
    jumpEnabled = false, jumpPower = 80, origJumpPower = nil, origUseJumpPower = nil,
    infJump = false, noclip = false, antiAfk = true, fullbright = false,
    -- troll
    spin = false, spinSpeed = 20, sit = false,
    soundId = "", soundVolume = 1, soundLoop = false, currentSound = nil,
    placementPick = "1st", chatSpamOn = false, chatSpamText = "Vote Target", chatSpamTarget = nil,
}

local function firstOf(opt)
    if type(opt) == "table" then return opt[1] end
    return opt
end

local function notify(title, content, dur)
    pcall(function() Rayfield:Notify({ Title = title, Content = content, Duration = dur or 4 }) end)
end

local function say(...)
    if State.consoleLog then print("[YunoDramaHub]", ...) end
end

-- Built-in client sounds. Not verified in this session: every play goes through pcall.
local BuiltinSounds = {
    ["Ping"] = "rbxasset://sounds/electronicpingshort.wav",
    ["Jump"] = "rbxasset://sounds/action_jump.mp3",
    ["Splash"] = "rbxasset://sounds/impact_water.mp3",
}
local function playLocalSound(id, volume, looped)
    if type(id) ~= "string" or id == "" then return nil end
    local ok, s = pcall(function()
        local snd = Instance.new("Sound")
        snd.SoundId = id
        snd.Volume = Logic.clamp(tonumber(volume) or 1, 0, 10)
        snd.Looped = looped and true or false
        snd.Parent = SoundService
        snd:Play()
        if not looped then
            task.delay(15, function() pcall(function() snd:Destroy() end) end)
        end
        return snd
    end)
    return ok and s or nil
end
local function alertSound()
    if State.soundAlerts then playLocalSound(BuiltinSounds["Ping"], 1, false) end
end

local function myHumanoid()
    local ch = LocalPlayer.Character
    return ch and ch:FindFirstChildOfClass("Humanoid")
end
local function rootPart()
    local ch = LocalPlayer.Character
    return ch and ch:FindFirstChild("HumanoidRootPart")
end

local Window = Rayfield:CreateWindow({
    Name = "Yuno Drama Hub v2",
    LoadingTitle = "Yuno Drama Hub",
    LoadingSubtitle = "built from your Cobalt log",
    ConfigurationSaving = { Enabled = false },
    KeySystem = false,
})

local TabVotes = Window:CreateTab("Vote Spy", 4483362458)
local TabVote = Window:CreateTab("Voting", 4483362458)
local TabPlayers = Window:CreateTab("Players", 4483362458)
local TabObby = Window:CreateTab("Obby", 4483362458)
local TabMove = Window:CreateTab("Movement", 4483362458)
local TabTroll = Window:CreateTab("Troll", 4483362458)
local TabRec = Window:CreateTab("Recorder", 4483362458)
local TabInfo = Window:CreateTab("Info", 4483362458)

local pollPlayerList -- forward declaration, defined in the Players section

-- ---------------------------------------------------------------- Vote Spy
TabVotes:CreateSection("Announced votes (preset chat)")
local spyPara = TabVotes:CreateParagraph({ Title = "Nobody has announced a vote yet", Content = "-" })
local dangerPara = TabVotes:CreateParagraph({ Title = "Danger", Content = "Votes against you: 0" })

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
    pcall(function() dangerPara:Set({ Title = "Danger", Content = "Votes against you: " .. tostring(against) }) end)
    return counts
end

TabVotes:CreateToggle({
    Name = "Notify on EVERY announced vote (who votes who)",
    CurrentValue = true,
    Flag = "VoteAlerts",
    Callback = function(v) State.voteAlerts = v end,
})
TabVotes:CreateToggle({
    Name = "Extra alert when someone announces a vote on you",
    CurrentValue = true,
    Flag = "DangerAlerts",
    Callback = function(v) State.dangerAlerts = v end,
})
TabVotes:CreateToggle({
    Name = "Print events to the console (F9)",
    CurrentValue = true,
    Flag = "ConsoleLog",
    Callback = function(v) State.consoleLog = v end,
})
TabVotes:CreateToggle({
    Name = "Play a local ping on alerts (only you hear it)",
    CurrentValue = true,
    Flag = "SoundAlerts",
    Callback = function(v) State.soundAlerts = v end,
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

local function handlePresetChat(kind, who, prefix, _color, text)
    if kind == "Fail" then
        notify("Preset chat rejected", "Server refused the last preset message (cooldown or chat locked).", 3)
        return
    end
    if kind ~= "Send" then return end
    local voterChar, target = Logic.parseVoteChat(prefix, text)
    if not voterChar then return end
    local voterUser
    if typeof(who) == "Instance" then
        if who:IsA("Player") then
            voterUser = who.Name
        else
            voterUser = State.userByChar[voterChar] or who.Name
        end
    else
        voterUser = tostring(who or voterChar)
    end
    local previous = State.ballots[voterUser]
    State.ballots[voterUser] = { voterChar = voterChar, target = target }
    State.charByUser[voterUser] = State.charByUser[voterUser] or voterChar
    State.userByChar[voterChar] = State.userByChar[voterChar] or voterUser
    if voterUser == LocalPlayer.Name then State.selfChar = voterChar end
    refreshSpy()

    local changed = not previous or previous.target ~= target
    if not changed then return end
    local line = Logic.formatVoteLine(voterChar, voterUser, target)
    say(line)
    local me = selfCharName()
    local onMe = me and target == me and voterUser ~= LocalPlayer.Name
    if State.voteAlerts and voterUser ~= LocalPlayer.Name then
        notify(onMe and "Vote on YOU" or "Vote announced", line, onMe and 5 or 3)
    elseif State.dangerAlerts and onMe then
        notify("Vote on you", voterChar .. " announced a vote for you.", 4)
    end
    if onMe and State.dangerAlerts then alertSound() end
end

-- ---------------------------------------------------------------- Voting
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
    CurrentOption = "-",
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
    refreshRemotes()
    if not R.Vote then notify("Vote", "Events.Vote was not found.", 4); return false end
    if not State.votingOpen then notify("Vote", "No vote is open right now.", 3); return false end
    local valid = false
    for _, c in ipairs(State.candidates) do if c.user == username then valid = true end end
    if not valid then notify("Vote", "That player is not on the ballot.", 3); return false end
    R.Vote:FireServer(username)
    State.votedThisRound = true
    notify("Vote sent", username, 3)
    say("You voted for", username)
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
    CurrentOption = "Crowd favourite",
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
    CurrentOption = "-",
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
        refreshRemotes()
        if not R.PresetChat then notify("Chat", "Events.PresetChat was not found.", 4); return end
        if not campaignTarget or campaignTarget == "-" then notify("Chat", "Pick a character first.", 3); return end
        if os.clock() - State.lastCampaign < State.campaignCooldown then
            notify("Chat", "Cooldown still running.", 2); return
        end
        State.lastCampaign = os.clock()
        R.PresetChat:FireServer("Vote Target", campaignTarget)
    end,
})
TabVote:CreateParagraph({
    Title = "Why a cooldown",
    Content = "In the log the server answered 13 of 15 rapid 'Vote Target' messages with 'Fail'. The server's real "
        .. "limit is not in the log, so the default is a guess.",
})

local function handleGUI(action, name, sub, list)
    if action == "Give" and name == "Voting" and sub == "Voting" and type(list) == "table" then
        State.candidates = Logic.parsePairList(list)
        for _, c in ipairs(State.candidates) do
            State.charByUser[c.user] = c.char
            State.userByChar[c.char] = c.user
            if c.user == LocalPlayer.Name then State.selfChar = c.char end
        end
        State.votingOpen = true
        State.votedThisRound = false
        refreshCandidates()
        notify("Vote open", #State.candidates .. " on the ballot", 3)
        say("Vote opened with " .. #State.candidates .. " candidates")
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
        -- The elimination happens right after the vote closes: poll quickly, then once more.
        task.delay(1.5, function() if alive then pcall(pollPlayerList) end end)
        task.delay(5, function() if alive then pcall(pollPlayerList) end end)
    elseif action == "Give" and name == "Voting" and sub == "JuryList" then
        local jurors = Logic.parsePairList(list)
        local names = {}
        for _, j in ipairs(jurors) do
            names[#names + 1] = j.char .. " (" .. j.user .. ")"
            if j.user == LocalPlayer.Name and not State.iAmJury then
                State.iAmJury = true
                notify("You were eliminated", "You are on the jury list.", 6)
                say("You are on the jury list")
                alertSound()
            end
        end
        say("Jury list: " .. (#names > 0 and table.concat(names, ", ") or "-"))
        task.delay(1, function() if alive then pcall(pollPlayerList) end end)
    end
end

-- ---------------------------------------------------------------- Players
TabPlayers:CreateSection("Match state")
local alivePara = TabPlayers:CreateParagraph({ Title = "Waiting for player list", Content = "-" })
local comebackPara = TabPlayers:CreateParagraph({ Title = "Comebacks setting", Content = "Server comebacks setting: unknown" })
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

local onRowsUpdated = {} -- callbacks (troll tab dropdowns) run after each player-list refresh

pollPlayerList = function()
    refreshRemotes()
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
        if r.user == LocalPlayer.Name and r.status == "Jury" then State.iAmJury = true end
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
    for _, cb in ipairs(onRowsUpdated) do pcall(cb) end
    if #out > 0 then
        State.ballots = {}
        refreshSpy()
        for _, r in ipairs(out) do
            local msg = r.char .. " (" .. r.user .. ") went to the jury"
            say("ELIMINATED: " .. msg)
            if r.user == LocalPlayer.Name then
                notify("You were eliminated", msg, 6)
            elseif State.elimAlerts then
                notify("Eliminated", msg, 5)
            end
            alertSound()
        end
    end
end

TabPlayers:CreateButton({ Name = "Refresh player list now", Callback = function() task.spawn(pollPlayerList) end })

local function handlePrivateServer(setting, value)
    if setting == "Comebacks" then
        State.comebacks = tostring(value)
        pcall(function() comebackPara:Set({ Title = "Comebacks setting", Content = "Server comebacks setting: " .. State.comebacks }) end)
    end
end

local function handleNotify(kind, amount)
    if kind == "XP" and type(amount) == "number" then State.xp = State.xp + amount end
    if kind == "Gems" and type(amount) == "number" then State.gems = State.gems + amount end
end

local statsPara = TabPlayers:CreateParagraph({ Title = "Session", Content = "Session: +0 XP, +0 gems" })
task.spawn(function()
    while alive do
        pcall(function() statsPara:Set({ Title = "Session", Content = string.format("Session: +%d XP, +%d gems", State.xp, State.gems) }) end)
        task.wait(2)
    end
end)

task.spawn(function()
    while alive do
        pcall(pollPlayerList)
        task.wait(4)
    end
end)

-- ---------------------------------------------------------------- Obby
TabObby:CreateParagraph({
    Title = "Honest status",
    Content = "The log contains no obby remote and no finish event, so 'auto win' here is a heuristic: it scans the "
        .. "workspace for a finish-looking part (names like Finish/WinPad, touch triggers inside workspace.Assets.Challenge), "
        .. "teleports to it and fires a touch. It may pick the wrong part or find nothing. 'Dump Challenge tree' prints "
        .. "what the game really has so the finish part can be pinned down exactly.",
})
local obbyDropdown = TabObby:CreateDropdown({
    Name = "Finish candidates",
    Options = { "-" },
    CurrentOption = "-",
    MultipleOptions = false,
    Flag = "ObbyCandidate",
    Callback = function(opt)
        local label = firstOf(opt)
        for _, c in ipairs(State.obbyCandidates) do
            if c.label == label then State.obbySelected = c.part end
        end
    end,
})

local function validPart(p) return p ~= nil and p.Parent ~= nil end

local function scanObby(silent)
    local found, n = {}, 0
    for _, d in ipairs(workspace:GetDescendants()) do
        n = n + 1
        if n % 1000 == 0 then task.wait() end
        if d:IsA("BasePart") then
            local full = d:GetFullName():lower()
            local hasTouch = d:FindFirstChildOfClass("TouchInterest") ~= nil
            local score = Logic.scoreName(full, d.Name:lower(), hasTouch)
            if score == 0 then score = Logic.scoreTouchInChallenge(full, hasTouch) end
            if score > 0 and Logic.finite(d.Position.Y) then
                found[#found + 1] = { part = d, score = score, y = d.Position.Y,
                    label = string.format("[%d] %s", score, d:GetFullName()) }
            end
        end
    end
    table.sort(found, Logic.compareCandidates)
    while #found > 25 do table.remove(found) end
    State.obbyCandidates = found
    local opts = {}
    for _, c in ipairs(found) do opts[#opts + 1] = c.label end
    if #opts == 0 then opts = { "-" } end
    pcall(function() obbyDropdown:Refresh(opts) end)
    if not silent then notify("Obby scan", #found .. " candidate(s)", 3) end
    say("Obby scan found " .. #found .. " candidate(s)")
    if #found == 0 and workspace.StreamingEnabled then
        notify("Obby", "StreamingEnabled is on: the pad may not exist on your client until you are near it.", 7)
    end
    return found
end

TabObby:CreateButton({ Name = "Scan workspace for finish candidates", Callback = function() task.spawn(scanObby, false) end })

local function dumpChallenge()
    local assets = workspace:FindFirstChild("Assets")
    local ch = assets and assets:FindFirstChild("Challenge")
    if not ch then notify("Obby", "workspace.Assets.Challenge does not exist right now.", 4); return end
    local lines, n = {}, 0
    for _, d in ipairs(ch:GetDescendants()) do
        n = n + 1
        if n > 600 then lines[#lines + 1] = "... truncated at 600 entries"; break end
        local extra = ""
        if d:IsA("BasePart") then
            local p = d.Position
            extra = string.format("  pos=(%.0f, %.0f, %.0f)%s", p.X, p.Y, p.Z,
                d:FindFirstChildOfClass("TouchInterest") and "  TOUCH" or "")
        end
        lines[#lines + 1] = d.ClassName .. "  " .. d:GetFullName() .. extra
    end
    local text = table.concat(lines, "\n")
    print("[YunoDramaHub] workspace.Assets.Challenge (" .. #lines .. " entries)\n" .. text)
    if type(writefile) == "function" then
        pcall(function() if makefolder and not isfolder("YunoDramaHub") then makefolder("YunoDramaHub") end end)
        local path = "YunoDramaHub/challenge_" .. os.time() .. ".txt"
        local ok = pcall(writefile, path, text)
        notify("Challenge dump", ok and ("Printed to console and saved " .. path) or "Printed to console (save failed)", 5)
    else
        notify("Challenge dump", "Printed to the console (executor has no writefile).", 5)
    end
end
TabObby:CreateButton({ Name = "Dump Challenge tree (console + file)", Callback = dumpChallenge })

local function identifyUnderfoot()
    local hrp = rootPart()
    if not hrp then notify("Obby", "No character.", 3); return end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LocalPlayer.Character }
    local res = workspace:Raycast(hrp.Position, Vector3.new(0, -25, 0), params)
    if not res or not res.Instance then notify("Obby", "Nothing under you within 25 studs.", 4); return end
    local part = res.Instance
    local hasTouch = part:FindFirstChildOfClass("TouchInterest") ~= nil
    local lines = { "Under you: " .. part.ClassName .. "  " .. part:GetFullName() .. (hasTouch and "  TOUCH" or "") }
    local parent = part.Parent
    if parent then
        local n = 0
        for _, sib in ipairs(parent:GetChildren()) do
            if sib:IsA("BasePart") and sib ~= part then
                n = n + 1
                if n > 30 then lines[#lines + 1] = "..."; break end
                lines[#lines + 1] = "  sibling: " .. sib.Name .. (sib:FindFirstChildOfClass("TouchInterest") and "  TOUCH" or "")
            end
        end
    end
    print("[YunoDramaHub]\n" .. table.concat(lines, "\n"))
    State.obbySelected = part
    local label = "[you] " .. part:GetFullName()
    State.obbyCandidates[#State.obbyCandidates + 1] = { part = part, score = 99, y = part.Position.Y, label = label }
    local opts = {}
    for _, c in ipairs(State.obbyCandidates) do opts[#opts + 1] = c.label end
    pcall(function() obbyDropdown:Refresh(opts) end)
    notify("Obby", (hasTouch and "Touch part selected: " or "Selected (no TouchInterest): ") .. part.Name, 6)
end
TabObby:CreateButton({ Name = "Identify the part under me (stand on the pad first)", Callback = identifyUnderfoot })

local teleportBefore = true
TabObby:CreateToggle({
    Name = "Teleport to the part before touching",
    CurrentValue = true,
    Flag = "ObbyTeleportFirst",
    Callback = function(v) teleportBefore = v end,
})

local function touchSelected()
    local hrp = rootPart()
    if not hrp or not validPart(State.obbySelected) then return false end
    local hum = myHumanoid()
    if hum and hum.Health <= 0 then return false end
    if teleportBefore then hrp.CFrame = State.obbySelected.CFrame + Vector3.new(0, 4, 0) end
    if type(firetouchinterest) ~= "function" then
        notify("Obby", "Executor has no firetouchinterest; only the teleport was done.", 4)
        return teleportBefore
    end
    firetouchinterest(hrp, State.obbySelected, 0)
    task.wait(0.1)
    firetouchinterest(hrp, State.obbySelected, 1)
    return true
end

TabObby:CreateButton({
    Name = "Teleport + touch selected now",
    Callback = function()
        if not rootPart() then notify("Obby", "No character.", 3); return end
        if not validPart(State.obbySelected) then notify("Obby", "Select a candidate first.", 3); return end
        task.spawn(touchSelected)
    end,
})
TabObby:CreateSlider({
    Name = "Auto win interval",
    Range = { 0.5, 10 },
    Increment = 0.5,
    Suffix = " s",
    CurrentValue = 2,
    Flag = "ObbyInterval",
    Callback = function(v) State.obbyInterval = v end,
})
TabObby:CreateToggle({
    Name = "AUTO WIN OBBY (re-scans, picks the top candidate, teleports + touches)",
    CurrentValue = false,
    Flag = "ObbyAuto",
    Callback = function(v)
        State.obbyAuto = v
        if v then say("Auto win obby enabled") end
    end,
})

local lastAutoScan = 0
task.spawn(function()
    while alive do
        if State.obbyAuto then
            pcall(function()
                if not validPart(State.obbySelected) and os.clock() - lastAutoScan > 8 then
                    lastAutoScan = os.clock()
                    local found = scanObby(true)
                    if found[1] then State.obbySelected = found[1].part end
                end
                if validPart(State.obbySelected) then touchSelected() end
            end)
        end
        task.wait(State.obbyInterval)
    end
end)

-- Instant mode: while AUTO WIN is on, a strongly pad-named touch part that appears is selected and touched at once.
track(workspace.DescendantAdded:Connect(function(d)
    if not State.obbyAuto or not d:IsA("BasePart") then return end
    task.defer(function()
        pcall(function()
            if not d.Parent then return end
            local hasTouch = d:FindFirstChildOfClass("TouchInterest") ~= nil
            local score = Logic.scoreName(d:GetFullName():lower(), d.Name:lower(), hasTouch)
            if score >= 15 then
                State.obbySelected = d
                say("Pad appeared: " .. d:GetFullName())
                touchSelected()
            end
        end)
    end)
end))

-- ---------------------------------------------------------------- Movement (client side)
TabMove:CreateParagraph({
    Title = "Client side",
    Content = "Speed and jump are properties of your own character, which the client owns, so other players see you move "
        .. "fast. The server can still reset them; the hub re-applies them every frame while enabled.",
})

TabMove:CreateSection("Speed")
TabMove:CreateToggle({
    Name = "Custom walk speed",
    CurrentValue = false,
    Flag = "WalkEnabled",
    Callback = function(v) State.walkEnabled = v end,
})
TabMove:CreateSlider({
    Name = "Walk speed",
    Range = { 16, 200 },
    Increment = 2,
    Suffix = "",
    CurrentValue = 32,
    Flag = "WalkSpeed",
    Callback = function(v) State.walkSpeed = v end,
})

TabMove:CreateSection("Jump")
TabMove:CreateToggle({
    Name = "Infinite jump",
    CurrentValue = false,
    Flag = "InfJump",
    Callback = function(v) State.infJump = v end,
})
TabMove:CreateToggle({
    Name = "Custom jump power",
    CurrentValue = false,
    Flag = "JumpEnabled",
    Callback = function(v) State.jumpEnabled = v end,
})
TabMove:CreateSlider({
    Name = "Jump power",
    Range = { 50, 300 },
    Increment = 5,
    Suffix = "",
    CurrentValue = 80,
    Flag = "JumpPower",
    Callback = function(v) State.jumpPower = v end,
})

TabMove:CreateSection("Other")
local origCollide = {}
TabMove:CreateToggle({
    Name = "Noclip",
    CurrentValue = false,
    Flag = "Noclip",
    Callback = function(v)
        State.noclip = v
        if not v then
            for part, was in pairs(origCollide) do
                if part.Parent then pcall(function() part.CanCollide = was end) end
            end
            origCollide = {}
        end
    end,
})
TabMove:CreateToggle({
    Name = "Anti-AFK",
    CurrentValue = true,
    Flag = "AntiAfk",
    Callback = function(v) State.antiAfk = v end,
})
local origLighting
TabMove:CreateToggle({
    Name = "Fullbright",
    CurrentValue = false,
    Flag = "Fullbright",
    Callback = function(v)
        State.fullbright = v
        if v and not origLighting then
            origLighting = { Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime,
                FogEnd = Lighting.FogEnd, GlobalShadows = Lighting.GlobalShadows, Ambient = Lighting.Ambient }
        elseif not v and origLighting then
            pcall(function()
                for k, val in pairs(origLighting) do Lighting[k] = val end
            end)
            origLighting = nil
        end
    end,
})

track(UserInputService.JumpRequest:Connect(function()
    if not State.infJump then return end
    local hum = myHumanoid()
    if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end) end
end))

local VirtualUser = game:GetService("VirtualUser")
track(LocalPlayer.Idled:Connect(function()
    if not State.antiAfk then return end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end))

local lastHum
local function restoreHumanoid(hum)
    if not hum or not hum.Parent then return end
    if State.origWalkSpeed then pcall(function() hum.WalkSpeed = State.origWalkSpeed end) end
    if State.origJumpPower then
        pcall(function()
            hum.JumpPower = State.origJumpPower
            if State.origUseJumpPower ~= nil then hum.UseJumpPower = State.origUseJumpPower end
        end)
    end
end

track(RunService.Heartbeat:Connect(function(dt)
    local hum = myHumanoid()
    if hum ~= lastHum then
        State.origWalkSpeed, State.origJumpPower, State.origUseJumpPower = nil, nil, nil
        lastHum = hum
    end
    if hum then
        if State.walkEnabled then
            if not State.origWalkSpeed then State.origWalkSpeed = hum.WalkSpeed end
            if hum.WalkSpeed ~= State.walkSpeed then hum.WalkSpeed = State.walkSpeed end
        elseif State.origWalkSpeed then
            hum.WalkSpeed = State.origWalkSpeed
            State.origWalkSpeed = nil
        end
        if State.jumpEnabled then
            if not State.origJumpPower then
                State.origJumpPower = hum.JumpPower
                State.origUseJumpPower = hum.UseJumpPower
            end
            if hum.UseJumpPower ~= true then hum.UseJumpPower = true end
            if hum.JumpPower ~= State.jumpPower then hum.JumpPower = State.jumpPower end
        elseif State.origJumpPower then
            hum.JumpPower = State.origJumpPower
            if State.origUseJumpPower ~= nil then hum.UseJumpPower = State.origUseJumpPower end
            State.origJumpPower, State.origUseJumpPower = nil, nil
        end
        if State.sit and not hum.Sit then hum.Sit = true end
    end
    if State.spin then
        local hrp = rootPart()
        if hrp then hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(State.spinSpeed), 0) end
    end
    if State.fullbright then
        Lighting.Brightness = 2
        Lighting.ClockTime = 14
        Lighting.FogEnd = 100000
        Lighting.GlobalShadows = false
        Lighting.Ambient = Color3.fromRGB(178, 178, 178)
    end
end))

track(RunService.Stepped:Connect(function()
    if not State.noclip then return end
    local ch = LocalPlayer.Character
    if not ch then return end
    for _, p in ipairs(ch:GetDescendants()) do
        if p:IsA("BasePart") and p.CanCollide then
            if origCollide[p] == nil then origCollide[p] = true end
            p.CanCollide = false
        end
    end
end))

-- ---------------------------------------------------------------- Troll
TabTroll:CreateParagraph({
    Title = "What other players can actually see",
    Content = "Visible to others: your own character's movement (spin, sit, teleporting next to someone) and preset chat "
        .. "messages, because the server broadcasts those. Sounds are LOCAL ONLY: nothing in the log is a server-side "
        .. "sound remote, so only you hear them.",
})

TabTroll:CreateSection("Sound board (local, only you hear it)")
local builtinNames = {}
for k in pairs(BuiltinSounds) do builtinNames[#builtinNames + 1] = k end
table.sort(builtinNames)
local chosenBuiltin = builtinNames[1]
TabTroll:CreateDropdown({
    Name = "Built-in client sound (unverified ids, may be silent)",
    Options = builtinNames,
    CurrentOption = builtinNames[1],
    MultipleOptions = false,
    Flag = "BuiltinSound",
    Callback = function(opt) chosenBuiltin = firstOf(opt) end,
})
TabTroll:CreateButton({
    Name = "Play built-in sound",
    Callback = function() playLocalSound(BuiltinSounds[chosenBuiltin], State.soundVolume, false) end,
})
TabTroll:CreateInput({
    Name = "Custom SoundId (number or rbxassetid://...)",
    PlaceholderText = "paste an audio asset id",
    RemoveTextAfterFocusLost = false,
    Callback = function(text)
        local t = tostring(text or ""):gsub("%s+", "")
        if tonumber(t) then t = "rbxassetid://" .. t end
        State.soundId = t
    end,
})
TabTroll:CreateSlider({
    Name = "Volume",
    Range = { 0, 10 },
    Increment = 1,
    Suffix = "",
    CurrentValue = 1,
    Flag = "SoundVolume",
    Callback = function(v) State.soundVolume = v end,
})
TabTroll:CreateToggle({
    Name = "Loop custom sound",
    CurrentValue = false,
    Flag = "SoundLoop",
    Callback = function(v) State.soundLoop = v end,
})
TabTroll:CreateButton({
    Name = "Play custom sound",
    Callback = function()
        if State.soundId == "" then notify("Sound", "Enter a SoundId first.", 3); return end
        if State.currentSound then pcall(function() State.currentSound:Destroy() end) end
        State.currentSound = playLocalSound(State.soundId, State.soundVolume, State.soundLoop)
        if not State.currentSound then notify("Sound", "Could not create the sound.", 3) end
    end,
})
TabTroll:CreateButton({
    Name = "Stop custom sound",
    Callback = function()
        if State.currentSound then pcall(function() State.currentSound:Destroy() end); State.currentSound = nil end
    end,
})

TabTroll:CreateSection("Your character (others see this)")
TabTroll:CreateToggle({
    Name = "Spin",
    CurrentValue = false,
    Flag = "Spin",
    Callback = function(v) State.spin = v end,
})
TabTroll:CreateSlider({
    Name = "Spin speed (degrees per frame)",
    Range = { 1, 60 },
    Increment = 1,
    Suffix = "",
    CurrentValue = 20,
    Flag = "SpinSpeed",
    Callback = function(v) State.spinSpeed = v end,
})
TabTroll:CreateToggle({
    Name = "Stay sitting",
    CurrentValue = false,
    Flag = "Sit",
    Callback = function(v)
        State.sit = v
        local hum = myHumanoid()
        if hum and not v then hum.Sit = false end
    end,
})

local tpTarget
local tpDropdown = TabTroll:CreateDropdown({
    Name = "Teleport to player",
    Options = { "-" },
    CurrentOption = "-",
    MultipleOptions = false,
    Flag = "TpTarget",
    Callback = function(opt) tpTarget = firstOf(opt) end,
})
local function refreshTpOptions()
    local opts = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then opts[#opts + 1] = p.Name end
    end
    table.sort(opts)
    if #opts == 0 then opts = { "-" } end
    pcall(function() tpDropdown:Refresh(opts) end)
end
onRowsUpdated[#onRowsUpdated + 1] = refreshTpOptions
TabTroll:CreateButton({
    Name = "Teleport next to selected player",
    Callback = function()
        local hrp = rootPart()
        local target = tpTarget and Players:FindFirstChild(tpTarget)
        local tch = target and target.Character
        local thrp = tch and tch:FindFirstChild("HumanoidRootPart")
        if not hrp or not thrp then notify("Teleport", "Pick a player that has a character.", 3); return end
        hrp.CFrame = thrp.CFrame * CFrame.new(0, 0, 3)
    end,
})

TabTroll:CreateSection("Preset chat (server broadcasts it)")
local placementChoices = { "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th" }
TabTroll:CreateDropdown({
    Name = "Placement to announce",
    Options = placementChoices,
    CurrentOption = "1st",
    MultipleOptions = false,
    Flag = "PlacementPick",
    Callback = function(opt) State.placementPick = firstOf(opt) end,
})
TabTroll:CreateButton({
    Name = "Announce 'I Finished <placement>'",
    Callback = function()
        refreshRemotes()
        if not R.PresetChat then notify("Chat", "Events.PresetChat was not found.", 4); return end
        if os.clock() - State.lastCampaign < State.campaignCooldown then
            notify("Chat", "Cooldown still running.", 2); return
        end
        State.lastCampaign = os.clock()
        R.PresetChat:FireServer("Placement", State.placementPick)
    end,
})
TabTroll:CreateParagraph({
    Title = "Placement note",
    Content = "Only FireServer('Placement', '6th') appears in the log. The other ordinals follow the same pattern but "
        .. "were never observed, and the server may ignore them. Shares the cooldown slider on the Voting tab.",
})
TabTroll:CreateToggle({
    Name = "Repeat the selected 'Vote <character>' announcement (uses the cooldown)",
    CurrentValue = false,
    Flag = "ChatRepeat",
    Callback = function(v) State.chatSpamOn = v end,
})
task.spawn(function()
    while alive do
        if State.chatSpamOn then
            pcall(function()
                refreshRemotes()
                if R.PresetChat and campaignTarget and campaignTarget ~= "-"
                    and os.clock() - State.lastCampaign >= math.max(State.campaignCooldown, 3) then
                    State.lastCampaign = os.clock()
                    R.PresetChat:FireServer("Vote Target", campaignTarget)
                end
            end)
        end
        task.wait(1)
    end
end)

-- ---------------------------------------------------------------- Recorder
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

local function record(remoteName, ...)
    if not State.recording then return end
    local a = { ... }
    if remoteName == "Camera" and a[1] == "Fix" then return end
    if remoteName == "ClientOnlyChange" and a[1] == "DirectionBeam" then return end
    local args = {}
    for i = 1, select("#", ...) do args[i] = ser(a[i]) end
    State.recLines[#State.recLines + 1] = string.format("%s  %s(%s)", os.date("%H:%M:%S"), remoteName, table.concat(args, ", "))
    if #State.recLines > 3000 then table.remove(State.recLines, 1) end
end

local hooked = {}
local function hookRemote(inst)
    if hooked[inst] or not inst:IsA("RemoteEvent") then return end
    hooked[inst] = true
    track(inst.OnClientEvent:Connect(function(...) record(inst.Name, ...) end))
end
local function hookAllRemotes()
    if not Events then Events = ReplicatedStorage:FindFirstChild("Events") end
    if not Events then return end
    for _, c in ipairs(Events:GetChildren()) do hookRemote(c) end
end
hookAllRemotes()

local recPara = TabRec:CreateParagraph({ Title = "Recorder", Content = "Recorded: 0 lines" })
TabRec:CreateParagraph({
    Title = "How to get the real obby remote",
    Content = "Turn the recorder on right before an obby starts, run it, then save the file. Incoming server events "
        .. "are captured here; for what YOUR client sends (a finish call) also run Cobalt/RemoteSpy on Outgoing, "
        .. "and send me both. Then 'auto win' can use the real call instead of a guess.",
})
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
TabRec:CreateButton({ Name = "Clear recording", Callback = function() State.recLines = {} end })
task.spawn(function()
    while alive do
        pcall(function() recPara:Set({ Title = "Recorder", Content = "Recorded: " .. #State.recLines .. " lines" }) end)
        task.wait(1)
    end
end)

-- ---------------------------------------------------------------- Info
TabInfo:CreateParagraph({
    Title = "Built from the log",
    Content = "Vote Spy (every announced vote, console + notification + ping), Voting and auto vote, preset-chat "
        .. "announcements, player list with team statuses, elimination alerts (player list + JuryList), comebacks "
        .. "setting, XP/gem totals.",
})
TabInfo:CreateParagraph({
    Title = "Not possible from this log",
    Content = "Coming back after elimination: the server decides it, the log has no remote that asks for it, and this "
        .. "match's 'Comebacks' setting was Off. Choosing a male or female character after elimination is also not "
        .. "something the log shows. Auto win obby: no obby is in the log, so it is the heuristic described on the "
        .. "Obby tab. Sounds other players can hear: there is no such remote.",
})
TabInfo:CreateParagraph({
    Title = "Left untouched on purpose",
    Content = "ReplicatedStorage['a4b97850-...'] is an obfuscated remote wrapper (Loader/Client module, 'Mode = Fire'). "
        .. "No feature here needs it, so the hub does not touch or connect to it.",
})

-- ---------------------------------------------------------------- Remote binding
local bound = {}
local function bindRemotes()
    refreshRemotes()
    if R.PresetChat and not bound.PresetChat then
        bound.PresetChat = true
        track(R.PresetChat.OnClientEvent:Connect(handlePresetChat))
    end
    if R.GUI and not bound.GUI then
        bound.GUI = true
        track(R.GUI.OnClientEvent:Connect(handleGUI))
    end
    if R.PrivateServer and not bound.PrivateServer then
        bound.PrivateServer = true
        track(R.PrivateServer.OnClientEvent:Connect(handlePrivateServer))
    end
    if R.Notify and not bound.Notify then
        bound.Notify = true
        track(R.Notify.OnClientEvent:Connect(handleNotify))
    end
    if Events and not bound.ChildAdded then
        bound.ChildAdded = true
        track(Events.ChildAdded:Connect(hookRemote))
        hookAllRemotes()
    end
end
bindRemotes()

task.spawn(function()
    while alive do
        pcall(bindRemotes)
        task.wait(3)
    end
end)

track(Players.PlayerAdded:Connect(refreshTpOptions))
track(Players.PlayerRemoving:Connect(function() task.defer(refreshTpOptions) end))
refreshTpOptions()

local function unload()
    alive = false
    State.autoVote, State.obbyAuto, State.recording = false, false, false
    State.spin, State.sit, State.noclip, State.chatSpamOn = false, false, false, false
    State.walkEnabled, State.jumpEnabled, State.infJump = false, false, false
    pcall(function() restoreHumanoid(myHumanoid()) end)
    if State.fullbright and origLighting then
        pcall(function() for k, val in pairs(origLighting) do Lighting[k] = val end end)
    end
    State.fullbright = false
    for part, was in pairs(origCollide) do
        if part.Parent then pcall(function() part.CanCollide = was end) end
    end
    origCollide = {}
    if State.currentSound then pcall(function() State.currentSound:Destroy() end) end
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    connections = {}
    pcall(function() Rayfield:Destroy() end)
end
TabInfo:CreateButton({ Name = "Unload hub", Callback = unload })
if getgenv then getgenv().YunoDramaHubUnload = unload end

task.spawn(pollPlayerList)
