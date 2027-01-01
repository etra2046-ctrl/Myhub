--[[
  Universal Hub для Roblox (Android, сенсорное управление)
  1) Сервисы и настройки   2) Элементы UI   3) Функции
  4) Вкладки               5) Запуск и выгрузка
]]

-- ========== 1. Сервисы и настройки ==========
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local StarterPlayer = game:GetService("StarterPlayer")
local LP = Players.LocalPlayer

local env = (getgenv and getgenv()) or _G
if env.UniversalHubUnload then pcall(env.UniversalHubUnload) end

local S = {
	FlySpeed = 50, Boost = 30, JumpHeight = 40,
	WalkSpeed = 50, JumpPower = 100, Gravity = 100, FOV = 90,
	MenuScale = 100, EspRange = 1500, WinScale = 100, DanceSpeed = 1, SpinSpeed = 12, Rocket = 180, EspColor = 1, LiftSpeed = 50, HopMax = 60, SkillOffset = 104, Remember = 0, Ping = 0,
}
local on, toggles, conns, saved = {}, {}, {}, {}
local alive = true

local C = {
	bg = Color3.fromRGB(19, 14, 34), side = Color3.fromRGB(28, 21, 50),
	row = Color3.fromRGB(40, 31, 68), off = Color3.fromRGB(77, 66, 112),
	accent = Color3.fromRGB(150, 90, 255), text = Color3.fromRGB(244, 240, 255), muted = Color3.fromRGB(170, 158, 205),
}
local themes = {
	{"Аврора", Color3.fromRGB(150, 90, 255), Color3.fromRGB(40, 185, 225)},
	{"Закат", Color3.fromRGB(245, 125, 70), Color3.fromRGB(220, 60, 165)},
	{"Мята", Color3.fromRGB(30, 180, 135), Color3.fromRGB(60, 120, 250)},
	{"Сакура", Color3.fromRGB(230, 80, 145), Color3.fromRGB(140, 95, 240)},
}
local theme, grads = 1, {}
local function themeSeq()
	return ColorSequence.new(themes[theme][2], themes[theme][3])
end

-- Настройки запоминаются между запусками
local remembered = {}
local favs = {} -- функции, закреплённые на экране
local HttpService = game:GetService("HttpService")
local FILE = "UniversalHub.json"
pcall(function()
	local data = HttpService:JSONDecode(readfile(FILE))
	for k, v in pairs(data) do
		if type(v) == "number" and S[k] then S[k] = v end
	end
	if themes[data.Theme] then theme = data.Theme end
	if type(data.On) == "table" then remembered = data.On end
	if type(data.Favs) == "table" then
		for _, n in ipairs(data.Favs) do favs[n] = true end
	end
end)
local function save()
	pcall(function()
		local data = {Theme = theme}
		local names = {}
		for n in pairs(favs) do table.insert(names, n) end
		data.Favs = names
		if S.Remember == 1 then
			local keep = {}
			for n, v in pairs(on) do
				if v then table.insert(keep, n) end
			end
			data.On = keep
		end
		for k, v in pairs(S) do data[k] = v end
		writefile(FILE, HttpService:JSONEncode(data))
	end)
end

local function bind(signal, fn)
	table.insert(conns, signal:Connect(fn))
end

local function character()
	local c = LP.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return h, r end
end

-- ========== 2. Элементы UI ==========
local order = 0
local function new(class, props)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then
		order = order + 1
		o.LayoutOrder = order
		o.BorderSizePixel = 0
	end
	local parent = props.Parent
	props.Parent = nil
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end

local function text(class, props)
	local p = {Font = Enum.Font.GothamMedium, TextSize = 14, TextColor3 = C.text, BackgroundColor3 = C.row}
	if class == "TextButton" then p.AutoButtonColor = false end
	for k, v in pairs(props) do p[k] = v end
	return new(class, p)
end

local function corner(o, r)
	new("UICorner", {CornerRadius = UDim.new(0, r or 9), Parent = o})
end

-- Градиент текущей темы и светящаяся рамка
local function paint(o)
	local g = new("UIGradient", {Color = themeSeq(), Parent = o})
	table.insert(grads, g)
	return g
end

local function glow(o)
	local stroke = new("UIStroke", {Color = Color3.new(1, 1, 1), Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = o})
	return paint(stroke)
end

local function list(parent)
	new("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = parent})
end

local function tween(o, t, props, style)
	TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad), props):Play()
end

local function isPress(i)
	return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
end

-- Следит за пальцем, пока его не отпустят
local function follow(input, moved, finished)
	local a, b
	a = UIS.InputChanged:Connect(function(i)
		if i == input or i.UserInputType == Enum.UserInputType.MouseMovement then moved(i.Position) end
	end)
	b = input.Changed:Connect(function()
		if input.UserInputState == Enum.UserInputState.End then
			a:Disconnect()
			b:Disconnect()
			finished()
		end
	end)
end

-- Если окна перекрываются, касание получает только верхнее
local claim = setmetatable({}, {__mode = "k"})
local function press(o, i)
	while o.Parent and not o.Parent:IsA("ScreenGui") do o = o.Parent end
	if o.ZIndex > (claim[i] or 0) then claim[i] = o.ZIndex end
	return o.ZIndex
end

-- Защита от случайных касаний: только чистый тап, без сдвига и прокрутки
local lastTap = 0
local function bounce(b)
	if not b.Parent or b.Parent:FindFirstChildOfClass("UIListLayout") then return end
	local sc = b:FindFirstChildOfClass("UIScale") or new("UIScale", {Parent = b})
	tween(sc, 0.08, {Scale = 0.9})
	task.delay(0.1, function() tween(sc, 0.25, {Scale = 1}, Enum.EasingStyle.Back) end)
end

local function tap(b, fn)
	b.InputBegan:Connect(function(i)
		if not isPress(i) then return end
		local start, far = i.Position, false
		local z = press(b, i)
		local sf = b:FindFirstAncestorOfClass("ScrollingFrame")
		local canvas = sf and sf.CanvasPosition
		follow(i, function(p)
			if (p - start).Magnitude > 10 then far = true end
		end, function()
			local scrolled = sf and (sf.CanvasPosition - canvas).Magnitude > 2
			if far or scrolled or claim[i] ~= z or os.clock() - lastTap < 0.25 then return end
			lastTap = os.clock()
			bounce(b)
			fn()
		end)
	end)
end

local function draggable(handle, target, onTap)
	bind(handle.InputBegan, function(i)
		if not isPress(i) then return end
		local start, pos, moved = i.Position, target.Position, false
		local z = press(handle, i)
		follow(i, function(p)
			local d = p - start
			if claim[i] ~= z then return end
			if d.Magnitude > 8 then moved = true end
			if moved then
				target.Position = UDim2.new(pos.X.Scale, pos.X.Offset + d.X, pos.Y.Scale, pos.Y.Offset + d.Y)
			end
		end, function()
			if not moved and onTap and claim[i] == z then onTap() end
		end)
	end)
end

local gui = new("ScreenGui", {Name = "UniversalHub", ResetOnSpawn = false, DisplayOrder = 999,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling})
pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent = LP:WaitForChild("PlayerGui") end

local main = new("TextButton", {Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(440, 280), AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = C.bg, BackgroundTransparency = 0.04,
	Active = true, Visible = false, Parent = gui})
corner(main, 18)
local border = glow(main)
-- Переливание рамки работает только при открытом меню
local shimmer = TweenService:Create(border, TweenInfo.new(5, Enum.EasingStyle.Linear,
	Enum.EasingDirection.InOut, -1), {Rotation = 360})
bind(main:GetPropertyChangedSignal("Visible"), function()
	if main.Visible then shimmer:Play() else shimmer:Pause() end
end)
local scale = new("UIScale", {Parent = main})

local function fitScale()
	local vp = workspace.CurrentCamera.ViewportSize
	return math.min(1, (vp.X - 30) / 440, (vp.Y - 80) / 280) * S.MenuScale / 100
end

local header = new("Frame", {Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, Active = true, Parent = main})
local avatar = new("ImageLabel", {Image = "rbxthumb://type=AvatarHeadShot&id=" .. LP.UserId .. "&w=150&h=150",
	Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(10, 5), BackgroundColor3 = C.row, Parent = header})
corner(avatar, 15)
glow(avatar)
paint(text("TextLabel", {Text = "Universal Hub v7", Font = Enum.Font.GothamBold, TextSize = 17,
	TextColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, -230, 1, 0), Position = UDim2.fromOffset(48, 0),
	TextXAlignment = Enum.TextXAlignment.Left, BackgroundTransparency = 1, Parent = header}))
local stats = text("TextLabel", {Text = "", TextSize = 11, Size = UDim2.fromOffset(120, 26),
	Position = UDim2.new(1, -176, 0, 7), BackgroundColor3 = C.side, Parent = header})
corner(stats, 13)
local frames, since = 0, os.clock()
bind(RunService.RenderStepped, function()
	frames = frames + 1
	local now = os.clock()
	if now - since < 0.5 then return end
	if main.Visible then
		local n = 0
		for _, v in pairs(on) do
			if v then n = n + 1 end
		end
		stats.Text = math.floor(frames / (now - since) + 0.5) .. " FPS • вкл: " .. n
	end
	frames, since = 0, now
end)
local minBtn = text("TextButton", {Text = "—", Size = UDim2.fromOffset(40, 30), Position = UDim2.new(1, -48, 0, 5), Parent = header})
corner(minBtn)
local openBtn = text("TextButton", {Text = "", Size = UDim2.fromOffset(52, 52),
	Position = UDim2.new(0, 16, 0.3, 0), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, Parent = gui})
corner(openBtn, 26)
paint(openBtn)
text("TextLabel", {Text = "✦UH", Font = Enum.Font.GothamBold, Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1, Parent = openBtn})

local function setOpen(state)
	if state then
		main.Visible, openBtn.Visible = true, false
		scale.Scale = fitScale() * 0.8
		tween(scale, 0.35, {Scale = fitScale()}, Enum.EasingStyle.Back)
	else
		tween(scale, 0.15, {Scale = 0.01})
		task.delay(0.15, function() main.Visible, openBtn.Visible = false, true end)
	end
end
draggable(header, main)
draggable(openBtn, openBtn, function() setOpen(true) end)
tap(minBtn, function() setOpen(false) end)

local side = new("Frame", {Size = UDim2.new(0, 108, 1, -48), Position = UDim2.fromOffset(8, 40),
	BackgroundColor3 = C.side, Parent = main})
corner(side, 10)
new("UIListLayout", {Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, Parent = side})
new("UIPadding", {PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), Parent = side})

