-- Yuno Library, single file for executors
local Yuno = (function()
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")

local Yuno = {}

Yuno.Themes = {
	Sakura   = {Bg="1d1420", Panel="2b1e30", Item="3a2941", Accent="ff7eb6", Accent2="b388ff", Text="fff3f9", Sub="bda6bd"},
	Midnight = {Bg="0f1222", Panel="171c33", Item="222949", Accent="6c8cff", Accent2="4be1ec", Text="eef1ff", Sub="949cc4"},
	Emerald  = {Bg="0d1b17", Panel="132822", Item="1c382f", Accent="35e0a1", Accent2="c6f36b", Text="ecfff7", Sub="8fbcab"},
	Sunset   = {Bg="1f1216", Panel="2f1b20", Item="41252b", Accent="ff8a4c", Accent2="ff4f7b", Text="fff4ee", Sub="c7a29a"},
	Ocean    = {Bg="081a26", Panel="0e2638", Item="16364d", Accent="29b6f6", Accent2="7c4dff", Text="eaf8ff", Sub="8db0c6"},
	Snow     = {Bg="eef0f8", Panel="ffffff", Item="e2e5f2", Accent="6a5cff", Accent2="ff6fae", Text="1c1d2b", Sub="6b6e85"},
	Rose = {Bg="1f0f14", Panel="301820", Item="43222e", Accent="ff5c8a", Accent2="ffb3c7", Text="fff0f4", Sub="c99aa8"},
	Lavender = {Bg="17132a", Panel="231d3f", Item="312956", Accent="a78bfa", Accent2="f0abfc", Text="f5f2ff", Sub="aba3cc"},
	Mint = {Bg="0c1c1a", Panel="122b28", Item="1a3d38", Accent="5eead4", Accent2="a7f3d0", Text="effffc", Sub="8cbab2"},
	Crimson = {Bg="170a0c", Panel="261014", Item="38181e", Accent="ef233c", Accent2="ff8fa3", Text="fff1f2", Sub="bf9095"},
	Gold = {Bg="17130a", Panel="251f10", Item="352d17", Accent="f5c451", Accent2="ffe8a3", Text="fffaea", Sub="bcae85"},
	Cyber = {Bg="0a0a14", Panel="121226", Item="1b1b38", Accent="00f5d4", Accent2="f15bb5", Text="f0ffff", Sub="8a8fb5"},
	Grape = {Bg="160c22", Panel="231336", Item="331c4d", Accent="c04cfd", Accent2="7b2ff7", Text="f8efff", Sub="ac93c4"},
	Forest = {Bg="0f170e", Panel="182416", Item="223420", Accent="7bc96f", Accent2="d4e157", Text="f2fbef", Sub="97b091"},
	Coffee = {Bg="1a120d", Panel="291d15", Item="3a2a1f", Accent="d4a373", Accent2="faedcd", Text="fdf6ee", Sub="b59f8c"},
	Ice = {Bg="0b1620", Panel="122331", Item="1b3346", Accent="90e0ef", Accent2="caf0f8", Text="f4fdff", Sub="94b4c4"},
	Lava = {Bg="180c08", Panel="28130c", Item="3b1d12", Accent="ff5400", Accent2="ffbd00", Text="fff3eb", Sub="c39c89"},
	Peach = {Bg="24150f", Panel="35211a", Item="482e25", Accent="ffab91", Accent2="ffd6a5", Text="fff5ef", Sub="c8a99c"},
	Aurora = {Bg="0a1420", Panel="111f30", Item="192d44", Accent="52ffb8", Accent2="b27cff", Text="effff9", Sub="91a8bd"},
	Neon = {Bg="08080c", Panel="101018", Item="1a1a26", Accent="39ff14", Accent2="00e5ff", Text="f4fff2", Sub="8c93a0"},
	Bubblegum = {Bg="201229", Panel="301c3d", Item="432853", Accent="ff70d9", Accent2="70d6ff", Text="fff0fc", Sub="c3a2c9"},
	Slate = {Bg="121418", Panel="1c1f26", Item="282c36", Accent="94a3b8", Accent2="cbd5e1", Text="f8fafc", Sub="8b94a5"},
	Mono = {Bg="0d0d0d", Panel="171717", Item="242424", Accent="f5f5f5", Accent2="a3a3a3", Text="fafafa", Sub="8a8a8a"},
	Cherry = {Bg="200b12", Panel="33111d", Item="47192a", Accent="ff2e63", Accent2="ff9a8b", Text="fff0f3", Sub="cc94a1"},
	Sapphire = {Bg="090f24", Panel="101a3a", Item="182650", Accent="3b82f6", Accent2="38bdf8", Text="eff5ff", Sub="8fa0c8"},
	Matcha = {Bg="151a10", Panel="212918", Item="2f3a22", Accent="a3c46c", Accent2="e9edc9", Text="f9fcf0", Sub="a8b193"},
	AppleLight = {Bg="f2f2f7", Panel="ffffff", Item="e5e5ea", Accent="007aff", Accent2="5856d6", Text="1c1c1e", Sub="6c6c70"},
	AppleDark = {Bg="000000", Panel="1c1c1e", Item="2c2c2e", Accent="0a84ff", Accent2="5e5ce6", Text="ffffff", Sub="98989d"},
	Cotton = {Bg="fff1f7", Panel="ffffff", Item="ffe0ee", Accent="ff4d94", Accent2="8b7bff", Text="3a2233", Sub="8a6b7e"},
	Cream = {Bg="faf3e6", Panel="fffaf0", Item="f0e4cc", Accent="c97b3d", Accent2="7a9e7e", Text="33281c", Sub="7d6e5a"},
}

function Yuno:GetThemes()
	local list = {}
	for name in pairs(Yuno.Themes) do table.insert(list, name) end
	table.sort(list)
	return list
end

-- Swap any of these for your own "rbxassetid://..." audio
Yuno.Sounds = {
	Click  = "rbxasset://sounds/clickfast.wav",
	Toggle = "rbxasset://sounds/switch.wav",
	Tab    = "rbxasset://sounds/clickfast.wav",
	Notify = "rbxasset://sounds/electronicpingshort.wav",
}

local FONT = "rbxasset://fonts/families/Montserrat.json"

local function hex(h) return Color3.fromHex(h) end

local function new(class, props, children)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do o[k] = v end
	for _, c in ipairs(children or {}) do c.Parent = o end
	return o
end

local function corner(r) return new("UICorner", {CornerRadius = UDim.new(0, r or 8)}) end

local function tween(o, t, props, style)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function isPress(i)
	return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end

function Yuno:CreateWindow(cfg)
	cfg = cfg or {}
	local Window = {Flags = {}}
	local themeName = Yuno.Themes[cfg.Theme] and cfg.Theme or "Sakura"
	local theme = Yuno.Themes[themeName]
	local binds, refreshers, conns = {}, {}, {}
	local volume = cfg.Volume or 0.5

	local function connect(signal, fn)
		local c = signal:Connect(fn)
		table.insert(conns, c)
		return c
	end

	local function paint(obj, prop, key)
		table.insert(binds, {obj, prop, key})
		obj[prop] = hex(theme[key])
		return obj
	end

	local function sound(name)
		if volume <= 0 then return end
		local s = new("Sound", {SoundId = Yuno.Sounds[name], Volume = volume, Parent = SoundService})
		s:Play()
		s.Ended:Connect(function() s:Destroy() end)
		task.delay(3, function() s:Destroy() end)
	end

	local function text(parent, str, size, key, weight, props)
		local l = new("TextLabel", {
			BackgroundTransparency = 1, Text = str, TextSize = size,
			FontFace = Font.new(FONT, weight or Enum.FontWeight.Medium),
			TextXAlignment = Enum.TextXAlignment.Left, Parent = parent,
		})
		for k, v in pairs(props or {}) do l[k] = v end
		return paint(l, "TextColor3", key or "Text")
	end

	local gui = new("ScreenGui", {
		Name = "YunoLibrary", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = (gethui and gethui()) or Players.LocalPlayer:WaitForChild("PlayerGui"),
	})

	local size = cfg.Size or UDim2.fromOffset(580, 390)
	local main = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = size, ClipsDescendants = true, BackgroundTransparency = 0.14, Parent = gui,
	}, {corner(14)})
	paint(main, "BackgroundColor3", "Bg")

	local blur = new("BlurEffect", {Size = 0, Parent = game:GetService("Lighting")})
	tween(blur, 0.5, {Size = cfg.Blur or 14})

	-- Glass sheen: a soft light that sweeps across the window
	local sheen = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = main}, {corner(14)})
	local sheenGrad = new("UIGradient", {
		Rotation = 25, Offset = Vector2.new(-1, 0), Parent = sheen,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.91), NumberSequenceKeypoint.new(1, 1),
		}),
	})
	TweenService:Create(sheenGrad, TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 2), {Offset = Vector2.new(1, 0)}):Play()

	local scale = new("UIScale", {Scale = 0.7, Parent = main})
	local cam = workspace.CurrentCamera
	local fit = math.min(1, cam.ViewportSize.X / (size.X.Offset + 20), cam.ViewportSize.Y / (size.Y.Offset + 20))
	tween(scale, 0.5, {Scale = fit}, Enum.EasingStyle.Back)

	local stroke = new("UIStroke", {Thickness = 1.5, Color = Color3.new(1, 1, 1), Parent = main})
	local strokeGrad = new("UIGradient", {Parent = stroke})

	-- Background: your image, plus floating glow orbs
	if cfg.Background then
		new("ImageLabel", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = cfg.Background,
			ImageTransparency = cfg.BackgroundTransparency or 0.7, ScaleType = Enum.ScaleType.Crop, Parent = main,
		}, {corner(14)})
	end
	local orbs = {}
	for i = 1, 6 do
		local d = 60 + i * 22
		local orb = new("Frame", {
			Size = UDim2.fromOffset(d, d), Position = UDim2.fromScale(math.random(), math.random()),
			AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 0.91, Parent = main,
		}, {corner(999)})
		paint(orb, "BackgroundColor3", i % 2 == 0 and "Accent" or "Accent2")
		orbs[i] = orb
	end
	task.spawn(function()
		while gui.Parent do
			for _, orb in ipairs(orbs) do
				tween(orb, 4, {Position = UDim2.fromScale(math.random(), math.random())}, Enum.EasingStyle.Sine)
			end
			task.wait(4)
		end
	end)

	local function refreshGradient()
		strokeGrad.Color = ColorSequence.new(hex(theme.Accent), hex(theme.Accent2))
	end
	refreshGradient()
	connect(game:GetService("RunService").RenderStepped, function(dt)
		strokeGrad.Rotation = (strokeGrad.Rotation + dt * 60) % 360
	end)

	local top = new("Frame", {Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, Parent = main})
	text(top, cfg.Title or "Yuno Library", 18, "Text", Enum.FontWeight.Bold,
		{Position = UDim2.fromOffset(84, 6), Size = UDim2.new(1, -290, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd})
	text(top, cfg.Subtitle or "made with yuno", 11, "Sub", nil,
		{Position = UDim2.fromOffset(84, 26), Size = UDim2.new(1, -290, 0, 14), TextTruncate = Enum.TextTruncate.AtEnd})

	local function light(color, x)
		local btn = new("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = hex(color),
			Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(x, 16), Parent = top,
		}, {corner(999)})
		connect(btn.MouseEnter, function() tween(btn, 0.2, {Size = UDim2.fromOffset(17, 17)}) end)
		connect(btn.MouseLeave, function() tween(btn, 0.2, {Size = UDim2.fromOffset(14, 14)}) end)
		return btn
	end

	-- Draggable open button for mobile and minimize
	local opener = new("TextButton", {
		Text = "Y", TextSize = 22, Font = Enum.Font.GothamBlack, Visible = false, AutoButtonColor = false,
		Size = UDim2.fromOffset(46, 46), Position = UDim2.new(0, 16, 0.5, -23), Parent = gui,
	}, {corner(999)})
	paint(opener, "BackgroundColor3", "Accent")
	paint(opener, "TextColor3", "Bg")

	local open = true
	local function setOpen(state)
		open = state
		sound("Toggle")
		tween(blur, 0.3, {Size = state and (cfg.Blur or 14) or 0})
		if state then
			main.Visible, opener.Visible = true, false
			tween(scale, 0.35, {Scale = fit}, Enum.EasingStyle.Back)
		else
			tween(scale, 0.2, {Scale = 0}).Completed:Connect(function()
				if not open then main.Visible, opener.Visible = false, true end
			end)
		end
	end
	connect(light("ff5f57", 14).Activated, function()
		Window:Dialog({Title = "Close window?", Text = "The interface will be removed.", Confirm = function() Window:Destroy() end})
	end)
	connect(light("febc2e", 36).Activated, function() setOpen(false) end)
	local maximized = false
	connect(light("28c840", 58).Activated, function()
		maximized = not maximized
		sound("Click")
		tween(main, 0.4, {Size = maximized and UDim2.fromOffset(size.X.Offset + 140, size.Y.Offset + 90) or size})
	end)
	connect(opener.Activated, function() setOpen(true) end)
	connect(UIS.InputBegan, function(i, gp)
		if not gp and i.KeyCode == (cfg.ToggleKey or Enum.KeyCode.RightShift) then setOpen(not open) end
	end)

	-- Shared drag helper (mouse and touch)
	local function drag(handle, onMove, onStart)
		local active
		connect(handle.InputBegan, function(i)
			if isPress(i) then
				active = i
				if onStart then onStart(i) end
				onMove(i)
			end
		end)
		connect(UIS.InputChanged, function(i)
			if active and (i.UserInputType == Enum.UserInputType.MouseMovement or i == active) then onMove(i) end
		end)
		connect(UIS.InputEnded, function(i)
			if active and isPress(i) then active = nil end
		end)
	end

	local start, origin
	drag(top, function(i)
		local d = i.Position - start
		main.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
	end, function(i) start, origin = i.Position, main.Position end)

	local search = new("TextBox", {
		Text = "", PlaceholderText = "Search this tab", TextSize = 12, FontFace = Font.new(FONT), ClearTextOnFocus = false,
		Position = UDim2.new(1, -182, 0, 9), Size = UDim2.fromOffset(170, 28), BackgroundTransparency = 0.3, Parent = main,
	}, {corner(999)})
	paint(search, "BackgroundColor3", "Item")
	paint(search, "TextColor3", "Text")

	local side = new("ScrollingFrame", {
		Position = UDim2.fromOffset(10, 52), Size = UDim2.new(0, 136, 1, -112), BackgroundTransparency = 0.25,
		ScrollBarThickness = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = main,
	}, {
		corner(10),
		new("UIListLayout", {Padding = UDim.new(0, 5), HorizontalAlignment = Enum.HorizontalAlignment.Center}),
		new("UIPadding", {PaddingTop = UDim.new(0, 6)}),
	})
	paint(side, "BackgroundColor3", "Panel")

	local me = Players.LocalPlayer
	local profile = paint(new("Frame", {Position = UDim2.new(0, 10, 1, -54), Size = UDim2.fromOffset(136, 44), BackgroundTransparency = 0.25, Parent = main}, {corner(12)}), "BackgroundColor3", "Panel")
	local avatar = new("ImageLabel", {Position = UDim2.fromOffset(7, 7), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 0.8, Parent = profile}, {corner(999)})
	task.spawn(function()
		local ok, img = pcall(function() return Players:GetUserThumbnailAsync(me.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100) end)
		if ok and avatar.Parent then avatar.Image = img end
	end)
	text(profile, me.DisplayName, 12, "Text", Enum.FontWeight.Bold, {Position = UDim2.fromOffset(43, 7), Size = UDim2.new(1, -47, 0, 15), TextTruncate = Enum.TextTruncate.AtEnd})
	text(profile, "@" .. me.Name, 10, "Sub", nil, {Position = UDim2.fromOffset(43, 23), Size = UDim2.new(1, -47, 0, 13), TextTruncate = Enum.TextTruncate.AtEnd})

	local grip = new("TextButton", {Text = "\u{25E2}", TextSize = 14, BackgroundTransparency = 1, ZIndex = 5, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(22, 22), Parent = main})
	paint(grip, "TextColor3", "Sub")
	local grabAt, grabSize
	drag(grip, function(i)
		local d = (i.Position - grabAt) / math.max(scale.Scale, 0.01)
		main.Size = UDim2.fromOffset(math.clamp(grabSize.X.Offset + d.X * 2, 460, 900), math.clamp(grabSize.Y.Offset + d.Y * 2, 300, 620))
	end, function(i) grabAt, grabSize = i.Position, main.Size end)

	local pages = new("Frame", {
		Position = UDim2.fromOffset(154, 52), Size = UDim2.new(1, -164, 1, -62),
		BackgroundTransparency = 1, ClipsDescendants = true, Parent = main,
	})

	local toasts = new("Frame", {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -14),
		Size = UDim2.fromOffset(260, 400), BackgroundTransparency = 1, Parent = gui,
	}, {new("UIListLayout", {Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Bottom})})

	function Window:Notify(o)
		sound("Notify")
		local holder = new("Frame", {Size = UDim2.new(1, 0, 0, 62), BackgroundTransparency = 1, Parent = toasts})
		local card = new("Frame", {Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(1.2, 0), Parent = holder}, {corner(10)})
		card.BackgroundColor3 = hex(theme.Panel)
		local function line(str, y, size_, color)
			new("TextLabel", {
				Text = str, TextSize = size_, FontFace = Font.new(FONT), TextColor3 = hex(color),
				BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
				Position = UDim2.fromOffset(14, y), Size = UDim2.new(1, -24, 0, 22), Parent = card,
			})
		end
		line(o.Title or "Yuno", 8, 14, theme.Accent)
		line(o.Text or "", 30, 12, theme.Text)
		tween(card, 0.45, {Position = UDim2.new()}, Enum.EasingStyle.Back)
		task.delay(o.Duration or 3, function()
			tween(card, 0.3, {Position = UDim2.fromScale(1.2, 0)})
			task.wait(0.3)
			holder:Destroy()
		end)
	end

	function Window:Dialog(o)
		sound("Notify")
		local shade = new("TextButton", {Text = "", AutoButtonColor = false, ZIndex = 20, Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Parent = main})
		tween(shade, 0.25, {BackgroundTransparency = 0.4})
		local box = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(280, 130), BackgroundColor3 = hex(theme.Panel), Parent = shade}, {corner(16)})
		local pop = new("UIScale", {Scale = 0.6, Parent = box})
		tween(pop, 0.35, {Scale = 1}, Enum.EasingStyle.Back)
		text(box, o.Title or "Confirm", 15, "Text", Enum.FontWeight.Bold, {Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -32, 0, 20)})
		text(box, o.Text or "", 12, "Sub", nil, {Position = UDim2.fromOffset(16, 36), Size = UDim2.new(1, -32, 0, 36), TextWrapped = true})
		local function choice(str, x, key, fn)
			local btn = new("TextButton", {Text = str, TextSize = 13, FontFace = Font.new(FONT, Enum.FontWeight.SemiBold),
				Position = UDim2.new(x, x == 0 and 14 or 4, 1, -44), Size = UDim2.new(0.5, -18, 0, 30),
				BackgroundColor3 = hex(theme[key]), TextColor3 = hex(theme.Text), Parent = box}, {corner(9)})
			connect(btn.Activated, function()
				sound("Click")
				shade:Destroy()
				if fn then task.spawn(fn) end
			end)
		end
		choice("Cancel", 0, "Item", o.Cancel)
		choice("Confirm", 0.5, "Accent", o.Confirm)
	end

	local setters = {}
	function Window:ExportConfig()
		return game:GetService("HttpService"):JSONEncode(Window.Flags)
	end
	function Window:ImportConfig(json)
		local ok, data = pcall(function() return game:GetService("HttpService"):JSONDecode(json) end)
		if not ok or type(data) ~= "table" then return false end
		for flag, value in pairs(data) do
			if setters[flag] then setters[flag](value) end
		end
		return true
	end

	local function path(name) return "YunoConfig_" .. tostring(name):gsub("[^%w_%-]", "") .. ".json" end
	function Window:SaveFile(name)
		if not writefile then return false end
		return (pcall(writefile, path(name), Window:ExportConfig()))
	end
	function Window:LoadFile(name)
		if not (readfile and isfile) then return false end
		local ok, data = pcall(function() return isfile(path(name)) and readfile(path(name)) end)
		if not ok or not data then return false end
		return Window:ImportConfig(data)
	end

	function Window:Watermark(title)
		local mark = new("TextLabel", {TextSize = 12, FontFace = Font.new(FONT, Enum.FontWeight.SemiBold), AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 8), Size = UDim2.fromOffset(190, 26), BackgroundTransparency = 0.15, Parent = gui}, {corner(999)})
		paint(mark, "BackgroundColor3", "Panel")
		paint(mark, "TextColor3", "Accent")
		local frames, elapsed = 0, 0
		connect(game:GetService("RunService").RenderStepped, function(dt)
			frames, elapsed = frames + 1, elapsed + dt
			if elapsed >= 0.5 then
				mark.Text = string.format("%s  |  %d FPS", title or "Yuno", math.floor(frames / elapsed + 0.5))
				frames, elapsed = 0, 0
			end
		end)
	end

	local function cover(z)
		local c = new("TextButton", {Text = "", AutoButtonColor = false, ZIndex = z, Size = UDim2.fromScale(1, 1), Parent = main}, {corner(14)})
		c.BackgroundColor3 = hex(theme.Bg)
		return c
	end

	if cfg.Key then
		local gate = cover(30)
		text(gate, "Enter key", 20, "Text", Enum.FontWeight.Bold, {Position = UDim2.new(0, 0, 0.25, 0), Size = UDim2.new(1, 0, 0, 28), TextXAlignment = Enum.TextXAlignment.Center})
		local box = new("TextBox", {Text = "", PlaceholderText = "key", TextSize = 14, FontFace = Font.new(FONT), ClearTextOnFocus = false,
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(240, 36), Parent = gate}, {corner(10)})
		box.BackgroundColor3, box.TextColor3 = hex(theme.Item), hex(theme.Text)
		local unlock = new("TextButton", {Text = "Unlock", TextSize = 14, FontFace = Font.new(FONT, Enum.FontWeight.Bold),
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromOffset(240, 34), Parent = gate}, {corner(10)})
		unlock.BackgroundColor3, unlock.TextColor3 = hex(theme.Accent), hex(theme.Bg)
		connect(unlock.Activated, function()
			if box.Text == cfg.Key then
				sound("Notify")
				gate:Destroy()
			else
				sound("Toggle")
				box.Text, box.PlaceholderText = "", "wrong key, try again"
			end
		end)
	end

	if cfg.Intro ~= false then
		local splash = cover(40)
		text(splash, cfg.Title or "Yuno", 26, "Accent", Enum.FontWeight.Heavy, {Position = UDim2.new(0, 0, 0.36, 0), Size = UDim2.new(1, 0, 0, 34), TextXAlignment = Enum.TextXAlignment.Center})
		local bar = new("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromOffset(200, 6), Parent = splash}, {corner(999)})
		bar.BackgroundColor3 = hex(theme.Item)
		local fill = new("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = hex(theme.Accent), Parent = bar}, {corner(999)})
		tween(fill, 1.4, {Size = UDim2.fromScale(1, 1)}, Enum.EasingStyle.Sine)
		task.delay(1.5, function()
			if splash.Parent then splash:Destroy() sound("Notify") end
		end)
	end

	function Window:SetTheme(name)
		if not Yuno.Themes[name] then return end
		themeName, theme = name, Yuno.Themes[name]
		for _, b in ipairs(binds) do
			if b[1].Parent then tween(b[1], 0.3, {[b[2]] = hex(theme[b[3]])}) end
		end
		refreshGradient()
		for _, fn in ipairs(refreshers) do fn() end
	end

	function Window:SetVolume(v) volume = math.clamp(v, 0, 1) end

	function Window:Destroy()
		for _, c in ipairs(conns) do c:Disconnect() end
		blur:Destroy()
		gui:Destroy()
	end

	local current

	local function filter()
		if not current then return end
		local q = search.Text:lower()
		for _, child in ipairs(current.page:GetChildren()) do
			if child:IsA("GuiObject") then
				local key = child:GetAttribute("Search")
				child.Visible = q == "" or (key ~= nil and key:find(q, 1, true) ~= nil)
			end
		end
	end
	connect(search:GetPropertyChangedSignal("Text"), filter)

	function Window:CreateTab(name, icon)
		local Tab = {}
		if icon then name = icon .. "  " .. name end
		local page = new("ScrollingFrame", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
			ScrollBarThickness = 3, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = pages,
		}, {
			new("UIListLayout", {Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder}),
			new("UIPadding", {PaddingRight = UDim.new(0, 8), PaddingLeft = UDim.new(0, 2), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2)}),
		})
		local btn = new("TextButton", {
			Text = name, TextSize = 13, FontFace = Font.new(FONT, Enum.FontWeight.SemiBold),
			Size = UDim2.new(1, -12, 0, 32), BackgroundTransparency = 1, AutoButtonColor = false, Parent = side,
		}, {corner(8)})

		local tab = {page = page, btn = btn}
		local function style()
			local on = current == tab
			tween(btn, 0.25, {
				BackgroundTransparency = on and 0 or 1,
				BackgroundColor3 = hex(theme.Accent),
				TextColor3 = hex(on and theme.Bg or theme.Sub),
			})
		end
		table.insert(refreshers, style)
		local function select()
			if current == tab then return end
			local old = current
			current = tab
			if old then old.page.Visible = false old.style() end
			page.Visible = true
			page.Position = UDim2.fromOffset(0, 30)
			tween(page, 0.35, {Position = UDim2.new()})
			style()
			search.Text = ""
			filter()
		end
		tab.style = style
		connect(btn.Activated, function() sound("Tab") select() end)
		connect(btn.MouseEnter, function()
			if current ~= tab then tween(btn, 0.2, {BackgroundTransparency = 0.75, BackgroundColor3 = hex(theme.Accent)}) end
		end)
		connect(btn.MouseLeave, function() if current ~= tab then style() end end)
		if not current then select() else style() end

		local function card(height)
			local edge = new("UIStroke", {Color = Color3.new(1, 1, 1), Transparency = 0.86})
			local f = new("Frame", {Size = UDim2.new(1, 0, 0, height), BackgroundTransparency = 0.3, Parent = page}, {corner(12), edge})
			connect(f.MouseEnter, function() tween(edge, 0.2, {Transparency = 0.45}) tween(f, 0.2, {BackgroundTransparency = 0.12}) end)
			connect(f.MouseLeave, function() tween(edge, 0.3, {Transparency = 0.86}) tween(f, 0.3, {BackgroundTransparency = 0.3}) end)
			return paint(f, "BackgroundColor3", "Item")
		end
		local function label(f, str, w)
			f:SetAttribute("Search", str:lower())
			return text(f, str, 13, "Text", nil, {Position = UDim2.fromOffset(12, 0), Size = UDim2.new(w or 0.6, -12, 0, 38)})
		end
		local function hit(f)
			return new("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), Parent = f})
		end
		local function fire(o, value)
			if o.Flag then Window.Flags[o.Flag] = value end
			if o.Callback then task.spawn(o.Callback, value) end
		end

		function Tab:Section(str)
			text(page, str, 14, "Accent", Enum.FontWeight.Bold, {Size = UDim2.new(1, 0, 0, 24)})
		end

		function Tab:Paragraph(title, body)
			local f = card(0)
			f.AutomaticSize = Enum.AutomaticSize.Y
			new("UIListLayout", {Parent = f, Padding = UDim.new(0, 4)})
			new("UIPadding", {Parent = f, PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 9), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)})
			text(f, title, 13, "Text", Enum.FontWeight.Bold, {Size = UDim2.new(1, 0, 0, 16)})
			text(f, body, 12, "Sub", nil, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true})
		end

		function Tab:Button(o)
			local f = card(38)
			label(f, o.Name, 1)
			f.ClipsDescendants = true
			local area = hit(f)
			connect(area.InputBegan, function(i)
				if not isPress(i) then return end
				local k = math.max(scale.Scale, 0.01)
				local dot = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.7,
					Position = UDim2.fromOffset((i.Position.X - f.AbsolutePosition.X) / k, (i.Position.Y - f.AbsolutePosition.Y) / k), Parent = f}, {corner(999)})
				tween(dot, 0.6, {Size = UDim2.fromOffset(500, 500), BackgroundTransparency = 1})
				task.delay(0.6, function() dot:Destroy() end)
			end)
			connect(area.Activated, function()
				sound("Click")
				f.BackgroundColor3 = hex(theme.Accent)
				tween(f, 0.4, {BackgroundColor3 = hex(theme.Item)})
				if o.Callback then task.spawn(o.Callback) end
			end)
		end

		function Tab:Toggle(o)
			local f = card(38)
			label(f, o.Name, 0.8)
			local track = new("Frame", {Size = UDim2.fromOffset(40, 20), Position = UDim2.new(1, -52, 0, 9), Parent = f}, {corner(999)})
			local knob = new("Frame", {Size = UDim2.fromOffset(16, 16), BackgroundColor3 = Color3.new(1, 1, 1), Parent = track}, {corner(999)})
			local api = {Value = o.Default == true}
			local function draw()
				tween(track, 0.25, {BackgroundColor3 = hex(api.Value and theme.Accent or theme.Sub)})
				tween(knob, 0.3, {Position = UDim2.fromOffset(api.Value and 22 or 2, 2)}, Enum.EasingStyle.Back)
			end
			table.insert(refreshers, draw)
			function api:Set(v) api.Value = v == true draw() fire(o, api.Value) end
			connect(hit(f).Activated, function() sound("Toggle") api:Set(not api.Value) end)
			api:Set(api.Value)
			if o.Flag then setters[o.Flag] = function(v) api:Set(v) end end
			return api
		end

		function Tab:Slider(o)
			local f = card(52)
			label(f, o.Name, 0.7).Size = UDim2.new(0.7, -12, 0, 30)
			local num = text(f, "", 12, "Sub", nil, {Position = UDim2.new(1, -72, 0, 0), Size = UDim2.fromOffset(60, 30), TextXAlignment = Enum.TextXAlignment.Right})
			local bar = new("TextButton", {Text = "", AutoButtonColor = false, Position = UDim2.new(0, 12, 0, 34), Size = UDim2.new(1, -24, 0, 8), Parent = f}, {corner(999)})
			paint(bar, "BackgroundColor3", "Panel")
			local fill = paint(new("Frame", {Parent = bar}, {corner(999)}), "BackgroundColor3", "Accent")
			local min, max, step = o.Min or 0, o.Max or 100, o.Step or 1
			local api = {}
			function api:Set(v)
				v = math.clamp(math.floor((v - min) / step + 0.5) * step + min, min, max)
				if v == api.Value then return end
				api.Value = v
				num.Text = tostring(math.floor(v * 1000 + 0.5) / 1000)
				tween(fill, 0.12, {Size = UDim2.fromScale((v - min) / (max - min), 1)})
				fire(o, v)
			end
			drag(bar, function(i)
				api:Set(min + (max - min) * math.clamp((i.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1))
			end, function() sound("Click") end)
			api:Set(o.Default or min)
			if o.Flag then setters[o.Flag] = function(x) api:Set(x) end end
			return api
		end

		function Tab:Textbox(o)
			local f = card(38)
			label(f, o.Name, 0.5)
			local box = new("TextBox", {
				Text = o.Default or "", PlaceholderText = o.Placeholder or "type here", TextSize = 12,
				FontFace = Font.new(FONT), ClearTextOnFocus = false, ClipsDescendants = true,
				Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.new(0.5, -10, 0, 26), Parent = f,
			}, {corner(7)})
			paint(box, "BackgroundColor3", "Panel")
			paint(box, "TextColor3", "Text")
			connect(box.FocusLost, function() sound("Click") fire(o, box.Text) end)
		end

		function Tab:Keybind(o)
			local f = card(38)
			label(f, o.Name, 0.6)
			local key, waiting = o.Default or Enum.KeyCode.F, false
			local shown = text(f, key.Name, 12, "Accent", Enum.FontWeight.Bold, {Position = UDim2.new(1, -112, 0, 0), Size = UDim2.fromOffset(100, 38), TextXAlignment = Enum.TextXAlignment.Right})
			connect(hit(f).Activated, function() sound("Click") waiting = true shown.Text = "press a key" end)
			connect(UIS.InputBegan, function(i, gp)
				if waiting and i.UserInputType == Enum.UserInputType.Keyboard then
					key, waiting, shown.Text = i.KeyCode, false, i.KeyCode.Name
				elseif not gp and i.KeyCode == key then
					fire(o, key)
				end
			end)
		end

		function Tab:Dropdown(o)
			local f = card(38)
			f.ClipsDescendants = true
			label(f, o.Name, 0.5)
			local shown = text(f, "", 12, "Accent", Enum.FontWeight.SemiBold, {Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(0.5, -12, 0, 38), TextXAlignment = Enum.TextXAlignment.Right})
			local list = new("Frame", {Position = UDim2.fromOffset(8, 40), Size = UDim2.new(1, -16, 0, 0), BackgroundTransparency = 1, Parent = f}, {new("UIListLayout", {Padding = UDim.new(0, 4)})})
			local opened, api = false, {}
			local function setList(state)
				opened = state
				tween(f, 0.3, {Size = UDim2.new(1, 0, 0, state and 44 + #o.Options * 32 or 38)})
			end
			function api:Set(v) api.Value = v shown.Text = tostring(v) fire(o, v) end
			connect(hit(f).Activated, function() sound("Click") setList(not opened) end)
			for _, opt in ipairs(o.Options) do
				local b = new("TextButton", {Text = tostring(opt), TextSize = 12, FontFace = Font.new(FONT), Size = UDim2.new(1, 0, 0, 28), Parent = list}, {corner(6)})
				paint(b, "BackgroundColor3", "Panel")
				paint(b, "TextColor3", "Text")
				connect(b.Activated, function() sound("Click") api:Set(opt) setList(false) end)
			end
			api:Set(o.Default or o.Options[1])
			if o.Flag then setters[o.Flag] = function(x) api:Set(x) end end
			return api
		end

		function Tab:ColorPicker(o)
			local f = card(100)
			label(f, o.Name, 0.7)
			local preview = new("Frame", {Size = UDim2.fromOffset(40, 20), Position = UDim2.new(1, -52, 0, 9), Parent = f}, {corner(6)})
			local h, s, v = (o.Default or Color3.fromRGB(255, 126, 182)):ToHSV()
			local hsv = {h, s, v}
			local function update()
				local c = Color3.fromHSV(hsv[1], hsv[2], hsv[3])
				preview.BackgroundColor3 = c
				fire(o, c)
			end
			local hues = {}
			for i = 0, 6 do table.insert(hues, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1))) end
			local ramps = {
				ColorSequence.new(hues),
				ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHSV(h, 1, 1)),
				ColorSequence.new(Color3.new(0, 0, 0), Color3.new(1, 1, 1)),
			}
			for n = 1, 3 do
				local bar = new("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromOffset(12, 20 + n * 20), Size = UDim2.new(1, -24, 0, 10), Parent = f}, {corner(999)})
				local grad = new("UIGradient", {Color = ramps[n], Parent = bar})
				if n == 2 then ramps.sat = grad end
				local dot = new("Frame", {Size = UDim2.fromOffset(6, 16), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(hsv[n], 0.5), BackgroundColor3 = Color3.new(1, 1, 1), Parent = bar}, {corner(3), new("UIStroke", {Thickness = 1})})
				drag(bar, function(i)
					hsv[n] = math.clamp((i.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
					dot.Position = UDim2.fromScale(hsv[n], 0.5)
					if n == 1 then ramps.sat.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHSV(hsv[1], 1, 1)) end
					update()
				end)
			end
			update()
		end

		function Tab:Divider()
			paint(new("Frame", {Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, BackgroundTransparency = 0.6, Parent = page}), "BackgroundColor3", "Sub")
		end

		function Tab:Image(o)
			local f = card(o.Height or 130)
			new("ImageLabel", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = o.Image, ScaleType = Enum.ScaleType.Crop, Parent = f}, {corner(12)})
		end

		function Tab:Progress(o)
			local f = card(52)
			label(f, o.Name, 1).Size = UDim2.new(1, -12, 0, 30)
			local bar = paint(new("Frame", {Position = UDim2.fromOffset(12, 34), Size = UDim2.new(1, -24, 0, 8), Parent = f}, {corner(999)}), "BackgroundColor3", "Panel")
			local fill = paint(new("Frame", {Size = UDim2.fromScale(0, 1), Parent = bar}, {corner(999)}), "BackgroundColor3", "Accent")
			local api = {}
			function api:Set(v)
				api.Value = math.clamp(v, 0, 1)
				tween(fill, 0.5, {Size = UDim2.fromScale(api.Value, 1)})
			end
			api:Set(o.Default or 0)
			return api
		end

		function Tab:Stepper(o)
			local f = card(38)
			label(f, o.Name, 0.6)
			local num = text(f, "", 13, "Accent", Enum.FontWeight.Bold, {Position = UDim2.new(1, -84, 0, 0), Size = UDim2.fromOffset(40, 38), TextXAlignment = Enum.TextXAlignment.Center})
			local api = {}
			function api:Set(v)
				api.Value = math.clamp(v, o.Min or 0, o.Max or 10)
				num.Text = tostring(api.Value)
				fire(o, api.Value)
			end
			local function key(str, x, dir)
				local btn = new("TextButton", {Text = str, TextSize = 16, Font = Enum.Font.GothamBold, Position = UDim2.new(1, x, 0, 6), Size = UDim2.fromOffset(28, 26), Parent = f}, {corner(8)})
				paint(btn, "BackgroundColor3", "Panel")
				paint(btn, "TextColor3", "Text")
				connect(btn.Activated, function() sound("Click") api:Set(api.Value + dir * (o.Step or 1)) end)
			end
			key("-", -114, -1)
			key("+", -40, 1)
			api:Set(o.Default or o.Min or 0)
			if o.Flag then setters[o.Flag] = function(x) api:Set(x) end end
			return api
		end

		function Tab:Segmented(o)
			local f = card(70)
			label(f, o.Name, 1).Size = UDim2.new(1, -12, 0, 32)
			local holder = paint(new("Frame", {Position = UDim2.fromOffset(10, 32), Size = UDim2.new(1, -20, 0, 30), Parent = f}, {corner(9)}), "BackgroundColor3", "Panel")
			local n = #o.Options
			local pill = paint(new("Frame", {Size = UDim2.new(1 / n, -4, 1, -4), Parent = holder}, {corner(7)}), "BackgroundColor3", "Accent")
			local api = {}
			function api:Set(v)
				local i = table.find(o.Options, v)
				if not i then return end
				api.Value = v
				tween(pill, 0.35, {Position = UDim2.new((i - 1) / n, 2, 0, 2)}, Enum.EasingStyle.Back)
				fire(o, v)
			end
			for i, opt in ipairs(o.Options) do
				local btn = new("TextButton", {Text = tostring(opt), TextSize = 12, FontFace = Font.new(FONT, Enum.FontWeight.SemiBold), BackgroundTransparency = 1,
					Position = UDim2.fromScale((i - 1) / n, 0), Size = UDim2.fromScale(1 / n, 1), ZIndex = 2, Parent = holder})
				paint(btn, "TextColor3", "Text")
				connect(btn.Activated, function() sound("Tab") api:Set(opt) end)
			end
			api:Set(o.Default or o.Options[1])
			if o.Flag then setters[o.Flag] = function(x) api:Set(x) end end
			return api
		end

		function Tab:MultiDropdown(o)
			local f = card(38)
			f.ClipsDescendants = true
			label(f, o.Name, 0.5)
			local count = text(f, "", 12, "Accent", Enum.FontWeight.SemiBold, {Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(0.5, -12, 0, 38), TextXAlignment = Enum.TextXAlignment.Right})
			local list = new("Frame", {Position = UDim2.fromOffset(8, 40), Size = UDim2.new(1, -16, 0, 0), BackgroundTransparency = 1, Parent = f}, {new("UIListLayout", {Padding = UDim.new(0, 4)})})
			local chosen, buttons, opened, api = {}, {}, false, {}
			local function draw()
				local picked = {}
				for _, opt in ipairs(o.Options) do
					if chosen[opt] then table.insert(picked, opt) end
					buttons[opt].Text = (chosen[opt] and "\u{2713}  " or "") .. tostring(opt)
				end
				api.Value = picked
				count.Text = #picked .. " selected"
				fire(o, picked)
			end
			function api:Set(values)
				table.clear(chosen)
				for _, v in ipairs(values) do chosen[v] = true end
				draw()
			end
			for _, opt in ipairs(o.Options) do
				local btn = new("TextButton", {Text = "", TextSize = 12, FontFace = Font.new(FONT), Size = UDim2.new(1, 0, 0, 28), Parent = list}, {corner(6)})
				paint(btn, "BackgroundColor3", "Panel")
				paint(btn, "TextColor3", "Text")
				buttons[opt] = btn
				connect(btn.Activated, function() sound("Click") chosen[opt] = not chosen[opt] draw() end)
			end
			connect(hit(f).Activated, function()
				sound("Click")
				opened = not opened
				tween(f, 0.3, {Size = UDim2.new(1, 0, 0, opened and 44 + #o.Options * 32 or 38)})
			end)
			api:Set(o.Default or {})
			if o.Flag then setters[o.Flag] = function(x) api:Set(x) end end
			return api
		end

		return Tab
	end

	return Window
end

return Yuno
end)()

-- Close the old window when the script is run again
local env = (getgenv and getgenv()) or _G
if env.YunoWindow then pcall(function() env.YunoWindow:Destroy() end) end

local Window = Yuno:CreateWindow({
	Title = "Yuno Hub",
	Subtitle = "yellow button to hide",
	Theme = "Sakura",
	ToggleKey = Enum.KeyCode.RightShift,
	Volume = 0.5,
	-- Key = "yuno123", -- remove the two dashes to lock the menu with a key
	-- Background = "rbxassetid://YOUR_IMAGE_ID",
	-- BackgroundTransparency = 0.7,
})

env.YunoWindow = Window

Window:Watermark("Yuno Hub")

local Main = Window:CreateTab("Main", "\u{1F3E0}")
Main:Section("Controls")
Main:Slider({Name = "Example slider", Min = 0, Max = 100, Default = 50, Callback = print})
Main:Toggle({Name = "Example toggle", Flag = "Example", Callback = function(v) print("Toggle:", v) end})
Main:Button({Name = "Send notification", Callback = function()
	Window:Notify({Title = "Yuno", Text = "Hello from Yuno Library!", Duration = 3})
end})
Main:Textbox({Name = "Nickname", Callback = print})
Main:Dropdown({Name = "Mode", Options = {"Easy", "Normal", "Hard"}, Default = "Normal", Callback = print})
Main:Keybind({Name = "Action key", Default = Enum.KeyCode.F, Callback = function() print("pressed") end})
Main:ColorPicker({Name = "Color", Callback = function() end})

local Settings = Window:CreateTab("Settings", "\u{2699}")
Settings:Dropdown({Name = "Theme", Options = Yuno:GetThemes(), Default = "Sakura",
	Callback = function(v) Window:SetTheme(v) end})
Settings:Slider({Name = "Sound volume", Min = 0, Max = 1, Step = 0.1, Default = 0.5, Callback = function(v) Window:SetVolume(v) end})
Settings:Paragraph("About", "Yuno Library: themes, animations and sounds in one module.")

local Extra = Window:CreateTab("Extra", "\u{2728}")
Extra:Segmented({Name = "Quality", Options = {"Low", "Medium", "High"}, Default = "High", Flag = "Quality"})
Extra:Stepper({Name = "Amount", Min = 0, Max = 20, Default = 5, Flag = "Amount"})
Extra:MultiDropdown({Name = "Items", Options = {"Apple", "Banana", "Cherry"}, Flag = "Items"})
Extra:Divider()
local bar = Extra:Progress({Name = "Loading", Default = 0.2})
Extra:Button({Name = "Fill progress", Callback = function() bar:Set(1) end})
local saved
Extra:Button({Name = "Save config", Callback = function() saved = Window:ExportConfig() end})
Extra:Button({Name = "Load config", Callback = function() if saved then Window:ImportConfig(saved) end end})
-- Extra:Image({Image = "rbxassetid://YOUR_IMAGE_ID", Height = 130})
Extra:Button({Name = "Save to file", Callback = function() Window:SaveFile("default") end})
Extra:Button({Name = "Load from file", Callback = function() Window:LoadFile("default") end})