local tabs = {}
local function selectTab(tab)
	for _, t in ipairs(tabs) do
		local active = t == tab
		t.page.Visible = active
		t.grad.Enabled = active
		t.btn.BackgroundColor3 = active and Color3.new(1, 1, 1) or C.row
	end
	tab.page.Position = UDim2.fromOffset(150, 40)
	tween(tab.page, 0.25, {Position = UDim2.fromOffset(124, 40)})
end

local function addTab(title)
	local t = {}
	t.btn = text("TextButton", {Text = "", Size = UDim2.new(1, -6, 0, 28), Parent = side})
	corner(t.btn, 12)
	t.grad = paint(t.btn)
	text("TextLabel", {Text = title, TextSize = 13, BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1), Parent = t.btn})
	t.page = new("ScrollingFrame", {Size = UDim2.new(1, -132, 1, -48), Position = UDim2.fromOffset(124, 40),
		BackgroundTransparency = 1, ScrollBarThickness = 3, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false, Parent = main})
	list(t.page)
	table.insert(tabs, t)
	tap(t.btn, function() selectTab(t) end)
	return t.page
end

local function row(page, height, title, labelHeight)
	local r = new("Frame", {Size = UDim2.new(1, -8, 0, height), BackgroundColor3 = C.row, Parent = page})
	corner(r)
	local l = text("TextLabel", {Text = title, Size = UDim2.new(1, -90, 0, labelHeight or height),
		Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left, Parent = r})
	return r, l
end

-- Всплывающие уведомления
local toastBox = text("TextLabel", {Text = "", TextSize = 13, Size = UDim2.fromOffset(300, 34),
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -130), ZIndex = 100, Parent = gui})
corner(toastBox, 17)
glow(toastBox)
local toastId = 0
local function toast(msg)
	toastId = toastId + 1
	local id = toastId
	toastBox.Text = msg
	tween(toastBox, 0.25, {Position = UDim2.new(0.5, 0, 0, 8)})
	task.delay(2, function()
		if id == toastId then tween(toastBox, 0.25, {Position = UDim2.new(0.5, 0, 0, -130)}) end
	end)
end

-- Функции, которые мешают друг другу, не работают одновременно
local setters, conflicts = {}, {}
for _, pair in ipairs({{"Fly", "Speed Hack"}, {"Fly", "WalkSpeed"}, {"Fly", "Spin"}, {"Fly", "Freeze"},
	{"Speed Hack", "WalkSpeed"}, {"Speed Hack", "Freeze"}, {"High Jump", "JumpPower"}, {"FullBright", "FPS Boost"},
	{"Fly", "Play Dead"}, {"Fly", "Moonwalk"}, {"Spin", "Moonwalk"}, {"Spin", "Play Dead"},
	{"Moonwalk", "Play Dead"}, {"Freeze", "Play Dead"}, {"Bunny Hop", "Play Dead"},
	{"Headstand", "Play Dead"}, {"Headstand", "Fly"}, {"Headstand", "Moonwalk"}, {"Headstand", "Spin"}, {"Headstand", "Freeze"},
	{"NoClip", "Play Dead"}, {"Speed Hack", "Play Dead"}, {"Dance", "Play Dead"}, 
	{"Spasm", "Play Dead"}, {"Spasm", "Fly"}, {"Spasm", "Headstand"}, {"Spasm", "Spin"}, {"Spasm", "Moonwalk"}, {"Infinite Jump", "Bunny Hop"}, {"Player ESP", "VD ESP"},
	{"ShiftLock", "Moonwalk"}, {"ShiftLock", "Spin"}, {"ShiftLock", "Spasm"}}) do
	for i = 1, 2 do
		conflicts[pair[i]] = conflicts[pair[i]] or {}
		table.insert(conflicts[pair[i]], pair[3 - i])
	end
end

local hints = {
	["Fly"] = "Летишь, куда смотришь", ["Speed Hack"] = "Ускорение бега",
	["Infinite Jump"] = "Зажми прыжок: взлёт", ["High Jump"] = "Высокий прыжок",
	["NoClip"] = "Проход сквозь стены", ["WalkSpeed"] = "Своя скорость ходьбы",
	["JumpPower"] = "Своя сила прыжка", ["Gravity"] = "Сила притяжения", ["FOV"] = "Угол обзора камеры",
	["Player ESP"] = "Имена и дистанция", ["FullBright"] = "Светло даже в темноте",
	["FPS Boost"] = "Меньше эффектов и лагов", ["Tap Teleport"] = "Тап при свёрнутом меню",
	["Headstand"] = "Встать на голову",
	["Fake Fling"] = "Будто зафлингали",
	["Spasm"] = "Дёргаешься, как в глюке", ["Moonwalk"] = "Идёшь спиной вперёд", ["Play Dead"] = "Труп, можно пинать", ["Bunny Hop"] = "Зажми прыжок и разгоняйся",
	["Rocket Jump"] = "Взлететь вверх", ["Backflip"] = "Сальто назад",
	["Dance"] = "Стандартный танец Roblox", ["Spin"] = "Вращение на месте", ["Freeze"] = "Зависнуть на месте",
	["Auto Repair"] = "Чинит, пока стоишь у гена",
	["Auto Skillcheck"] = "Сам жмёт проверку на гене",
	["ShiftLock Button"] = "Кнопка на экране", ["Crosshair"] = "Прицел по центру",
	["Murderer Radar"] = "Стрелка на убийцу", ["Gun Alert"] = "Скажет, что выпал пистолет",
	["Auto Generator"] = "Чинит сам, без скилчеков", ["Murderer Tracer"] = "Зелёная линия: убийца виден",
	["Danger Alert"] = "Стрелка в сторону маньяка",
	["Auto Heal"] = "Проверки при лечении сам", ["Rescue Alert"] = "Кто на крюке или лежит",
	["Gen Alert"] = "Где выжившие чинят",
	["VD ESP"] = "Маньяк, игроки, гены, паллеты", ["Killer Alert"] = "Маньяк рядом: скажет",
	["Shot Check"] = "Виден ли убийца", ["Gun ESP"] = "Где выпал пистолет",
}

local function section(page, title)
	paint(text("TextLabel", {Text = title, Font = Enum.Font.GothamBold, TextSize = 11,
		TextColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Left, Parent = page}))
end

-- Состояние функции общее для меню и окошек
local views = {}
local function register(name, callback)
	views[name] = {}
	local function set(v)
		if (on[name] or false) == v then return end
		if v then
			for _, other in ipairs(conflicts[name] or {}) do
				if on[other] then
					setters[other](false)
					toast(other .. " выключен: мешает " .. name)
				end
			end
		end
		on[name] = v
		for _, view in ipairs(views[name]) do view(v) end
		if S.Remember == 1 and alive then save() end
		if callback then callback(v) end
	end
	setters[name] = set
	table.insert(toggles, set)
end

local starViews, setFav = {}, nil
local function card(page, name)
	local r, label = row(page, 52, name, 30)
	label.Font = Enum.Font.GothamBold
	text("TextLabel", {Text = hints[name] or "", TextSize = 11, TextColor3 = C.muted,
		BackgroundTransparency = 1, Size = UDim2.new(1, -124, 0, 18), Position = UDim2.fromOffset(12, 27),
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = r})
	local ring = new("UIStroke", {Color = Color3.new(1, 1, 1), Thickness = 1.5, Transparency = 1, Parent = r})
	paint(ring)
	if views[name] then
		table.insert(views[name], function(v) tween(ring, 0.25, {Transparency = v and 0.15 or 1}) end)
		local star = text("TextButton", {Text = "☆", TextSize = 20, BackgroundTransparency = 1,
			Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -112, 0, 11), Parent = r})
		local function paintStar()
			star.Text = favs[name] and "★" or "☆"
			star.TextColor3 = favs[name] and Color3.fromRGB(255, 210, 60) or C.muted
		end
		paintStar()
		starViews[name] = starViews[name] or {}
		table.insert(starViews[name], paintStar)
		tap(star, function()
			setFav(name, not favs[name])
			save()
		end)
	end
	return r
end

-- Кнопка с градиентом и подписью поверх него
local function gradButton(parent, size, position)
	local b = text("TextButton", {Text = "", Size = size, Position = position, BackgroundColor3 = C.off, Parent = parent})
	corner(b, 12)
	local grad = paint(b)
	grad.Enabled = false
	local label = text("TextLabel", {Text = "", Font = Enum.Font.GothamBold, TextSize = 13,
		BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = b})
	return b, function(active, caption)
		grad.Enabled = active
		b.BackgroundColor3 = active and Color3.new(1, 1, 1) or C.off
		label.Text = caption
	end
end

-- ★ панель быстрых кнопок
local quick = new("Frame", {Size = UDim2.fromOffset(124, 0), AutomaticSize = Enum.AutomaticSize.Y,
	Position = UDim2.new(0, 16, 0.45, 0), BackgroundColor3 = C.bg, BackgroundTransparency = 0.15,
	Visible = false, Parent = gui})
corner(quick, 14)
glow(quick)
list(quick)
local six = UDim.new(0, 6)
new("UIPadding", {PaddingTop = six, PaddingBottom = six, PaddingLeft = six, PaddingRight = six, Parent = quick})
draggable(text("TextLabel", {Text = "★ тяни здесь", TextSize = 11, TextColor3 = C.muted, BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 18), Active = true, Parent = quick}), quick)
local quickButtons = {}
setFav = function(name, v)
	favs[name] = v or nil
	if quickButtons[name] then
		quickButtons[name]:Destroy()
		quickButtons[name] = nil
	end
	if v then
		local b, look = gradButton(quick, UDim2.new(1, 0, 0, 36))
		quickButtons[name] = b
		look(on[name] == true, name)
		tap(b, function() setters[name](not on[name]) end)
		table.insert(views[name], function(state)
			if quickButtons[name] == b then look(state, name) end
		end)
	end
	quick.Visible = next(favs) ~= nil
	for _, paintStar in ipairs(starViews[name] or {}) do paintStar() end
end

local function toggle(page, name, callback)
	register(name, callback)
	local r = card(page, name)
	local pill, look = gradButton(r, UDim2.fromOffset(70, 30), UDim2.new(1, -78, 0, 11))
	look(false, "OFF")
	table.insert(views[name], function(v) look(v, v and "ON" or "OFF") end)
	tap(pill, function() setters[name](not on[name]) end)
end

-- Отдельное окошко: меню только открывает и закрывает его
local topZ, windowCount, windowScales = 1, 0, {}
local function popup(page, name, callback, hasSwitch)
	if hasSwitch then register(name, callback) end
	local n = windowCount
	windowCount = n + 1
	local win = text("TextButton", {Text = "", Size = UDim2.fromOffset(196, 0), AutomaticSize = Enum.AutomaticSize.Y,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10 - (n % 2) * 202, 0, 6 + (n % 5) * 22),
		BackgroundColor3 = C.bg, Visible = false, Parent = gui})
	corner(win, 16)
	glow(win)
	list(win)
	local edge = UDim.new(0, 8)
	new("UIPadding", {PaddingTop = edge, PaddingBottom = edge, PaddingLeft = edge, PaddingRight = edge, Parent = win})
	local pop = new("UIScale", {Parent = win})
	table.insert(windowScales, pop)
	bind(win.InputBegan, function(i)
		if isPress(i) then press(win, i) end
	end)

	local head = new("Frame", {Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, Active = true, Parent = win})
	paint(text("TextLabel", {Text = name, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1, Size = UDim2.new(1, -64, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, Parent = head}))
	local fold = text("TextButton", {Text = "—", Size = UDim2.fromOffset(28, 26), Position = UDim2.new(1, -60, 0, 1), Parent = head})
	local close = text("TextButton", {Text = "✕", Size = UDim2.fromOffset(28, 26), Position = UDim2.new(1, -28, 0, 1), Parent = head})
	corner(fold)
	corner(close)
	local body = new("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Parent = win})
	list(body)
	draggable(head, win)

	local opener, look = gradButton(card(page, name), UDim2.fromOffset(70, 30), UDim2.new(1, -78, 0, 11))
	look(false, "Открыть")
	local function show(v)
		look(v, v and "Скрыть" or "Открыть")
		win.Visible = v
		if v then
			topZ = topZ + 1
			win.ZIndex = topZ
			pop.Scale = 0.5
			tween(pop, 0.3, {Scale = S.WinScale / 100}, Enum.EasingStyle.Back)
		elseif hasSwitch then
			setters[name](false) -- закрытое окно не оставляет функцию включённой
		end
	end
	tap(opener, function() show(not win.Visible) end)
	tap(close, function() show(false) end)
	tap(fold, function()
		body.Visible = not body.Visible
		fold.Text = body.Visible and "—" or "+"
	end)

	if hasSwitch then
		local power, powerLook = gradButton(body, UDim2.new(1, -8, 0, 40))
		powerLook(false, "OFF")
		table.insert(views[name], function(v) powerLook(v, v and "ON" or "OFF") end)
		tap(power, function() setters[name](not on[name]) end)
	end
	return body
end

local sync = {}
local function slider(page, title, key, min, max, changed)
	local r, label = row(page, 54, title .. ": " .. S[key], 28)
	label.Size = UDim2.new(1, -24, 0, 28)
	local hit = text("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, 26),
		Position = UDim2.fromOffset(12, 26), Parent = r})
	local bar = new("Frame", {Size = UDim2.new(1, 0, 0, 8), Position = UDim2.fromOffset(0, 9),
		BackgroundColor3 = C.off, Parent = hit})
	corner(bar, 4)
	local fill = new("Frame", {Size = UDim2.fromScale((S[key] - min) / (max - min), 1),
		BackgroundColor3 = Color3.new(1, 1, 1), Parent = bar})
	paint(fill)
	corner(fill, 4)
	sync[key] = sync[key] or {}
	table.insert(sync[key], function()
		fill.Size = UDim2.fromScale(math.clamp((S[key] - min) / (max - min), 0, 1), 1)
		label.Text = title .. ": " .. S[key]
	end)
	local function apply(p)
		local a = math.clamp((p.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
		S[key] = math.floor(min + (max - min) * a + 0.5)
		for _, show in ipairs(sync[key]) do show() end
				if changed then changed() end
	end
	bind(hit.InputBegan, function(i)
		if not isPress(i) then return end
		local start, drag = i.Position, false
		local z = press(hit, i)
		follow(i, function(p)
			local d = p - start
			if claim[i] ~= z then return end
			-- ползунок реагирует только на движение вбок, а не на прокрутку
			if not drag and math.abs(d.X) > 8 and math.abs(d.X) > math.abs(d.Y) then
				drag = true
				if page:IsA("ScrollingFrame") then page.ScrollingEnabled = false end
			end
			if drag then apply(p) end
		end, function()
			if page:IsA("ScrollingFrame") then page.ScrollingEnabled = true end
			if drag then save() end
		end)
	end)
end

local function button(page, title, callback, confirm)
	local b = text("TextButton", {Text = title, Size = UDim2.new(1, -8, 0, 40), Parent = page})
	corner(b)
	local armed = false
	tap(b, function()
		tween(b, 0.08, {BackgroundColor3 = themes[theme][2]})
		task.delay(0.15, function() tween(b, 0.2, {BackgroundColor3 = C.row}) end)
		if confirm and not armed then
			armed = true
			b.Text = "Нажмите ещё раз"
			task.delay(2, function() armed = false; b.Text = title end)
			return
		end
		armed = false
		b.Text = title
		callback(b)
	end)
end

-- ========== 3. Функции ==========
-- ▲▼ находятся в окошке Fly
local held = {up = 0, down = 0}

local flyParts = {}
local function stopFly()
	for _, o in ipairs(flyParts) do o:Destroy() end
	flyParts = {}
	local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
	if h then h.PlatformStand = false end
end

local function startFly(root)
	stopFly()
	local att = new("Attachment", {Parent = root})
	local vel = new("LinearVelocity", {Attachment0 = att, MaxForce = math.huge,
		RelativeTo = Enum.ActuatorRelativeTo.World, VectorVelocity = Vector3.zero, Parent = root})
	local rot = new("AlignOrientation", {Attachment0 = att, Mode = Enum.OrientationAlignmentMode.OneAttachment,
		MaxTorque = math.huge, Responsiveness = 40, CFrame = root.CFrame, Parent = root})
	flyParts = {att, vel, rot}
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local function wallAhead(root, step)
	rayParams.FilterDescendantsInstances = {root.Parent}
	return workspace:Raycast(root.Position, step + step.Unit * 1.5, rayParams)
end

-- Направление джойстика (работает и на телефоне)
local controls
pcall(function()
	controls = require(LP.PlayerScripts:WaitForChild("PlayerModule", 3)):GetControls()
end)
local function moveInput(h, cam)
	if controls then return controls:GetMoveVector() end
	return cam.CFrame:VectorToObjectSpace(h.MoveDirection)
end

bind(RunService.Heartbeat, function(dt)
	local h, root = character()
	if not h then return end
	local cam = workspace.CurrentCamera
	if on["Fly"] then
		if not flyParts[1] or flyParts[1].Parent ~= root then startFly(root) end
		h.PlatformStand = true
		local m = moveInput(h, cam)
		local dir = cam.CFrame.RightVector * m.X - cam.CFrame.LookVector * m.Z
			+ Vector3.new(0, held.up - held.down, 0)
		if dir.Magnitude > 1 then dir = dir.Unit end
		flyParts[2].VectorVelocity = dir * S.FlySpeed
		flyParts[3].CFrame = cam.CFrame.Rotation
	elseif on["Speed Hack"] then
		local step = h.MoveDirection * (S.Boost * dt)
		if step.Magnitude > 0 and (on["NoClip"] or not wallAhead(root, step)) then
			root.CFrame = root.CFrame + step
		end
	end
	if on["WalkSpeed"] then h.WalkSpeed = S.WalkSpeed end
	if on["JumpPower"] then h.UseJumpPower = true; h.JumpPower = S.JumpPower end
	if on["Gravity"] then workspace.Gravity = S.Gravity end
	if on["FOV"] then cam.FieldOfView = S.FOV end
end)

local lastJump = 0
bind(UIS.JumpRequest, function()
	local h, root = character()
	if not h or on["Fly"] or on["Play Dead"] or on["Spasm"] then return end
	if os.clock() - lastJump < 0.2 then return end
	lastJump = os.clock()
	local grounded = h.FloorMaterial ~= Enum.Material.Air
	if on["High Jump"] and (grounded or on["Infinite Jump"]) then
		h:ChangeState(Enum.HumanoidStateType.Jumping)
		task.delay(0.06, function()
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, math.sqrt(2 * workspace.Gravity * S.JumpHeight), v.Z)
		end)
	elseif on["Infinite Jump"] then
		h:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end)

local solid = {}
local parts, partsOf = {}, nil
local function bodyParts(c)
	-- список частей обновляется раз в секунду, а не каждый кадр
	if partsOf ~= c or os.clock() > parts.expires then
		partsOf, parts = c, {expires = os.clock() + 1}
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") then table.insert(parts, p) end
		end
	end
	return parts
end

bind(RunService.Stepped, function()
	local c = on["NoClip"] and LP.Character
	if not c then return end
	for _, p in ipairs(bodyParts(c)) do
		if p.CanCollide then
			solid[p] = true
			p.CanCollide = false
		end
	end
end)

local function teleport(cf)
	local h, root = character()
	if not h then return end
	h.Sit = false
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = cf
end

local function clearESP()
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			for _, d in ipairs(p.Character:GetDescendants()) do
				if d.Name == "UH_ESP" then d:Destroy() end
			end
		end
	end
end

-- Цвета ESP: в MM2 по ролям, в других играх по настройке
local MM2 = game.GameId == 66654135 or game.PlaceId == 142823291
local espColors = {{"Команда"}, {"Красный", Color3.fromRGB(255, 60, 70)}, {"Синий", Color3.fromRGB(60, 140, 255)},
	{"Зелёный", Color3.fromRGB(60, 220, 100)}, {"Жёлтый", Color3.fromRGB(255, 215, 40)},
	{"Фиолетовый", Color3.fromRGB(170, 100, 255)}, {"Белый", Color3.new(1, 1, 1)}}
local sheriff
local function holds(p, tool)
	local pack = p:FindFirstChildOfClass("Backpack")
	return (pack and pack:FindFirstChild(tool)) or (p.Character and p.Character:FindFirstChild(tool))
end
local function espStyle(p)
	if MM2 then
		if holds(p, "Knife") then return espColors[2][2], "Убийца" end
		if holds(p, "Gun") then
			if p == sheriff then return espColors[3][2], "Шериф" end
			return espColors[5][2], "Герой"
		end
		return espColors[4][2], "Мирный"
	end
	local chosen = espColors[S.EspColor] or espColors[1]
	return chosen[2] or (p.Team and p.TeamColor.Color) or espColors[2][2]
end
-- шериф это первый, у кого в раунде увидели пистолет; следующий с ним это герой
local function trackSheriff()
	local knife, gun = false, false
	for _, p in ipairs(Players:GetPlayers()) do
		if holds(p, "Knife") then knife = true end
		if holds(p, "Gun") then
			gun = true
			sheriff = sheriff or p
		end
	end
	if not knife and not gun then sheriff = nil end
end

local function updateESP()
	local _, myRoot = character()
	if MM2 then trackSheriff() end
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p ~= LP and p.Character
		local head = c and c:FindFirstChild("Head")
		if head then
			local color, role = espStyle(p)
			local hl = c:FindFirstChild("UH_ESP")
				or new("Highlight", {Name = "UH_ESP", FillTransparency = 0.7, Parent = c})
			hl.FillColor, hl.OutlineColor = color, color
			local tag = head:FindFirstChild("UH_ESP")
			if not tag then
				tag = new("BillboardGui", {Name = "UH_ESP", Size = UDim2.fromOffset(160, 24),
					StudsOffset = Vector3.new(0, 2.5, 0), AlwaysOnTop = true, Parent = head})
				text("TextLabel", {Name = "Info", Text = "", Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1, TextSize = 13, TextStrokeTransparency = 0.3, Parent = tag})
			end
			local dist = myRoot and math.floor((head.Position - myRoot.Position).Magnitude) or "?"
			tag.Info.Text = p.DisplayName .. " [" .. dist .. "]" .. (role and " • " .. role or "")
			tag.Info.TextColor3 = color
			local near = not myRoot or dist <= S.EspRange
			hl.Enabled, tag.Enabled = near, near
		end
	end
end

-- ========== 4. Вкладки ==========
local tMove = addTab("🏃 Движение")
local tPlayer = addTab("👤 Игрок")
local tOther = addTab("🧭 Другое")
local tFun = addTab("🤡 Troll")
local tMM2 = addTab("🔪 MM2")
local tVD = addTab("👁 VD")
local tSet = addTab("⚙ Настройки")

section(tMove, "ПОЛЁТ И СКОРОСТЬ")
local flyBody = popup(tMove, "Fly", function(v)
	if not v then stopFly(); held.up, held.down = 0, 0 end
end, true)
slider(flyBody, "Скорость", "FlySpeed", 10, 200)
local arrows = new("Frame", {Size = UDim2.new(1, -8, 0, 46), BackgroundTransparency = 1, Parent = flyBody})
for index, info in ipairs({{"▲", "up"}, {"▼", "down"}}) do
	local b = text("TextButton", {Text = info[1], TextSize = 22, Size = UDim2.new(0.5, -3, 1, 0),
		Position = UDim2.new((index - 1) * 0.5, (index - 1) * 3, 0, 0), Parent = arrows})
	corner(b, 12)
	bind(b.InputBegan, function(i)
		if not isPress(i) then return end
		press(b, i)
		held[info[2]] = 1
		follow(i, function() end, function() held[info[2]] = 0 end)
	end)
end
slider(popup(tMove, "Speed Hack", nil, true), "Добавка", "Boost", 5, 150)
section(tMove, "ПРЫЖКИ")
toggle(tMove, "Infinite Jump")
slider(tMove, "Взлёт при зажатии", "LiftSpeed", 20, 150)
toggle(tMove, "High Jump")
slider(tMove, "Высота прыжка", "JumpHeight", 10, 150)
section(tMove, "СТЕНЫ")
popup(tMove, "NoClip", function(v)
	if v then return end
	for p in pairs(solid) do
		if p.Parent then p.CanCollide = true end
	end
	solid = {}
end, true)

toggle(tPlayer, "WalkSpeed", function(v)
	local h = character()
	if v then
		saved.ws = h and h.WalkSpeed or StarterPlayer.CharacterWalkSpeed
	elseif h then
		h.WalkSpeed = saved.ws
	end
end)
slider(tPlayer, "Скорость ходьбы", "WalkSpeed", 16, 200)
toggle(tPlayer, "JumpPower", function(v)
	local h = character()
	if v then
		saved.useJP = h and h.UseJumpPower
		if saved.useJP == nil then saved.useJP = StarterPlayer.CharacterUseJumpPower end
		saved.jp = h and h.JumpPower or StarterPlayer.CharacterJumpPower
	elseif h then
		h.JumpPower = saved.jp
		h.UseJumpPower = saved.useJP
	end
end)
slider(tPlayer, "Сила прыжка", "JumpPower", 50, 300)
toggle(tPlayer, "Gravity", function(v)
	if v then saved.g = workspace.Gravity else workspace.Gravity = saved.g end
end)
slider(tPlayer, "Гравитация", "Gravity", 10, 300)
toggle(tPlayer, "FOV", function(v)
	local cam = workspace.CurrentCamera
	if v then saved.fov = cam.FieldOfView else cam.FieldOfView = saved.fov end
end)
slider(tPlayer, "Угол обзора", "FOV", 40, 120)
button(tPlayer, "Reset Character", function()
	local h = character()
	if h then
		h.Health = 0
		h:ChangeState(Enum.HumanoidStateType.Dead)
	end
end, true)

section(tOther, "КОМАНДЫ")
local box = text("TextBox", {Text = "", PlaceholderText = "fly, speed 80, tp ник", ClearTextOnFocus = false,
	Size = UDim2.new(1, -8, 0, 40), Parent = tOther})
corner(box)
glow(box)
local values = {speed = {"WalkSpeed", 16, 300}, jump = {"JumpPower", 50, 400}, gravity = {"Gravity", 10, 300}, fov = {"FOV", 40, 120}}
box.FocusLost:Connect(function(enter)
	local cmd, arg = string.match(string.lower(box.Text), "^%s*;?(%S+)%s*(.-)%s*$")
	if not enter or not cmd then return end
	box.Text = ""
	local v = values[cmd]
	if v then
		local n = tonumber(arg)
		if not n then toast("Пример: " .. cmd .. " 80") return end
		S[v[1]] = math.clamp(n, v[2], v[3])
		for _, show in ipairs(sync[v[1]] or {}) do show() end
		setters[v[1]](true)
	elseif cmd == "off" then
		for _, set in ipairs(toggles) do set(false) end
	elseif cmd == "reset" then
		local h = character()
		if h then h.Health = 0 end
	elseif cmd == "tp" then
		for _, p in ipairs(Players:GetPlayers()) do
			local root = p ~= LP and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if root and arg ~= "" and (string.find(string.lower(p.Name), arg, 1, true)
				or string.find(string.lower(p.DisplayName), arg, 1, true)) then
				teleport(root.CFrame * CFrame.new(0, 0, 3))
				return
			end
		end
		toast("Игрок не найден")
	else
		for name, set in pairs(setters) do
			if string.lower((string.gsub(name, " ", ""))) == cmd then
				set(not on[name])
				return
			end
		end
		toast("Нет такой команды: " .. cmd)
	end
end)
section(tOther, "ВИЗУАЛ")
toggle(tOther, "Player ESP", function(v)
	if not v then clearESP() end
end)
toggle(tOther, "FullBright", function(v)
	if v then
		local bright = {Brightness = 2, ClockTime = 14, GlobalShadows = false, FogEnd = 100000,
			Ambient = Color3.fromRGB(180, 180, 180), OutdoorAmbient = Color3.fromRGB(180, 180, 180)}
		saved.light = {}
		for k, value in pairs(bright) do
			saved.light[k] = Lighting[k]
			Lighting[k] = value
		end
	else
		for k, value in pairs(saved.light) do Lighting[k] = value end
		if saved.atm and saved.atm.Parent then saved.atm.Density = saved.density end
		saved.atm = nil
	end
end)
local boosted, boostRun = {}, 0
local function dim(o)
	if (o:IsA("ParticleEmitter") or o:IsA("Smoke") or o:IsA("Fire") or o:IsA("Sparkles")
		or o:IsA("PostEffect")) and o.Enabled then
		boosted[o] = true
		o.Enabled = false
	end
end
toggle(tOther, "FPS Boost", function(v)
	boostRun = boostRun + 1
	if v then
		local run = boostRun
		saved.shadows = Lighting.GlobalShadows
		Lighting.GlobalShadows = false
		task.spawn(function()
			for _, o in ipairs(Lighting:GetDescendants()) do dim(o) end
			for i, o in ipairs(workspace:GetDescendants()) do
				if run ~= boostRun then return end
				dim(o)
				if i % 400 == 0 then task.wait() end -- порциями, без фриза
			end
		end)
	else
		Lighting.GlobalShadows = saved.shadows
		for o in pairs(boosted) do
			if o.Parent then o.Enabled = true end
		end
		boosted = {}
	end
end)
-- мобильный шифтлок: кнопку можно перетащить куда угодно
local slButton = text("TextButton", {Text = "", Size = UDim2.fromOffset(54, 54), AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(1, -190, 1, -80), BackgroundColor3 = C.bg, Visible = false, ZIndex = 90, Parent = gui})
corner(slButton, 27)
glow(slButton)
local slIcon = new("ImageLabel", {Image = "rbxasset://textures/ui/mouseLock_off@2x.png", BackgroundTransparency = 1,
	Size = UDim2.fromOffset(34, 34), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = slButton})
register("ShiftLock", function(v)
	slIcon.Image = "rbxasset://textures/ui/mouseLock_" .. (v and "on" or "off") .. "@2x.png"
	slButton.BackgroundColor3 = v and themes[theme][2] or C.bg
	local h = character()
	if h and not v then
		h.AutoRotate = true
		h.CameraOffset = Vector3.zero
	end
end)
draggable(slButton, slButton, function() setters["ShiftLock"](not on["ShiftLock"]) end)
toggle(tOther, "ShiftLock Button", function(v)
	slButton.Visible = v
	if not v then setters["ShiftLock"](false) end
end)
bind(RunService.RenderStepped, function()
	if not on["ShiftLock"] then return end
	local h, root = character()
	if not h or h.PlatformStand or h.Sit then return end
	local look = workspace.CurrentCamera.CFrame.LookVector
	h.AutoRotate = false
	h.CameraOffset = Vector3.new(1.75, 0.5, 0)
	if math.abs(look.Y) < 0.99 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + Vector3.new(look.X, 0, look.Z))
	end
end)

-- прицел: в MM2 зеленеет, когда наведён на убийцу (стреляешь сам)
local inset = game:GetService("GuiService"):GetGuiInset()
local cross = new("Frame", {Size = UDim2.fromOffset(30, 30), AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, -inset.Y / 2), BackgroundTransparency = 1, Visible = false, Parent = gui})
local crossParts = {}
for _, r in ipairs({{13, 0, 4, 10}, {13, 20, 4, 10}, {0, 13, 10, 4}, {20, 13, 10, 4}, {13, 13, 4, 4}}) do
	local part = new("Frame", {Position = UDim2.fromOffset(r[1], r[2]), Size = UDim2.fromOffset(r[3], r[4]),
		BackgroundColor3 = Color3.new(1, 1, 1), Parent = cross})
	corner(part, 2)
	new("UIStroke", {Color = Color3.new(0, 0, 0), Transparency = 0.4, Parent = part})
	table.insert(crossParts, part)
end
toggle(tOther, "Crosshair")
local nextAim = 0
bind(RunService.RenderStepped, function()
	local show = on["Crosshair"] or on["ShiftLock"]
	cross.Visible = show == true
	if not show or os.clock() < nextAim then return end
	nextAim = os.clock() + 0.1
	local color = Color3.new(1, 1, 1)
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {LP.Character}
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
	if MM2 then
		local p = model and Players:GetPlayerFromCharacter(model)
		if p and holds(p, "Knife") then color = Color3.fromRGB(60, 255, 90) end
	elseif model and LP.Team and LP.Team.Name == "Killer" and model:FindFirstChildOfClass("Humanoid") then
		color = Color3.fromRGB(255, 60, 70)
	end
	for _, part in ipairs(crossParts) do part.BackgroundColor3 = color end
end)
section(tOther, "ТЕЛЕПОРТ")
toggle(tOther, "Tap Teleport")
bind(UIS.TouchTapInWorld, function(pos, onUI)
	if onUI or not on["Tap Teleport"] then return end
	if main.Visible then toast("Сверни меню для Tap Teleport") return end
	local ray = workspace.CurrentCamera:ViewportPointToRay(pos.X, pos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {LP.Character}
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 2000, params)
	if hit then teleport(CFrame.new(hit.Position + Vector3.new(0, 4, 0))) end
end)
button(tOther, "Save Position", function(b)
	local _, root = character()
	if root then
		saved.cf = root.CFrame
		b.Text = "Позиция сохранена ✓"
		task.delay(1, function() b.Text = "Save Position" end)
	end
end)
button(tOther, "Return to Position", function()
	if saved.cf then teleport(saved.cf) end
end)
local holder = new("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1, Parent = tOther})
list(holder)
local function refreshPlayers()
	if not alive then return end
	for _, o in ipairs(holder:GetChildren()) do
		if o:IsA("TextButton") then o:Destroy() end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP then
			button(holder, "Teleport → " .. p.DisplayName, function()
				local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if r then teleport(r.CFrame * CFrame.new(0, 0, 3)) end
			end)
		end
	end
end
refreshPlayers()
bind(Players.PlayerAdded, refreshPlayers)
bind(Players.PlayerRemoving, function() task.delay(0.2, refreshPlayers) end)

-- ========== Приколы (только твой персонаж) ==========
local dance, danceNo = nil, 1
local function stopDance()
	if dance then dance:Stop(); dance = nil end
end
local function dances(h)
	local list = {}
	local animate = h.Parent:FindFirstChild("Animate")
	for _, name in ipairs({"dance", "dance2", "dance3", "cheer", "laugh", "wave", "point"}) do
		local folder = animate and animate:FindFirstChild(name)
		if folder then
			for _, a in ipairs(folder:GetChildren()) do
				if a:IsA("Animation") then table.insert(list, a) end
			end
		end
	end
	return list
end
local function startDance()
	stopDance()
	local h = character()
	local list = h and dances(h) or {}
	local animator = h and h:FindFirstChildOfClass("Animator")
	if #list == 0 or not animator then
		toast("В этой игре танцы недоступны")
		setters["Dance"](false)
		return
	end
	danceNo = (danceNo - 1) % #list + 1
	dance = animator:LoadAnimation(list[danceNo])
	dance.Priority = Enum.AnimationPriority.Action
	dance.Looped = true
	dance:Play(0.2)
	dance:AdjustSpeed(S.DanceSpeed)
	toast("Танец " .. danceNo .. " из " .. #list)
end

local danceBody = popup(tFun, "Dance", function(v)
	if v then startDance() else stopDance() end
end, true)
button(danceBody, "Next Dance", function()
	danceNo = danceNo + 1
	if on["Dance"] then startDance() else setters["Dance"](true) end
end)
button(danceBody, "Random Dance", function()
	danceNo = math.random(1, 100)
	if on["Dance"] then startDance() else setters["Dance"](true) end
end)
slider(danceBody, "Скорость", "DanceSpeed", 1, 5, function()
	if dance then dance:AdjustSpeed(S.DanceSpeed) end
end)
slider(popup(tFun, "Spin", nil, true), "Скорость", "SpinSpeed", 2, 40)
popup(tFun, "Moonwalk", function(v)
	local h = character()
	if h then h.AutoRotate = not v end
end, true)
local function playPose(h, name, fade)
	local animate = h.Parent:FindFirstChild("Animate")
	local folder = animate and animate:FindFirstChild(name)
	local anim = folder and folder:FindFirstChildOfClass("Animation")
	local animator = h:FindFirstChildOfClass("Animator")
	if not (anim and animator) then return nil end
	local track = animator:LoadAnimation(anim)
	track.Priority = Enum.AnimationPriority.Action4
	track.Looped = true
	track:Play(fade)
	return track
end

-- тряпичные суставы (шею и корень не трогаем, чтобы персонаж не умер)
local joints, extras = {}, {}
local function ragdoll(c, enabled)
	for _, m in ipairs(joints) do m.Enabled = true end
	for _, o in ipairs(extras) do o:Destroy() end
	joints, extras = {}, {}
	if not enabled then return end
	for _, m in ipairs(c:GetDescendants()) do
		if m:IsA("Motor6D") and m.Part0 and m.Part1 and m.Name ~= "Root" and m.Name ~= "RootJoint" and m.Name ~= "Neck" then
			local a0 = new("Attachment", {CFrame = m.C0, Parent = m.Part0})
			local a1 = new("Attachment", {CFrame = m.C1, Parent = m.Part1})
			local socket = new("BallSocketConstraint", {Attachment0 = a0, Attachment1 = a1, LimitsEnabled = true,
				UpperAngle = 70, Parent = m.Part0})
			local free = new("NoCollisionConstraint", {Part0 = m.Part0, Part1 = m.Part1, Parent = m.Part0})
			m.Enabled = false
			table.insert(joints, m)
			for _, o in ipairs({a0, a1, socket, free}) do table.insert(extras, o) end
		end
	end
end

local deadTracks = {}
popup(tFun, "Play Dead", function(v)
	for _, t in ipairs(deadTracks) do t:Stop(0.2) end
	deadTracks = {}
	local h, root = character()
	if not h then return end
	ragdoll(h.Parent, v)
	h.PlatformStand = v
	if not v then h:ChangeState(Enum.HumanoidStateType.GettingUp) return end
	-- как в MM2: подкашиваются ноги, тело валится и замирает
	root.AssemblyLinearVelocity = Vector3.new(0, -8, 0)
	local knees = playPose(h, "sit", 0.15)
	if knees then table.insert(deadTracks, knees) end
	task.delay(0.2, function()
		if not on["Play Dead"] then return end
		local side = math.random(2) == 1 and 1 or -1
		root.AssemblyAngularVelocity = root.CFrame.RightVector * (side * math.random(25, 40) / 10)
			+ Vector3.new(0, math.random(-15, 15) / 10, 0)
		if knees then knees:Stop(0.4) end
		for name, weight in pairs({fall = 0.5, climb = 0.35}) do
			local track = playPose(h, name, 0.4)
			if track then
				track:AdjustWeight(weight, 0.4)
				table.insert(deadTracks, track)
				task.delay(math.random(10, 45) / 100, function() track:AdjustSpeed(0) end)
			end
		end
	end)
end, true)

bind(RunService.Stepped, function()
	local c = on["Play Dead"] and LP.Character
	if not c then return end
	for _, part in ipairs(c:GetChildren()) do
		if part:IsA("BasePart") then part.CanCollide = true end
	end
end)

-- пинки: кто-то набежал на тело, и оно отлетает (двигается только твой персонаж)
local nextKick = 0
bind(RunService.Heartbeat, function()
	if not on["Play Dead"] or os.clock() < nextKick then return end
	local h, root = character()
	if not h then return end
	for _, p in ipairs(Players:GetPlayers()) do
		local other = p ~= LP and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if other then
			local gap = root.Position - other.Position
			local flat = Vector3.new(gap.X, 0, gap.Z)
			if flat.Magnitude > 0.1 and flat.Magnitude < 4 and math.abs(gap.Y) < 5
				and other.AssemblyLinearVelocity.Magnitude > 4 then
				nextKick = os.clock() + 0.35
				root.AssemblyLinearVelocity = flat.Unit * 16 + Vector3.new(0, 12, 0)
				root.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6))
				break
			end
		end
	end
end)

local spasmTrack, nextJolt = nil, 0
popup(tFun, "Spasm", function(v)
	if spasmTrack then spasmTrack:Stop(0.2); spasmTrack = nil end
	local h, root = character()
	if not h then return end
	h.PlatformStand = v
	if not v then h:ChangeState(Enum.HumanoidStateType.GettingUp) return end
	spasmTrack = playPose(h, "climb", 0.1)
	root.AssemblyAngularVelocity = root.CFrame.RightVector * 5 -- падаешь на спину
	nextJolt = os.clock() + 0.5
end, true)
bind(RunService.Heartbeat, function()
	if not on["Spasm"] or os.clock() < nextJolt then return end
	local h, root = character()
	if not h then return end
	nextJolt = os.clock() + math.random(7, 20) / 100
	h.PlatformStand = true
	root.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-5, 5), math.random(-8, 8))
	root.AssemblyLinearVelocity = Vector3.new(math.random(-3, 3), math.random(0, 10), math.random(-3, 3))
	if spasmTrack then spasmTrack:AdjustSpeed(math.random(-50, 90) / 10) end
end)
local stand = {}
popup(tFun, "Headstand", function(v)
	for _, o in ipairs(stand) do o:Destroy() end
	stand = {}
	local h, root = character()
	if not h then return end
	h.PlatformStand = v
	if v then
		local _, yaw = root.CFrame:ToOrientation()
		local att = new("Attachment", {Parent = root})
		local align = new("AlignOrientation", {Attachment0 = att, Mode = Enum.OrientationAlignmentMode.OneAttachment,
			MaxTorque = math.huge, Responsiveness = 30, CFrame = CFrame.Angles(0, yaw, math.pi), Parent = root})
		stand = {att, align}
	else
		h:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end, true)
slider(popup(tFun, "Bunny Hop", nil, true), "Разгон", "HopMax", 20, 150)
popup(tFun, "Freeze", function(v)
	local _, root = character()
	if root then root.Anchored = v end
end, true)

local rocket = popup(tFun, "Rocket Jump")
slider(rocket, "Сила", "Rocket", 60, 400)
button(rocket, "ЗАПУСК 🚀", function()
	local h, root = character()
	if not h then return end
	h:ChangeState(Enum.HumanoidStateType.Jumping)
	task.delay(0.06, function() root.AssemblyLinearVelocity = Vector3.new(0, S.Rocket, 0) end)
end)

local flipping = false
button(popup(tFun, "Backflip"), "САЛЬТО", function()
	local h, root = character()
	if not h or flipping then return end
	if on["Fly"] or on["Play Dead"] or on["Headstand"] then
		toast("Сначала выключи Fly, Play Dead и Headstand")
		return
	end
	flipping = true
	task.spawn(function()
		h.PlatformStand = true
		local swing = playPose(h, "jump", 0.1) -- замах руками
		local tuck
		local start, t, length = root.CFrame, 0, 0.8
		while t < length and root.Parent do
			t = math.min(t + RunService.Heartbeat:Wait(), length)
			local a = t / length
			local turn = a * a * (3 - 2 * a) -- толчок, быстрый оборот, мягкое приземление
			if a > 0.18 and a < 0.7 and not tuck then tuck = playPose(h, "sit", 0.12) end -- группировка
			if a >= 0.7 and tuck then tuck:Stop(0.15); tuck = nil end
			root.CFrame = start * CFrame.new(0, 36 * a * (1 - a), 4 * turn) * CFrame.Angles(turn * 2 * math.pi, 0, 0)
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
		if tuck then tuck:Stop() end
		if swing then swing:Stop(0.2) end
		h.PlatformStand = false
		h:ChangeState(Enum.HumanoidStateType.Landed)
		flipping = false
	end)
end)

local faking = false
button(popup(tFun, "Fake Fling"), "УЛЕТЕТЬ", function()
	local h, root = character()
	if not h or faking then return end
	if on["Fly"] or on["Play Dead"] or on["Headstand"] then
		toast("Сначала выключи Fly, Play Dead и Headstand")
		return
	end
	faking = true
	task.spawn(function()
		local start, t, length = root.CFrame, 0, 2.2
		local angle = math.random() * 2 * math.pi
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		h.PlatformStand = true
		while t < length and root.Parent do
			t = math.min(t + RunService.Heartbeat:Wait(), length)
			local a = t / length
			local away = math.sin(a * math.pi) -- улетел и вернулся
			root.CFrame = (start + dir * (50 * away) + Vector3.new(0, 80 * away, 0))
				* CFrame.Angles(a * 14 * math.pi, a * 6 * math.pi, a * 10 * math.pi)
			-- скорость всегда нулевая, поэтому никого не толкает
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
		root.CFrame = start
		h.PlatformStand = false
		h:ChangeState(Enum.HumanoidStateType.GettingUp)
		faking = false
	end)
end)

local nextHop = 0
local hopSpeed = 0
bind(RunService.Stepped, function()
	local h, root = character()
	if not h or on["Fly"] or on["Play Dead"] or on["Spasm"] then hopSpeed = 0 return end
	if on["Infinite Jump"] and h.Jump then -- держишь прыжок: летишь вверх
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, S.LiftSpeed, v.Z)
	end
	if not on["Bunny Hop"] then hopSpeed = 0 return end
	local grounded = h.FloorMaterial ~= Enum.Material.Air
	if h.Jump and grounded and os.clock() >= nextHop then
		nextHop = os.clock() + 0.15
		hopSpeed = math.min(hopSpeed + 8, S.HopMax) -- каждый прыжок быстрее
		h:ChangeState(Enum.HumanoidStateType.Jumping)
	elseif grounded and not h.Jump then
		hopSpeed = 0
	end
	local move = h.MoveDirection
	if hopSpeed > 0 and move.Magnitude > 0 then
		local v = root.AssemblyLinearVelocity
		local boost = move * (h.WalkSpeed + hopSpeed)
		root.AssemblyLinearVelocity = Vector3.new(boost.X, v.Y, boost.Z)
	end
end)
local nextHue = 0
bind(RunService.Heartbeat, function(dt)
	local h, root = character()
	if not h then return end
	if on["Spin"] then root.CFrame = root.CFrame * CFrame.Angles(0, dt * S.SpinSpeed, 0) end
	if on["Moonwalk"] then
		h.AutoRotate = false
		if h.MoveDirection.Magnitude > 0 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position - h.MoveDirection)
		end
	end
	
	end)

-- та же функция во второй вкладке
local function mirror(page, name)
	local pill, look = gradButton(card(page, name), UDim2.fromOffset(70, 30), UDim2.new(1, -78, 0, 11))
	local function show(v) look(v, v and "ON" or "OFF") end
	show(on[name] == true)
	table.insert(views[name], show)
	tap(pill, function() setters[name](not on[name]) end)
end

do
	local nextBright = 0
	bind(RunService.Heartbeat, function()
		if not on["FullBright"] or os.clock() < nextBright then return end
		nextBright = os.clock() + 0.5
		local gray = Color3.fromRGB(180, 180, 180)
		Lighting.Brightness, Lighting.ClockTime, Lighting.GlobalShadows, Lighting.FogEnd = 2, 14, false, 100000
		Lighting.Ambient, Lighting.OutdoorAmbient = gray, gray
		local atm = Lighting:FindFirstChildOfClass("Atmosphere")
		if atm and saved.atm ~= atm then saved.atm, saved.density = atm, atm.Density end
		if atm then atm.Density = 0 end
	end)
end

-- ========== MM2 ==========
local gunMark
local function updateGun()
	local gun = workspace:FindFirstChild("GunDrop", true)
	local part = gun and (gun:IsA("BasePart") and gun or gun:FindFirstChildWhichIsA("BasePart", true))
	if gunMark and gunMark.Adornee ~= part then gunMark:Destroy(); gunMark = nil end
	if part and not gunMark then
		gunMark = new("BoxHandleAdornment", {Adornee = part, Size = part.Size * 1.6, AlwaysOnTop = true, ZIndex = 8,
			Transparency = 0.4, Color3 = Color3.fromRGB(255, 215, 40), Parent = part})
	end
end
bind(workspace.DescendantAdded, function(o)
	if on["Gun Alert"] and o.Name == "GunDrop" then toast("🔫 Пистолет выпал!") end
end)
local function murderer()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP and p.Character and holds(p, "Knife") then
			return p.Character:FindFirstChild("HumanoidRootPart"), p.Character:FindFirstChild("Head")
		end
	end
end

-- линия до убийцы: зелёная, когда он на виду (стреляешь сам)
local line = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, Parent = gui})
local mTag
local los = RaycastParams.new()
los.FilterType = Enum.RaycastFilterType.Exclude
los.RespectCanCollide = true
bind(RunService.RenderStepped, function()
	local root, head
	if on["Murderer Tracer"] then root, head = murderer() end
	local _, me = character()
	local myHead = LP.Character and LP.Character:FindFirstChild("Head")
	if not (root and head and me and myHead) then
		line.Visible = false
		if mTag then mTag:Destroy(); mTag = nil end
		return
	end
	los.FilterDescendantsInstances = {LP.Character}
	local hit = workspace:Raycast(myHead.Position, root.Position - myHead.Position, los)
	local clear = not hit or hit.Instance:IsDescendantOf(root.Parent)
	local color = clear and Color3.fromRGB(60, 255, 90) or Color3.fromRGB(255, 60, 70)
	local cam = workspace.CurrentCamera
	local vp = cam.ViewportSize
	local point = cam:WorldToViewportPoint(root.Position)
	local ex, ey = point.X, point.Y
	if point.Z < 0 then ex, ey = vp.X - ex, vp.Y end
	local sx, sy = vp.X / 2, vp.Y - 8
	local dx, dy = ex - sx, ey - sy
	line.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), 3)
	line.Position = UDim2.fromOffset(sx + dx / 2, sy + dy / 2 - inset.Y)
	line.Rotation = math.deg(math.atan2(dy, dx))
	line.BackgroundColor3 = color
	line.Visible = true
	if not mTag or mTag.Adornee ~= head then
		if mTag then mTag:Destroy() end
		mTag = new("BillboardGui", {Adornee = head, Size = UDim2.fromOffset(160, 24),
			StudsOffset = Vector3.new(0, 3.5, 0), AlwaysOnTop = true, Parent = head})
		text("TextLabel", {Name = "Info", Text = "", Font = Enum.Font.GothamBold, TextSize = 15,
			TextStrokeTransparency = 0, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = mTag})
	end
	mTag.Info.Text, mTag.Info.TextColor3 = "🔪 УБИЙЦА " .. math.floor((root.Position - me.Position).Magnitude), color
end)

section(tMM2, "РОЛИ (ESP в MM2 по цветам)")
mirror(tMM2, "Player ESP")
mirror(tMM2, "Crosshair")
toggle(tMM2, "Gun ESP", function(v)
	if not v and gunMark then gunMark:Destroy(); gunMark = nil end
end)
toggle(tMM2, "Murderer Tracer")
toggle(tMM2, "Danger Alert")
toggle(tMM2, "Gun Alert")
section(tMM2, "ДВИЖЕНИЕ И ТЕЛЕПОРТ")
mirror(tMM2, "WalkSpeed")
slider(tMM2, "Скорость", "WalkSpeed", 16, 200)
mirror(tMM2, "JumpPower")
slider(tMM2, "Прыжок", "JumpPower", 50, 300)
button(tMM2, "TP к пистолету", function()
	local gun = workspace:FindFirstChild("GunDrop", true)
	if gun then teleport(gun:GetPivot() + Vector3.new(0, 3, 0)) else toast("Пистолет пока не выронили") end
end)

-- ========== Violence District ==========
local marks, gens, pallets, nextScan = {}, {}, {}, 0
local function clearVD()
	for _, m in pairs(marks) do
		m.hl:Destroy()
		if m.tag then m.tag:Destroy() end
	end
	marks, nextScan = {}, 0
end
local function mark(obj, adornee, color, info)
	local m = marks[obj]
	if not m then
		m = {}
		if obj:IsA("Model") then
			m.hl = new("Highlight", {Adornee = obj, FillTransparency = 0.6, Parent = obj})
		else
			m.hl = new("BoxHandleAdornment", {Adornee = obj, Size = obj.Size * 1.05, AlwaysOnTop = true, ZIndex = 5,
				Transparency = 0.6, Parent = obj})
		end
		marks[obj] = m
	end
	if m.hl:IsA("Highlight") then
		m.hl.FillColor, m.hl.OutlineColor = color, color
	else
		m.hl.Color3 = color
	end
	if not info then return end
	if not m.tag then
		m.tag = new("BillboardGui", {Name = "UH_VD", Adornee = adornee, Size = UDim2.fromOffset(180, 22),
			StudsOffset = Vector3.new(0, 2.5, 0), AlwaysOnTop = true, Parent = adornee})
		text("TextLabel", {Name = "Info", Text = "", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
			TextSize = 12, TextStrokeTransparency = 0.2, Parent = m.tag})
	end
	m.tag.Info.Text, m.tag.Info.TextColor3 = info, color
end
local function flag(p, c, names)
	for _, n in ipairs(names) do
		if c:GetAttribute(n) == true or p:GetAttribute(n) == true then return true end
	end
	return false
end
local function survivorState(p, c, h)
	if flag(p, c, {"IsHooked", "isHooked"}) then return Color3.fromRGB(255, 50, 50), "На крюке" end
	if flag(p, c, {"Knocked", "isKnocked", "IsCarried", "isCarried"}) then return Color3.fromRGB(255, 140, 30), "Лежит" end
	if h.Health < h.MaxHealth then return Color3.fromRGB(255, 225, 40), "Ранен" end
	return Color3.fromRGB(60, 230, 90), "Жив"
end
local function progress(g) return tonumber(g:GetAttribute("RepairProgress")) or 0 end
local function generatorState(g)
	local pct = math.clamp(math.floor(progress(g)), 0, 100)
	if pct >= 100 then return Color3.fromRGB(60, 230, 90), "Готов 100%" end
	if (tonumber(g:GetAttribute("PlayersRepairingCount")) or 0) > 0 then
		return Color3.fromRGB(255, 140, 30), "Чинят " .. pct .. "%"
	end
	if pct > 0 then return Color3.fromRGB(255, 110, 200), "Начат " .. pct .. "%" end
	return Color3.new(1, 1, 1), "Генератор 0%"
end
local bots, scanning, gates, hooks = {}, false, {}, {}
local function biggest(m)
	local best, volume = nil, 0
	for _, c in ipairs(m:GetDescendants()) do
		if c:IsA("BasePart") then
			local v = c.Size.X * c.Size.Y * c.Size.Z
			if v > volume then best, volume = c, v end
		end
	end
	return best
end
-- весь workspace порциями: в новых режимах карта лежит по-разному
local function scanMap()
	if scanning then return end
	scanning = true
	task.spawn(function()
		local g, p, b, seen, gt, hk = {}, {}, {}, {}, {}, {}
		local function pallet(model)
			if model and not seen[model] then
				seen[model] = true
				local part = biggest(model)
				if part then table.insert(p, part) end
			end
		end
		for i, o in ipairs(workspace:GetDescendants()) do
			if o:IsA("Model") then
				local name = string.lower(o.Name)
				if name == "generator" then table.insert(g, o)
				elseif string.find(name, "^palletwrong") then pallet(o)
				elseif name == "gate" or name == "hook" then
					local part = biggest(o)
					if part then table.insert(name == "gate" and gt or hk, part) end
				end
			elseif o:IsA("BasePart") then
				if o.Name == "PrimaryPartPallet" then pallet(o.Parent) end
			elseif o:IsA("Humanoid") and o.Parent and not Players:GetPlayerFromCharacter(o.Parent) then
				local r = o.Parent:FindFirstChild("HumanoidRootPart")
				if r and not r.Anchored then table.insert(b, o.Parent) end
			end
			if i % 1500 == 0 then task.wait() end
		end
		gens, pallets, bots, scanning, gates, hooks = g, p, b, false, gt, hk
	end)
end
local function role(team, c)
	local t = string.lower(tostring(team or ""))
	if string.find(t, "spect") or string.find(t, "lobby") then return nil end
	if string.find(t, "killer") or c:GetAttribute("IsKiller") then return "killer" end
	return "survivor"
end
-- счётчик готовых генераторов (можно перетащить)
local counter = text("TextButton", {Text = "", Font = Enum.Font.GothamBold, Size = UDim2.fromOffset(86, 28),
	Position = UDim2.new(1, -96, 0, 44), BackgroundColor3 = C.bg, BackgroundTransparency = 0.25, Visible = false, Parent = gui})
corner(counter, 14)
draggable(counter, counter)
local function updateVD()
	if os.clock() >= nextScan then
		nextScan = os.clock() + 4
		scanMap()
	end
	for obj in pairs(marks) do
		if not obj.Parent then marks[obj] = nil end
	end
	local _, myRoot = character()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP and p.Character then table.insert(list, {p.Character, p, p.DisplayName, p.Team and p.Team.Name}) end
	end
	for _, m in ipairs(bots) do -- боты на приватном сервере
		if m.Parent then
			local team = m:GetAttribute("Team") or (string.find(string.lower(m.Name), "killer") and "Killer")
			table.insert(list, {m, m, "Бот", team})
		end
	end
	for _, e in ipairs(list) do
		local c, owner, name, team = e[1], e[2], e[3], e[4]
		local h = c:FindFirstChildOfClass("Humanoid")
		local head = c:FindFirstChild("Head") or c:FindFirstChild("HumanoidRootPart")
		local kind = role(team, c)
		if h and head and kind then
			local color, info
			if kind == "killer" then
				color, info = Color3.fromHSV(os.clock() * 0.5 % 1, 1, 1), "МАНЬЯК"
			else
				color, info = survivorState(owner, c, h)
			end
			local far = myRoot and " [" .. math.floor((head.Position - myRoot.Position).Magnitude) .. "]" or ""
			mark(c, head, color, info .. " " .. name .. far)
		end
	end
	for _, g in ipairs(gens) do
		local part = g:FindFirstChild("HitBox") or g.PrimaryPart or g:FindFirstChildWhichIsA("BasePart", true)
		if part then
			local color, info = generatorState(g)
			mark(g, part, color, info)
		end
	end
	for _, part in ipairs(pallets) do mark(part, part, Color3.fromRGB(50, 120, 255)) end
	local done = 0
	for _, g in ipairs(gens) do
		if progress(g) >= 100 then done = done + 1 end
	end
	counter.Text, counter.Visible = "⚙ " .. done .. "/" .. #gens, #gens > 0
	for _, part in ipairs(gates) do mark(part, part, Color3.fromRGB(255, 230, 130)) end
	for _, part in ipairs(hooks) do mark(part, part, Color3.fromRGB(180, 40, 70)) end
end
-- оповещение о маньяке: маленькая стрелка вокруг центра, только когда он рядом
do
	local function label(size, w, h)
		return text("TextLabel", {Text = "", TextSize = size, Font = Enum.Font.GothamBold, BackgroundTransparency = 1,
			Size = UDim2.fromOffset(w, h), AnchorPoint = Vector2.new(0.5, 0.5), TextStrokeTransparency = 0.3,
			Visible = false, ZIndex = 40, Parent = gui})
	end
	local arrow, meters = label(30, 34, 34), label(13, 50, 16)
	arrow.Text = "▲"
	local ping = new("Sound", {SoundId = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.5, Parent = gui})
	local shown, nextPing = false, 0

	-- ближайший маньяк: игроки и боты на приватке
	local function killer(me)
		if MM2 then
			if holds(LP, "Knife") then return nil end
			return (murderer())
		end
		if role(LP.Team and LP.Team.Name, LP.Character) == "killer" then return nil end
		local best, bestDist
		local function check(c, team)
			local r = c and c:FindFirstChild("HumanoidRootPart")
			if r and role(team, c) == "killer" then
				local d = (r.Position - me.Position).Magnitude
				if not bestDist or d < bestDist then best, bestDist = r, d end
			end
		end
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LP then check(p.Character, p.Team and p.Team.Name) end
		end
		for _, m in ipairs(bots) do check(m, m:GetAttribute("Team") or m.Name) end
		return best
	end

	bind(RunService.RenderStepped, function()
		local _, me = character()
		local foe = on["Danger Alert"] and me and killer(me)
		if on["Danger Alert"] and not MM2 and os.clock() >= nextScan then
			nextScan = os.clock() + 5
			scanMap()
		end
		local range = MM2 and 40 or 55
		local dist = foe and (foe.Position - me.Position).Magnitude
		local near = dist and dist < range + (shown and 8 or 0) or false
		if near and not shown and S.Ping == 1 and os.clock() > nextPing then
			nextPing = os.clock() + 10
			game:GetService("SoundService"):PlayLocalSound(ping)
		end
		shown = near
		arrow.Visible, meters.Visible = near, near
		if not near then return end
		local cam = workspace.CurrentCamera
		local rel = cam.CFrame:PointToObjectSpace(foe.Position)
		local a = math.atan2(rel.X, -rel.Z)
		local vp = cam.ViewportSize
		local cy = vp.Y / 2 - inset.Y
		local x, y = math.sin(a), -math.cos(a)
		arrow.Position = UDim2.fromOffset(vp.X / 2 + x * vp.X * 0.2, cy + y * vp.Y * 0.28)
		meters.Position = UDim2.fromOffset(vp.X / 2 + x * (vp.X * 0.2 - 26), cy + y * (vp.Y * 0.28 - 26))
		arrow.Rotation = math.deg(a)
		local t = math.clamp(dist / range, 0, 1)
		local color = Color3.fromRGB(255, 60 + math.floor(150 * t), 60)
		arrow.TextColor3, meters.TextColor3 = color, color
		-- мягко мигает только когда совсем близко
		arrow.TextTransparency = t < 0.4 and 0.35 * math.abs(math.sin(os.clock() * 5)) or 0.1
		meters.Text = math.floor(dist) .. " м"
	end)
end

section(tVD, "ПОДСВЕТКА")
toggle(tVD, "VD ESP", function(v)
	if not v then clearVD(); counter.Visible = false end
end)
mirror(tVD, "Danger Alert")
local hook -- перехват проверок навыка
-- авто-проверка навыка: жмёт, когда стрелка доходит до зоны
local lineBefore, nextPress = 0, 0
local function pressSpace()
	if firesignal then
		firesignal(UIS.InputBegan, {KeyCode = Enum.KeyCode.Space, UserInputType = Enum.UserInputType.Keyboard}, false)
	else
		local vim = game:GetService("VirtualInputManager")
		vim:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
		vim:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
	end
end
bind(RunService.RenderStepped, function()
	if not (on["Auto Heal"] or (on["Auto Generator"] and not hook)) then return end
	local pg = LP:FindFirstChild("PlayerGui")
	local prompt = pg and pg:FindFirstChild("SkillCheckPromptGui")
	local check = prompt and prompt:FindFirstChild("Check")
	local line, goal = check and check:FindFirstChild("Line"), check and check:FindFirstChild("Goal")
	if not (line and goal and check.Visible) then return end
	local moved = line.Rotation ~= lineBefore
	lineBefore = line.Rotation
	local d = (line.Rotation - goal.Rotation) % 360
	if moved and d >= S.SkillOffset - 3 and d <= S.SkillOffset + 10 and os.clock() >= nextPress then
		nextPress = os.clock() + 0.6
		pressSpace()
	end
end)
-- Auto Generator: чинит сам, проверки не появляются, при маньяке отпускает
do
	local repairing, hidden, paused = nil, {}, 0
	local nextTick, nextHook, lastValue, movedAt = 0, 0, -1, 0
	local hud = text("TextLabel", {Text = "", Font = Enum.Font.GothamBold, TextSize = 13, Size = UDim2.fromOffset(180, 24),
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -96), BackgroundColor3 = C.bg,
		BackgroundTransparency = 0.2, Visible = false, Parent = gui})
	corner(hud, 12)
	local bar = new("Frame", {Position = UDim2.new(0, 8, 1, -4), BackgroundColor3 = Color3.fromRGB(60, 230, 90), Parent = hud})
	local function remote(name)
		local r = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
		local g = r and r:FindFirstChild("Generator")
		return g and g:FindFirstChild(name)
	end
	local function nearestPoint(root)
		local best, bestDist = nil, 10
		for _, gen in ipairs(gens) do
			if progress(gen) < 100 then
				for _, part in ipairs(gen:GetDescendants()) do
					if part:IsA("BasePart") and string.find(string.lower(part.Name), "generatorpoint") then
						local d = (part.Position - root.Position).Magnitude
						if d < bestDist then best, bestDist = part, d end
					end
				end
			end
		end
		return best
	end
	local function answer()
		task.delay(0.5, function()
			local _, root = character()
			local point = repairing or (root and nearestPoint(root))
			local result = remote("SkillCheckResultEvent")
			if on["Auto Generator"] and point and result then
				result:FireServer("success", 1, point:FindFirstAncestorOfClass("Model"), point)
			end
		end)
	end
	local function unhook()
		if hook then hook:Disconnect(); hook = nil end
		for _, c in ipairs(hidden) do c:Enable() end
		hidden = {}
	end
	-- повторяется каждые 3 с: после респауна игра подключает проверки заново
	local function rehook()
		local trigger = remote("SkillCheckEvent")
		if not (trigger and getconnections and remote("SkillCheckResultEvent")) then return end
		if hook then hook:Disconnect() end
		hidden = getconnections(trigger.OnClientEvent)
		for _, c in ipairs(hidden) do c:Disable() end
		hook = trigger.OnClientEvent:Connect(answer)
	end
	bind(RunService.Heartbeat, function()
		if os.clock() < nextTick then return end
		nextTick = os.clock() + 0.25
		local point
		local h, root = character()
		if on["Auto Generator"] and h then
			if os.clock() >= nextScan then nextScan = os.clock() + 4; scanMap() end
			if os.clock() >= nextHook then nextHook = os.clock() + 3; rehook() end
			local ci = LP.Character:FindFirstChild("CheckInterractable")
			if (ci and ci:GetAttribute("isRepairing")) or h.MoveDirection.Magnitude < 0.1 then point = nearestPoint(root) end
			for _, p in ipairs(Players:GetPlayers()) do
				local k = p ~= LP and p.Team and p.Team.Name == "Killer" and p.Character
					and p.Character:FindFirstChild("HumanoidRootPart")
				if point and k and (k.Position - root.Position).Magnitude < 16 then
					point = nil
					paused = os.clock() + 2
				end
			end
		end
		local event = remote("RepairEvent")
		if point then
			local gen = point:FindFirstAncestorOfClass("Model")
			local value = gen and progress(gen) or 0
			if value ~= lastValue then lastValue, movedAt = value, os.clock() end
			hud.Text = "⚙ Чиню " .. math.floor(value) .. "%"
			bar.Size = UDim2.new(0, math.clamp(value / 100, 0, 1) * 164, 0, 2)
			-- прогресс замер (сбили ремонт): запускаю заново
			if point == repairing and os.clock() - movedAt > 4 then
				if event then event:FireServer(point, false) end
				repairing, movedAt = nil, os.clock()
			end
		end
		hud.Visible = point ~= nil or os.clock() < paused
		if not point and os.clock() < paused then
			hud.Text, bar.Size = "⚠ Пауза: маньяк рядом", UDim2.new(0, 0, 0, 0)
		end
		if point == repairing then return end
		if event then
			if repairing then event:FireServer(repairing, false) end
			if point then event:FireServer(point, true) end
		elseif point then
			toast("Ремонт в этой игре не найден")
		end
		repairing = point
	end)
	section(tVD, "ГЕНЕРАТОРЫ")
	toggle(tVD, "Auto Generator", function(v)
		if v then rehook() else unhook() end
	end)
end
do
	local nextCheck, told, busy = 0, {}, {}
	local function where(pos)
		local rel = workspace.CurrentCamera.CFrame:PointToObjectSpace(pos)
		local a = math.deg(math.atan2(rel.X, -rel.Z))
		return math.abs(a) < 45 and "впереди" or math.abs(a) > 135 and "сзади" or a > 0 and "справа" or "слева"
	end
	bind(RunService.Heartbeat, function()
		if os.clock() < nextCheck or not (on["Rescue Alert"] or on["Gen Alert"]) then return end
		nextCheck = os.clock() + 1
		local _, root = character()
		if not root then return end
		if on["Rescue Alert"] then
			for _, p in ipairs(Players:GetPlayers()) do
				local c = p ~= LP and p.Character
				local r = c and c:FindFirstChild("HumanoidRootPart")
				if r then
					local state = flag(p, c, {"IsHooked"}) and "на крюке" or flag(p, c, {"Knocked"}) and "лежит"
					if state and told[p] ~= state then
						toast("🆘 " .. p.DisplayName .. " " .. state .. " · " .. math.floor((r.Position - root.Position).Magnitude) .. " м " .. where(r.Position))
					end
					told[p] = state
				end
			end
		end
		if on["Gen Alert"] then
			if os.clock() >= nextScan then nextScan = os.clock() + 5; scanMap() end
			for _, g in ipairs(gens) do
				local n = tonumber(g:GetAttribute("PlayersRepairingCount")) or 0
				if n > 0 and not busy[g] then
					local pos = g:GetPivot().Position
					toast("⚙ Чинят генератор · " .. math.floor((pos - root.Position).Magnitude) .. " м " .. where(pos))
				end
				busy[g] = n > 0
			end
		end
	end)
end
section(tVD, "ВЫЖИВШИМ")
toggle(tVD, "Auto Heal")
toggle(tVD, "Rescue Alert")
section(tVD, "МАНЬЯКУ И ДОКТОРУ")
toggle(tVD, "Gen Alert")
mirror(tVD, "Crosshair")
section(tVD, "ПОМОЩЬ")
mirror(tVD, "Speed Hack")
slider(tVD, "Добавка скорости", "Boost", 5, 150)
mirror(tVD, "FullBright")

button(tSet, "Тема: " .. themes[theme][1], function(b)
	theme = theme % #themes + 1
	b.Text = "Тема: " .. themes[theme][1]
	for _, g in ipairs(grads) do g.Color = themeSeq() end
	save()
end)
slider(tSet, "Дальность ESP", "EspRange", 100, 3000)
button(tSet, "Размер меню: " .. S.MenuScale .. "%", function(b)
	S.MenuScale = S.MenuScale >= 115 and 70 or S.MenuScale + 15
	b.Text = "Размер меню: " .. S.MenuScale .. "%"
	save()
	scale.Scale = fitScale()
end)
button(tSet, "Размер окошек: " .. S.WinScale .. "%", function(b)
	S.WinScale = S.WinScale >= 120 and 80 or S.WinScale + 20
	b.Text = "Размер окошек: " .. S.WinScale .. "%"
	for _, pop in ipairs(windowScales) do pop.Scale = S.WinScale / 100 end
	save()
end)
button(tSet, "Цвет ESP: " .. (espColors[S.EspColor] or espColors[1])[1], function(b)
	S.EspColor = S.EspColor % #espColors + 1
	b.Text = "Цвет ESP: " .. espColors[S.EspColor][1]
	save()
end)
button(tSet, "Вернуть меню в центр", function()
	main.Position = UDim2.fromScale(0.5, 0.5)
end)

-- ========== 5. Запуск и выгрузка ==========
local function unload()
	alive = false
	for _, set in ipairs(toggles) do pcall(set, false) end
	for _, c in ipairs(conns) do c:Disconnect() end
	gui:Destroy()
	env.UniversalHubUnload = nil
end
env.UniversalHubUnload = unload
button(tSet, "Выключить все функции", function()
	for _, set in ipairs(toggles) do set(false) end
	toast("Все функции выключены")
end)
button(tSet, "Rejoin (перезайти)", function()
	game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
end, true)
button(tSet, "Запоминать включённое: " .. (S.Remember == 1 and "ДА" or "НЕТ"), function(b)
	S.Remember = 1 - S.Remember
	b.Text = "Запоминать включённое: " .. (S.Remember == 1 and "ДА" or "НЕТ")
	save()
end)
button(tSet, "Звук о маньяке: " .. (S.Ping == 1 and "ДА" or "НЕТ"), function(b)
	S.Ping = 1 - S.Ping
	b.Text = "Звук о маньяке: " .. (S.Ping == 1 and "ДА" or "НЕТ")
	save()
end)
button(tSet, "Unload (закрыть хаб)", unload, true)

task.spawn(function()
	while alive do
		if on["Player ESP"] then pcall(updateESP) end
		if on["VD ESP"] then pcall(updateVD) end
		if on["Gun ESP"] then pcall(updateGun) end
		task.wait(0.25)
	end
end)

-- После возрождения сбрасываем то, что было привязано к старому персонажу
bind(LP.CharacterAdded, function()
	setters["Freeze"](false)
	setters["Play Dead"](false)
	setters["Moonwalk"](false)
	setters["Headstand"](false)
	setters["Spasm"](false)
	setters["Dance"](false)
end)

-- Анимация загрузки
local function splash()
	local card = new("Frame", {Size = UDim2.fromOffset(250, 134), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = C.bg, Parent = gui})
	corner(card, 20)
	glow(card)
	local pop = new("UIScale", {Scale = 0.4, Parent = card})
	tween(pop, 0.5, {Scale = 1}, Enum.EasingStyle.Back)
	paint(text("TextLabel", {Text = "✦ UH ✦", Font = Enum.Font.GothamBold, TextSize = 36,
		TextColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 70), Parent = card}))
	local status = text("TextLabel", {Text = "", TextSize = 12, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 74), Parent = card})
	local line = new("Frame", {Size = UDim2.new(1, -40, 0, 6), Position = UDim2.fromOffset(20, 104),
		BackgroundColor3 = C.off, Parent = card})
	corner(line, 3)
	local fill = new("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = line})
	corner(fill, 3)
	paint(fill)
	for i, msg in ipairs({"Рисуем меню…", "Подключаем функции…", "Готово!"}) do
		status.Text = msg
		tween(fill, 0.45, {Size = UDim2.fromScale(i / 3, 1)})
		task.wait(0.55)
	end
	tween(pop, 0.2, {Scale = 0.01})
	task.wait(0.2)
	card:Destroy()
end

-- в MM2 и Violence District сразу открывается их вкладка
for name in pairs(favs) do
	if setters[name] then setFav(name, true) end
end
local skip = {Fly = true, Freeze = true, Spasm = true, Headstand = true, ["Play Dead"] = true}
for _, n in ipairs(remembered) do
	if setters[n] and not skip[n] then setters[n](true) end
end
local isVD = game:GetService("Teams"):FindFirstChild("Killer") ~= nil
selectTab(tabs[MM2 and 5 or isVD and 6 or 1])
splash()
setOpen(true)
toast("Привет, " .. LP.DisplayName .. "!" .. (MM2 and " Открыл MM2" or isVD and " Открыл VD" or ""))
