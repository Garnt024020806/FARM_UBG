-- garn_ui v1.0 - เมนูตั้งค่าฟาร์มแบบใหม่ เขียนเองด้วย Instance ล้วน ไม่โหลด library จากเน็ต
-- แทน farm_ui.luau ได้ในอนาคต แต่เวอร์ชันนี้ยังไม่ทับไฟล์เดิม: เก็บไว้เทียบกันก่อน
--
-- หลักการทำงาน:
--   * ค่าทุกตัวเก็บใน _G.__farm ตารางเดียวกับที่ boxer_auto / style_spin / quest_autoclaim / anti_afk อ่าน
--     ชื่อ key และความหมายเหมือน farm_ui.luau ทุกตัว (DEFAULTS ข้างล่างคัดมาตรงกับ farm_ui.luau)
--   * แตะอะไรในเมนู = เขียน _G.__farm ทันที ไม่ต้อง reload สคริปต์อื่น
--   * เซฟ garnfarm/cfg.txt เหมือนเดิม (บรรทัดละ key=value, ตารางไม่เซฟ) ทุก 2 วิเมื่อค่าเปลี่ยน
--     เมนูนี้ไม่อ่านค่าจากไฟล์หรือค่าที่จำไว้เองกลับมา เปิดใหม่ได้ค่า DEFAULTS เสมอ
--     (กันปัญหา Rayfield autoLoad เอาค่าเก่ามาทับ DEFAULTS ที่เจอกับ farm_ui เดิม)
--   * เมนูซ้อนกันไม่ได้: ใช้ _G.__farmUiGen เหมือน farm_ui.luau ถ้ามีเมนูเก่าอยู่จะสั่ง Unload ก่อน
--   * ทางลัดเดิมยังใช้ได้: _G.__farmUI:Unload() / _G.__farmUI:Get(flag) / _G.__farmUI.Flags[flag]:Set(v) / :Notify(text)
--   * animation ทั้งหมดใช้ TweenService สั้นๆ ไม่มีลูปทุกเฟรม (ไม่กิน fps ของสคริปต์ชก)
--     - toggle: ลูกกลมเลื่อน + เปลี่ยนสี 0.14 วิ Quad Out
--     - dropdown: รายการกาง/หุบด้วยความสูง 0.18 วิ Quad Out
--     - เปลี่ยนแท็บ: หน้ากระดาษเลื่อนเข้า 22px + ม่านสีพื้นค่อยๆ จาง 0.18/0.24 วิ Quad Out
--     - ลากหน้าต่าง: ขอบสว่างขึ้น + เงาเข้มขึ้น 0.14 วิ Quad Out
--     - slider ตอนจับ: ลูกกลมขยาย 18 -> 22 px 0.14 วิ Quad Out
--   * widget ที่มี: toggle, dropdown (ช่องเลือก), slider (แถบเลื่อน),
--     ช่องตัวเลขแตะแล้วพิมพ์เปลี่ยน (อยู่ช่องขวาของ slider ทุกตัว พิมพ์เกินขอบจะถูกปรับให้อยู่ในช่วง ไม่ปฏิเสธ)
--
-- ตั้งใจ "ไม่" ย้ายมาในไฟล์นี้: แท็บ Status, แท็บกระเป๋า/โทเคน, HUD มุมขวาบน, logic การหมุน style
-- ของพวกนั้นยังอยู่ใน farm_ui.luau และ style_spin.luau (เมนูนี้ตั้งค่าได้แค่ค่าที่ style_spin อ่าน
-- ส่วนตาราง cfg.spinTable เมนูนี้สร้างให้เหมือน farm_ui ทุกประการ)

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local pl = Players.LocalPlayer

-- STATE ของ Real (ตัวจัดการ live-reload) อาจไม่มีตอนบูตจาก autoexec -> ใส่ตัวสำรองเหมือน farm_boot.luau
local G = (type(getgenv) == "function" and getgenv()) or _G
local ST = nil
do
	local ok, v = pcall(function()
		return rawget(G, "STATE")
	end)
	if ok and type(v) == "table" then
		ST = v
	end
	if not ST then
		local ok2, v2 = pcall(function()
			return rawget(_G, "STATE")
		end)
		if ok2 and type(v2) == "table" then
			ST = v2
		end
	end
end
if not ST then
	ST = {
		alive = function()
			return true
		end,
		connect = function(sig, fn)
			return sig:Connect(fn)
		end,
		onCleanup = function() end,
	}
	G.STATE = ST
end

-- ---------------------------------------------------------------- ค่าเริ่มต้น (คัดจาก farm_ui.luau)
local cfg = _G.__farm or {}
_G.__farm = cfg
local DEFAULTS = {
	farmOn = true,
	requeue = true,
	winner = "none",
	loserKd = 1,
	easeMul = 2,
	loserHeavy = true,
	humanOn = true,
	fastOn = false,
	lockOn = false,
	solo = true,
	ringNearest = true,
	hopOn = true,
	hopAfter = 2,
	retreatOn = true,
	punchRange = 5.0,
	fireGap = 0.30,
	punchRate = 0.7,
	ringId = 1,
	m1 = true,
	guardOn = true,
	dashOn = true,
	counterOn = true,
	feintOn = true,
	ultOn = true,
	ultHp = 45,
	pdHeavyOn = false,
	noTurtleOn = false,
	guardBreakOn = false,
	guardLights = 6,
	ultBreakOn = false,
	adrGateOn = false,
	guardMeterOn = false,
	pdMeterOn = false,
	stamMeterOn = false,
	mixOn = false,
	pdM1On = false,
	dashPunishOn = false,
	reachGateOn = false,
	questOn = true,
	questScan = 15,
	afkOn = true,
	afkEvery = 30,
	fpsOn = true,
	spinOn = false,
	spinMode = "rarity",
	spinStyle = "Takamura",
	spinRarity = "Legendary",
	spinMax = 200,
	spinLock = false,
	spinSkip = true,
	spinDump = false,
}
for key, value in pairs(DEFAULTS) do
	if cfg[key] == nil then
		cfg[key] = value
	end
end

-- เควสต์ที่ห้ามกดรับ (key ย่อยในตาราง cfg.questSkip, true = ข้าม = ไม่กดรับ)
local PROTECTED = { "Jollysome's Gift", "Festive Re-Roll", "Christmas Unusual" }
if type(cfg.questSkip) ~= "table" then
	cfg.questSkip = {}
	for _, name in ipairs(PROTECTED) do
		cfg.questSkip[name] = true
	end
end

-- กันเมนูซ้อน: มีมากกว่า 1 copy ได้ (farm_boot ปล่อยด้วย label คนละอันกับ live-reload)
-- เลข generation ใน _G ใช้ร่วมกันทุก copy -> copy เก่าถูกสั่ง Unload ทิ้งที่นี่
local myUiGen = (_G.__farmUiGen or 0) + 1
_G.__farmUiGen = myUiGen
pcall(function()
	local old = _G.__farmUI
	if old and type(old.Unload) == "function" then
		old:Unload()
	end
end)

-- ---------------------------------------------------------------- ตาราง style สำหรับหมุน (style_spin.luau อ่าน cfg.spinTable)
-- ค่าใน cfg.spinStyle = คีย์ module ของเกม (ไม่ใช่ชื่อที่โชว์บนหน้าจอ) เพราะเซิร์ฟรับคีย์นี้
-- ปกติอ่านตารางสดจาก ReplicatedStorage.Modules.Styles ถ้า require ไม่ได้ใช้ SPIN_FALLBACK
local SPIN_TIERS = { "Uncommon", "Rare", "Mythic", "Legendary", "Shiny" }
local SPIN_TIER_PCT = { Uncommon = 63, Rare = 27, Mythic = 9, Legendary = 1, Shiny = 0.015 }
local SPIN_BONUS = "Takamura"
local SPIN_FALLBACK = {
	{ key = "Sendo", name = "Smash Style", tier = "Uncommon" },
	{ key = "LongGuard", name = "Long Guard Style", tier = "Uncommon" },
	{ key = "Miyata", name = "Counter Style", tier = "Uncommon" },
	{ key = "Turtle", name = "Turtle Style", tier = "Uncommon" },
	{ key = "Basic", name = "Basic Style", tier = "Uncommon" },
	{ key = "Date", name = "Corkscrew Style", tier = "Rare" },
	{ key = "Charge", name = "Charge Style", tier = "Rare" },
	{ key = "Hammer", name = "Hammer Style", tier = "Rare" },
	{ key = "Aoki", name = "Trickster Style", tier = "Rare" },
	{ key = "Dragonfish", name = "Dragonfish Style", tier = "Rare" },
	{ key = "EagleR", name = "Eagle Style", tier = "Rare" },
	{ key = "Ippo", name = "Dempsey Style", tier = "Mythic" },
	{ key = "Hitman", name = "Hitman Style", tier = "Mythic" },
	{ key = "Saeki", name = "Hands Low Style", tier = "Mythic" },
	{ key = "Volk", name = "Wolf Style", tier = "Mythic" },
	{ key = "Bullet", name = "Bullet Style", tier = "Mythic" },
	{ key = "SwitchHit", name = "Switch Hit Style", tier = "Mythic" },
	{ key = "Surgeon", name = "Surgeon Style", tier = "Mythic" },
	{ key = "Takamura", name = "Slugger Style", tier = "Legendary" },
	{ key = "Hawk", name = "Hawk Style", tier = "Legendary" },
	{ key = "Ghost", name = "Ghost Style", tier = "Legendary" },
	{ key = "IronFist", name = "Iron Fist Style", tier = "Legendary" },
	{ key = "Shotgun", name = "Shotgun Style", tier = "Legendary" },
	{ key = "Freedom", name = "Freedom Style", tier = "Legendary" },
	{ key = "Chronos", name = "Chronos Style", tier = "Legendary" },
	{ key = "Joe", name = "White Ash Style", tier = "Legendary" },
	{ key = "Supernova", name = "Supernova Style", tier = "Legendary" },
	{ key = "Monstrosity", name = "Deimos Style", tier = "Legendary" },
	{ key = "NanomachinesShiny", name = "Nanomachines Style", tier = "Shiny" },
	{ key = "FirstHeroShiny", name = "Sovereign Style", tier = "Shiny" },
	{ key = "DrillShiny", name = "Drill Style", tier = "Shiny" },
	{ key = "CoyoteShiny", name = "Coyote Style", tier = "Shiny" },
	{ key = "GodspeedShiny", name = "Godspeed Style", tier = "Shiny" },
}

local function buildSpinTable()
	local rows = {}
	local ok, styles = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local m = rs and rs:FindFirstChild("Modules")
		local f = m and m:FindFirstChild("Styles")
		if not f then
			return nil
		end
		return require(f)
	end)
	if ok and type(styles) == "table" then
		-- กติกาเดียวกับหน้าร้าน: เอาเฉพาะตัวที่ไม่ Hidden มีชื่อโชว์ และอยู่ในระดับที่เมนูเลือกได้
		for key, v in pairs(styles) do
			if type(v) == "table" and not v.Hidden then
				local tier = if v.Shiny == true then "Shiny" else (if type(v.Rarity) == "string" then v.Rarity else nil)
				local keep = false
				for _, t in ipairs(SPIN_TIERS) do
					if t == tier then
						keep = true
					end
				end
				local disp = if type(v.DisplayName) == "string" and v.DisplayName ~= "" then v.DisplayName else nil
				if keep and disp then
					rows[#rows + 1] = { key = key, name = disp, tier = tier }
				end
			end
		end
	end
	if #rows == 0 then
		for _, s in ipairs(SPIN_FALLBACK) do
			rows[#rows + 1] = { key = s.key, name = s.name, tier = s.tier }
		end
	end
	local out = { tiers = SPIN_TIERS, list = rows, byKey = {}, byUpper = {}, tierOf = {}, keysFor = {}, pctOf = {}, rawOf = {} }
	for _, t in ipairs(SPIN_TIERS) do
		out.keysFor[t] = {}
	end
	for _, s in ipairs(rows) do
		out.byKey[s.key] = s
		out.tierOf[s.key] = s.tier
		out.byUpper[s.key:upper()] = s.key
		out.byUpper[s.name:upper()] = s.key
		out.byUpper[s.name:upper():gsub("%s+STYLE$", "")] = s.key
		local n = out.keysFor[s.tier]
		n[#n + 1] = s.key
	end
	for _, t in ipairs(SPIN_TIERS) do
		local n = #out.keysFor[t]
		if out.tierOf[SPIN_BONUS] == t then
			n += 2
		end
		out.rawOf[t] = if n > 0 then (SPIN_TIER_PCT[t] or 0) / n else 0
		out.pctOf[t] = math.floor(out.rawOf[t] * 10000) / 10000
	end
	for _, s in ipairs(rows) do
		local p = out.pctOf[s.tier]
		if s.key == SPIN_BONUS then
			p = math.floor(out.rawOf[s.tier] * 3 * 10000) / 10000
		end
		s.pct = p
	end
	local rank = {}
	for i, t in ipairs(SPIN_TIERS) do
		rank[t] = i
	end
	table.sort(rows, function(x, y)
		if rank[x.tier] ~= rank[y.tier] then
			return rank[x.tier] < rank[y.tier]
		end
		return x.name < y.name
	end)
	return out
end
cfg.spinTable = buildSpinTable()

-- ข้อความใน dropdown style = "ชื่อโชว์ | ระดับ (โอกาสต่อครั้ง%)"
local function spinLabelOf(s)
	return s.name .. " | " .. s.tier .. " (" .. tostring(s.pct) .. "%)"
end
local spinOptions = {}
for _, s in ipairs(cfg.spinTable.list) do
	spinOptions[#spinOptions + 1] = spinLabelOf(s)
end

-- ---------------------------------------------------------------- เซฟค่าลง garnfarm/cfg.txt
-- ตารางเดียวกับที่ farm_ui.luau เขียน: บรรทัดละ key=value เฉพาะค่าที่ไม่ใช่ตาราง เรียงตามชื่อ key
local CFG_FILE = "garnfarm/cfg.txt"
local saving = true
local lastSaved = ""

local function cfgText()
	local out = {}
	for k, v in pairs(cfg) do
		if type(v) ~= "table" then
			out[#out + 1] = k .. "=" .. tostring(v)
		end
	end
	table.sort(out)
	return table.concat(out, "\n")
end

task.spawn(function()
	while saving do
		task.wait(2)
		if type(writefile) == "function" then
			local txt = cfgText()
			if txt ~= lastSaved then
				lastSaved = txt
				pcall(writefile, CFG_FILE, txt)
			end
		end
	end
end)

-- ---------------------------------------------------------------- ธีมและตัวช่วยวาด
local THEME = {
	bg = Color3.fromRGB(43, 3, 7), -- #2b0307 พื้นหลักของหน้าต่าง
	bgDeep = Color3.fromRGB(28, 2, 5), -- แถบหัวเมนู / ช่องยุบ
	panel = Color3.fromRGB(58, 8, 13), -- การ์ดแต่ละใบ
	panelHi = Color3.fromRGB(82, 15, 21), -- ตอนชี้หรือปุ่ม
	panelHover = Color3.fromRGB(104, 22, 30),
	line = Color3.fromRGB(112, 30, 38), -- เส้นขอบ
	accent = Color3.fromRGB(255, 179, 84), -- #ffb354 ส้มทอง ตัดกับแดงเข้ม
	accentDim = Color3.fromRGB(173, 104, 40),
	track = Color3.fromRGB(32, 4, 8),
	text = Color3.fromRGB(250, 236, 231),
	muted = Color3.fromRGB(205, 160, 156),
	shadow = Color3.fromRGB(0, 0, 0),
}
local FONT = Enum.Font.GothamMedium
local FONT_B = Enum.Font.GothamBold

-- easing ที่ใช้ทั้งไฟล์: เริ่มเร็วแล้วค่อยๆ หยุด (Quad + Out) ทุกตัว
local TWEEN_FAST = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_MID = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_SLOW = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local Flags = {}
local conns = {}
local unloaded = false
local activeDropdown = nil

local function track(conn)
	conns[#conns + 1] = conn
	return conn
end

local function tween(inst, info, props)
	local t = TweenService:Create(inst, info, props)
	t:Play()
	return t
end

local function new(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	if parent ~= nil then
		inst.Parent = parent
	end
	return inst
end

local function withCorner(inst, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
	return c
end

local function withStroke(inst, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.Transparency = transparency or 0
	s.Parent = inst
	return s
end

-- ---------------------------------------------------------------- หน้าต่างหลัก
local gui = Instance.new("ScreenGui")
gui.Name = "GarnFarmUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 900

local host = nil
pcall(function()
	if type(gethui) == "function" then
		host = gethui()
	end
end)
if not host then
	local ok, cg = pcall(function()
		return game:GetService("CoreGui")
	end)
	if ok and cg then
		host = cg
	end
end
if not host then
	host = pl:WaitForChild("PlayerGui")
end
-- เก็บกวาดหน้าต่างชื่อเดียวกันที่ค้างจากรอบก่อน (ถ้ามี)
pcall(function()
	local stale = host:FindFirstChild("GarnFarmUI")
	if stale then
		stale:Destroy()
	end
end)
gui.Parent = host

local vp = gui.AbsoluteSize
if vp.X < 100 or vp.Y < 100 then
	local cam = workspace.CurrentCamera
	vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
end

local WIN_W = math.clamp(vp.X - 48, 300, 560)
local WIN_H = math.clamp(vp.Y - 96, 240, 460)
local TITLE_H = 42
local TAB_H = 40

local shadow = new("Frame", {
	Name = "Shadow",
	BackgroundColor3 = THEME.shadow,
	BackgroundTransparency = 0.55,
	BorderSizePixel = 0,
	Size = UDim2.fromOffset(WIN_W, WIN_H),
}, gui)
withCorner(shadow, 16)

local win = new("Frame", {
	Name = "Window",
	BackgroundColor3 = THEME.bg,
	BorderSizePixel = 0,
	Size = UDim2.fromOffset(WIN_W, WIN_H),
	ClipsDescendants = true,
}, gui)
withCorner(win, 16)
local winStroke = withStroke(win, THEME.line, 1.5, 0)

local startX = math.max(0, math.floor((vp.X - WIN_W) / 2))
local startY = math.max(0, math.floor((vp.Y - WIN_H) / 2))
win.Position = UDim2.fromOffset(startX, startY)
shadow.Position = UDim2.fromOffset(startX + 3, startY + 5)

-- ลากหน้าต่างด้วยแถบหัว (เมาส์หรือนิ้ว) แล้วค่อยๆ เด้งกลับตอนปล่อย
local dragging = false
local dragStart = Vector2.new(0, 0)
local dragWinStart = Vector2.new(0, 0)
local DRAG_LIFT = 3

local function clampWinPos(x, y)
	local maxX = math.max(0, vp.X - WIN_W)
	local maxY = math.max(0, vp.Y - TITLE_H - 10)
	return math.clamp(x, 0, maxX), math.clamp(y, 0, maxY)
end

local titleBar = new("Frame", {
	Name = "TitleBar",
	BackgroundColor3 = THEME.bgDeep,
	BorderSizePixel = 0,
	Active = true,
	Size = UDim2.new(1, 0, 0, TITLE_H),
	Position = UDim2.fromOffset(0, 0),
}, win)
new("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -96, 1, 0),
	Font = FONT_B,
	TextSize = 16,
	TextColor3 = THEME.accent,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Text = "Garn Farm - " .. pl.Name,
}, titleBar)

-- ปุ่มย่อ/เปิด: ย่อเหลือแถบหัว หน้าต่างด้านในถูกตัดหายด้วย ClipsDescendants
local minBtn = new("TextButton", {
	Name = "Collapse",
	AutoButtonColor = false,
	BackgroundColor3 = THEME.panel,
	BorderSizePixel = 0,
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -10, 0.5, 0),
	Size = UDim2.fromOffset(64, 26),
	Font = FONT_B,
	TextSize = 13,
	TextColor3 = THEME.text,
	Text = "ย่อ",
}, titleBar)
withCorner(minBtn, 13)
local minStroke = withStroke(minBtn, THEME.line, 1, 0)

local collapsed = false
track(minBtn.MouseEnter:Connect(function()
	tween(minBtn, TWEEN_FAST, { BackgroundColor3 = THEME.panelHi })
	tween(minStroke, TWEEN_FAST, { Color = THEME.accentDim })
end))
track(minBtn.MouseLeave:Connect(function()
	tween(minBtn, TWEEN_FAST, { BackgroundColor3 = THEME.panel })
	tween(minStroke, TWEEN_FAST, { Color = THEME.line })
end))
track(minBtn.Activated:Connect(function()
	collapsed = not collapsed
	minBtn.Text = if collapsed then "เปิด" else "ย่อ"
	local targetH = if collapsed then TITLE_H else WIN_H
	tween(win, TWEEN_MID, { Size = UDim2.fromOffset(WIN_W, targetH) })
	tween(shadow, TWEEN_MID, { Size = UDim2.fromOffset(WIN_W, targetH) })
end))

track(titleBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = Vector2.new(input.Position.X, input.Position.Y)
		dragWinStart = Vector2.new(win.Position.X.Offset, win.Position.Y.Offset)
		tween(winStroke, TWEEN_FAST, { Color = THEME.accentDim, Thickness = 2 })
		tween(shadow, TWEEN_FAST, { BackgroundTransparency = 0.36 })
	end
end))
track(UserInputService.InputChanged:Connect(function(input)
	if not dragging then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		local x, y = clampWinPos(dragWinStart.X + (input.Position.X - dragStart.X), dragWinStart.Y + (input.Position.Y - dragStart.Y))
		win.Position = UDim2.fromOffset(x, y)
		shadow.Position = UDim2.fromOffset(x + 3 + DRAG_LIFT, y + 5 + DRAG_LIFT)
	end
end))
track(UserInputService.InputEnded:Connect(function(input)
	if not dragging then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
		tween(winStroke, TWEEN_MID, { Color = THEME.line, Thickness = 1.5 })
		tween(shadow, TWEEN_MID, { BackgroundTransparency = 0.55 })
		shadow.Position = UDim2.fromOffset(win.Position.X.Offset + 3, win.Position.Y.Offset + 5)
	end
end))

-- ---------------------------------------------------------------- แท็บ
local tabBar = new("Frame", {
	Name = "TabBar",
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, TITLE_H),
	Size = UDim2.new(1, 0, 0, TAB_H),
}, win)
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	HorizontalAlignment = Enum.HorizontalAlignment.Left,
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, tabBar)
new("UIPadding", {
	PaddingLeft = UDim.new(0, 12),
	PaddingRight = UDim.new(0, 12),
	PaddingTop = UDim.new(0, 6),
	PaddingBottom = UDim.new(0, 6),
}, tabBar)

local pageWrap = new("Frame", {
	Name = "Pages",
	BackgroundTransparency = 1,
	ClipsDescendants = true,
	Position = UDim2.fromOffset(0, TITLE_H + TAB_H),
	Size = UDim2.new(1, 0, 1, -(TITLE_H + TAB_H)),
}, win)

local tabs = {}
local activeTab = nil
local showTab -- ประกาศตัวจริงข้างล่าง (addTab เรียกใช้ผ่านตัวแปรนี้)

local function newPage()
	local page = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, 0),
		Position = UDim2.fromOffset(0, 0),
		Visible = false,
		ZIndex = 1,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollingEnabled = true,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = THEME.accentDim,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
	}, pageWrap)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
	}, page)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 6),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 14),
	}, page)
	return page
end

local function addTab(name, order)
	local page = newPage()
	local btn = new("TextButton", {
		Name = "Tab_" .. name,
		AutoButtonColor = false,
		BackgroundColor3 = THEME.panel,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 0, 0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Font = FONT_B,
		TextSize = 13,
		TextColor3 = THEME.text,
		Text = name,
	}, tabBar)
	withCorner(btn, 14)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 11),
		PaddingRight = UDim.new(0, 11),
	}, btn)
	local tab = { name = name, btn = btn, page = page, order = order }
	tabs[#tabs + 1] = tab
	track(btn.Activated:Connect(function()
		showTab(tab, true)
	end))
	track(btn.MouseEnter:Connect(function()
		if activeTab ~= tab then
			tween(btn, TWEEN_FAST, { BackgroundColor3 = THEME.panelHi })
		end
	end))
	track(btn.MouseLeave:Connect(function()
		if activeTab ~= tab then
			tween(btn, TWEEN_FAST, { BackgroundColor3 = THEME.panel })
		end
	end))
	return page
end

-- ม่านสีพื้นสำหรับตอนเปลี่ยนแท็บ: สว่างค้างแล้วค่อยๆ จางหาย (ไม่ต้องใช้ CanvasGroup)
local veil = new("Frame", {
	Name = "Veil",
	BackgroundColor3 = THEME.bg,
	BorderSizePixel = 0,
	BackgroundTransparency = 1,
	Visible = false,
	Active = false,
	Size = UDim2.new(1, 0, 1, 0),
	ZIndex = 20,
}, pageWrap)

function showTab(tab, animate)
	if not tab or activeTab == tab then
		return
	end
	local old = activeTab
	local dir = 1
	if old and tab.order < old.order then
		dir = -1
	end
	activeTab = tab
	for _, t in ipairs(tabs) do
		local on = t == tab
		tween(t.btn, TWEEN_FAST, { BackgroundColor3 = if on then THEME.accent else THEME.panel })
		tween(t.btn, TWEEN_FAST, { TextColor3 = if on then THEME.bgDeep else THEME.text })
	end
	if old then
		old.page.Visible = false
	end
	if activeDropdown then
		activeDropdown._close()
	end
	tab.page.Visible = true
	if animate then
		tab.page.Position = UDim2.fromOffset(22 * dir, 0)
		tween(tab.page, TWEEN_MID, { Position = UDim2.fromOffset(0, 0) })
		veil.Visible = true
		veil.BackgroundTransparency = 0.78
		local tv = tween(veil, TWEEN_SLOW, { BackgroundTransparency = 1 })
		tv.Completed:Once(function()
			if veil.BackgroundTransparency > 0.98 then
				veil.Visible = false
			end
		end)
	else
		tab.page.Position = UDim2.fromOffset(0, 0)
	end
end

-- ---------------------------------------------------------------- ข้อความแจ้งเตือนลอย (toast)
local toast = new("Frame", {
	Name = "Toast",
	BackgroundColor3 = THEME.panelHi,
	BorderSizePixel = 0,
	Visible = false,
	AnchorPoint = Vector2.new(0.5, 1),
	Size = UDim2.new(0, WIN_W - 24, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
}, gui)
withCorner(toast, 12)
local toastStroke = withStroke(toast, THEME.accent, 1.2, 1)
new("UIPadding", {
	PaddingTop = UDim.new(0, 9),
	PaddingBottom = UDim.new(0, 9),
	PaddingLeft = UDim.new(0, 12),
	PaddingRight = UDim.new(0, 12),
}, toast)
local toastLbl = new("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Font = FONT,
	TextSize = 13,
	TextColor3 = THEME.text,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTransparency = 1,
	Text = "",
}, toast)

local toastToken = 0

local function toastBottom()
	return win.Position.Y.Offset + win.Size.Y.Offset
end

local function showToast(text, hold)
	toastToken += 1
	local myToken = toastToken
	local cx = win.Position.X.Offset + WIN_W / 2
	local bottom = toastBottom()
	toastLbl.Text = tostring(text)
	toast.Visible = true
	toast.BackgroundTransparency = 1
	toastLbl.TextTransparency = 1
	toastStroke.Transparency = 1
	toast.Position = UDim2.fromOffset(cx, bottom - 4)
	tween(toast, TWEEN_MID, { BackgroundTransparency = 0.05, Position = UDim2.fromOffset(cx, bottom - 14) })
	tween(toastLbl, TWEEN_MID, { TextTransparency = 0 })
	tween(toastStroke, TWEEN_MID, { Transparency = 0 })
	task.delay(hold or 2.8, function()
		if myToken ~= toastToken or unloaded then
			return
		end
		local c2 = win.Position.X.Offset + WIN_W / 2
		local b2 = toastBottom()
		tween(toast, TWEEN_SLOW, { BackgroundTransparency = 1, Position = UDim2.fromOffset(c2, b2 - 4) })
		tween(toastLbl, TWEEN_SLOW, { TextTransparency = 1 })
		tween(toastStroke, TWEEN_SLOW, { Transparency = 1 })
		task.delay(0.28, function()
			if myToken == toastToken and not unloaded then
				toast.Visible = false
			end
		end)
	end)
end

-- ---------------------------------------------------------------- ตัวสร้างแถวควบคุม
local pageOrders = setmetatable({}, { __mode = "k" })
local function nextOrder(page)
	local o = (pageOrders[page] or 0) + 1
	pageOrders[page] = o
	return o
end

local function rowCard(parent, order)
	local card = new("Frame", {
		Name = "Row",
		BackgroundColor3 = THEME.panel,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}, parent)
	withCorner(card, 10)
	withStroke(card, THEME.line, 1, 0.45)
	new("UIPadding", {
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 9),
		PaddingLeft = UDim.new(0, 11),
		PaddingRight = UDim.new(0, 11),
	}, card)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 5),
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
	}, card)
	return card
end

local function topRow(parent, order)
	return new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order or 1,
	}, parent)
end

local function nameLabel(parent, text, rightShrink, order)
	return new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(rightShrink or 0), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = FONT,
		TextSize = 15,
		TextColor3 = THEME.text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = order or 1,
		Text = text,
	}, parent)
end

local function descLabel(parent, text, order)
	return new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = THEME.muted,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = order or 2,
		Text = text,
	}, parent)
end

local function addSection(page, text)
	local row = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = nextOrder(page),
	}, page)
	local bar = new("Frame", {
		BackgroundColor3 = THEME.accent,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(4, 16),
		Position = UDim2.fromOffset(0, 4),
	}, row)
	withCorner(bar, 2)
	new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -12, 1, 0),
		Font = FONT_B,
		TextSize = 14,
		TextColor3 = THEME.accent,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
	}, row)
	return row
end

-- ตัวเลขสั้นๆ ไม่มีศูนย์ห้อยท้าย (5, 5.5, 0.3) ใช้โชว์ในช่องตัวเลข
local function fmtNumber(v)
	local r = math.floor(v * 10000 + 0.5) / 10000
	if r == math.floor(r) then
		return string.format("%d", r)
	end
	local s = string.format("%.4f", r):gsub("0+$", "")
	return (s:gsub("%.$", ""))
end

-- ---------------------------------------------------------------- toggle
local function addToggle(page, spec)
	local key = spec.key
	local flag = spec.flag
	local read = spec.read or function()
		return cfg[key]
	end
	local write = spec.write or function(v)
		cfg[key] = v
	end
	local on = read() == true
	write(on)

	local card = rowCard(page, nextOrder(page))
	local head = topRow(card, 1)
	nameLabel(head, spec.label, 64, 1)

	local trackBtn = new("TextButton", {
		Name = "Toggle",
		AutoButtonColor = false,
		BackgroundColor3 = if on then THEME.accent else THEME.track,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 1),
		Size = UDim2.fromOffset(52, 28),
		Text = "",
	}, head)
	withCorner(trackBtn, 14)
	local trackStroke = withStroke(trackBtn, if on then THEME.accent else THEME.line, 1.2, 0)
	local knob = new("Frame", {
		Name = "Knob",
		BackgroundColor3 = if on then THEME.bgDeep else THEME.text,
		BorderSizePixel = 0,
		Active = false,
		Size = UDim2.fromOffset(22, 22),
		Position = UDim2.fromOffset(if on then 27 else 3, 3),
	}, trackBtn)
	withCorner(knob, 11)

	if spec.desc then
		descLabel(card, spec.desc, 2)
	end

	local function apply(val, animate)
		on = val == true
		write(on)
		local pos = UDim2.fromOffset(if on then 27 else 3, 3)
		local bgTrack = if on then THEME.accent else THEME.track
		local colStroke = if on then THEME.accent else THEME.line
		local bgKnob = if on then THEME.bgDeep else THEME.text
		if animate then
			tween(trackBtn, TWEEN_FAST, { BackgroundColor3 = bgTrack })
			tween(trackStroke, TWEEN_FAST, { Color = colStroke })
			tween(knob, TWEEN_FAST, { Position = pos, BackgroundColor3 = bgKnob })
		else
			trackBtn.BackgroundColor3 = bgTrack
			trackStroke.Color = colStroke
			knob.Position = pos
			knob.BackgroundColor3 = bgKnob
		end
		return on
	end

	track(trackBtn.MouseEnter:Connect(function()
		tween(trackStroke, TWEEN_FAST, { Color = if on then THEME.accent else THEME.accentDim })
	end))
	track(trackBtn.MouseLeave:Connect(function()
		tween(trackStroke, TWEEN_FAST, { Color = if on then THEME.accent else THEME.line })
	end))
	track(trackBtn.Activated:Connect(function()
		apply(not on, true)
	end))

	Flags[flag] = {
		flag = flag,
		Get = function()
			return read() == true
		end,
		Set = function(self, value)
			apply(value == true, true)
		end,
	}
end

-- ---------------------------------------------------------------- slider + ช่องพิมพ์ตัวเลข
local function addSlider(page, spec)
	local key = spec.key
	local flag = spec.flag
	local minV, maxV, stepV = spec.min, spec.max, spec.step
	local suffix = spec.suffix or ""

	-- รับค่าอะไรมาก็ได้ (ติดลบ เกินขอบ ทศนิยมยาว) -> ดึงเข้ากลุ่มค่าและปัดตามระยะก้าว
	local function snapAndClamp(raw)
		if raw ~= raw then
			raw = minV
		end
		if raw == math.huge then
			raw = maxV
		elseif raw == -math.huge then
			raw = minV
		end
		local v = math.clamp(raw, minV, maxV)
		local maxIdx = math.floor((maxV - minV) / stepV + 0.5 + 1e-9)
		local idx = math.floor((v - minV) / stepV + 0.5 + 1e-9)
		if idx < 0 then
			idx = 0
		elseif idx > maxIdx then
			idx = maxIdx
		end
		local out = minV + idx * stepV
		out = math.floor(out * 10000 + 0.5) / 10000
		if out > maxV then
			out = maxV
		elseif out < minV then
			out = minV
		end
		return out
	end

	local value = snapAndClamp(tonumber(cfg[key]) or DEFAULTS[key] or minV)
	cfg[key] = value

	local card = rowCard(page, nextOrder(page))
	local head = topRow(card, 1)
	nameLabel(head, spec.label, 100, 1)

	-- ช่องตัวเลขตอนไม่พิมพ์: ปุ่มโชว์ค่า แตะแล้วสลับเป็นช่องพิมพ์ (ปุ่มจะไม่ทำงานถ้านิ้วลากเลื่อนหน้า)
	local pill = new("TextButton", {
		Name = "Value",
		AutoButtonColor = false,
		BackgroundColor3 = THEME.panelHi,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 0, 0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = FONT_B,
		TextSize = 13,
		TextColor3 = THEME.accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = fmtNumber(value) .. suffix,
	}, head)
	withCorner(pill, 13)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 9),
		PaddingRight = UDim.new(0, 9),
	}, pill)
	local pillStroke = withStroke(pill, THEME.line, 1, 0)

	-- ช่องพิมพ์จริง: โผล่เฉพาะตอนแตะช่องตัวเลข (พิมพ์เกินขอบ = ถูกดึงกลับมาอยู่ในขอบ ไม่ปฏิเสธ)
	local editBox = new("TextBox", {
		Name = "ValueEdit",
		BackgroundColor3 = THEME.accent,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 0, 0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = FONT_B,
		TextSize = 13,
		TextColor3 = THEME.bgDeep,
		TextXAlignment = Enum.TextXAlignment.Center,
		ClearTextOnFocus = false,
		MultiLine = false,
		Visible = false,
		Text = "",
	}, head)
	withCorner(editBox, 13)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 9),
		PaddingRight = UDim.new(0, 9),
	}, editBox)
	withStroke(editBox, THEME.accent, 1, 0)

	if spec.desc then
		descLabel(card, spec.desc, 2)
	end

	-- แถบเลื่อน: hit เป็นปุ่มรับการแตะ/ลาก ส่วน rail/fill/knob วางทับแต่ไม่รับ input (Active=false)
	local sliderHold = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 3,
	}, card)
	local hit = new("TextButton", {
		Name = "TrackHit",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		Text = "",
	}, sliderHold)
	local rail = new("Frame", {
		Name = "Rail",
		BackgroundColor3 = THEME.track,
		BorderSizePixel = 0,
		Active = false,
		Size = UDim2.new(1, -16, 0, 8),
		Position = UDim2.new(0, 8, 0.5, -4),
	}, sliderHold)
	withCorner(rail, 4)
	withStroke(rail, THEME.line, 1, 0.3)
	local fill = new("Frame", {
		Name = "Fill",
		BackgroundColor3 = THEME.accent,
		BorderSizePixel = 0,
		Active = false,
		Size = UDim2.new(0, 0, 1, 0),
	}, rail)
	withCorner(fill, 4)
	local knob = new("Frame", {
		Name = "Knob",
		BackgroundColor3 = THEME.text,
		BorderSizePixel = 0,
		Active = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(18, 18),
	}, rail)
	withCorner(knob, 9)
	withStroke(knob, THEME.accent, 2, 0)

	local editing = false

	local function refreshVisual()
		local frac = if maxV > minV then (value - minV) / (maxV - minV) else 0
		fill.Size = UDim2.new(frac, 0, 1, 0)
		knob.Position = UDim2.new(frac, 0, 0.5, 0)
		pill.Text = fmtNumber(value) .. suffix
	end

	local function setValue(raw)
		value = snapAndClamp(raw)
		cfg[key] = value
		refreshVisual()
		return value
	end

	local function beginEdit()
		if editing then
			return
		end
		editing = true
		pill.Visible = false
		editBox.Text = fmtNumber(value)
		editBox.Visible = true
		editBox:CaptureFocus()
	end

	local function finishEdit(text)
		local num = nil
		if type(text) == "string" then
			local raw = text:match("[%-]?%d+[%.,]?%d*")
			if raw then
				num = tonumber((raw:gsub(",", ".")))
			end
		end
		editing = false
		editBox.Visible = false
		pill.Visible = true
		if num then
			local typed = num
			local v = setValue(typed)
			if typed < minV - 1e-9 or typed > maxV + 1e-9 then
				showToast("ตัวเลขที่พิมพ์อยู่นอกช่วง " .. fmtNumber(minV) .. "-" .. fmtNumber(maxV) .. " ปรับเป็น " .. fmtNumber(v) .. suffix .. " ให้แล้ว")
			end
		else
			refreshVisual()
		end
	end

	refreshVisual()

	track(pill.Activated:Connect(function()
		beginEdit()
	end))
	track(pill.MouseEnter:Connect(function()
		tween(pillStroke, TWEEN_FAST, { Color = THEME.accentDim })
	end))
	track(pill.MouseLeave:Connect(function()
		tween(pillStroke, TWEEN_FAST, { Color = THEME.line })
	end))
	track(editBox.FocusLost:Connect(function()
		if editing then
			finishEdit(editBox.Text)
		end
	end))

	-- ลาก/แตะบนแถบ: ตำแหน่งนิ้วเทียบกับความกว้าง rail -> สัดส่วน 0..1 -> ค่า
	-- ระหว่างลากจะปิดการเลื่อนหน้าชั่วคราว กันหน้าเลื่อนตามนิ้วบนมือถือ
	local dragging = false

	local function fracFromX(px)
		local rw = rail.AbsoluteSize.X
		if rw <= 0 then
			return 0
		end
		return math.clamp((px - rail.AbsolutePosition.X) / rw, 0, 1)
	end

	local function stopDrag()
		if not dragging then
			return
		end
		dragging = false
		page.ScrollingEnabled = true
		tween(knob, TWEEN_FAST, { Size = UDim2.fromOffset(18, 18) })
		tween(fill, TWEEN_FAST, { BackgroundColor3 = THEME.accent })
	end

	track(UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			setValue(minV + fracFromX(input.Position.X) * (maxV - minV))
		end
	end))
	track(UserInputService.InputEnded:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			stopDrag()
		end
	end))
	track(hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			page.ScrollingEnabled = false
			setValue(minV + fracFromX(input.Position.X) * (maxV - minV))
			tween(knob, TWEEN_FAST, { Size = UDim2.fromOffset(22, 22) })
			tween(fill, TWEEN_FAST, { BackgroundColor3 = THEME.text })
		end
	end))

	Flags[flag] = {
		flag = flag,
		Get = function()
			return value
		end,
		Set = function(self, raw)
			local wasEditing = editing
			editing = false
			local v = setValue(tonumber(raw) or value)
			if wasEditing then
				pcall(function()
					editBox:ReleaseFocus()
				end)
				editBox.Visible = false
				pill.Visible = true
				refreshVisual()
			end
			return v
		end,
	}
end

-- ---------------------------------------------------------------- dropdown (ช่องเลือก)
local LIST_MAX = math.clamp(math.floor(vp.Y * 0.35), 88, 176)

local function addDropdown(page, spec)
	local key = spec.key
	local flag = spec.flag
	local items = spec.items or {}
	local itemsSig = ""
	local itemBtns = {}
	local isOpen = false

	local card = rowCard(page, nextOrder(page))
	local head = topRow(card, 1)
	nameLabel(head, spec.label, 0, 1)
	if spec.desc then
		descLabel(card, spec.desc, 2)
	end

	local headBtn = new("TextButton", {
		Name = "Dropdown",
		AutoButtonColor = false,
		BackgroundColor3 = THEME.panel,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 34),
		LayoutOrder = 3,
		Text = "",
	}, card)
	withCorner(headBtn, 10)
	local headStroke = withStroke(headBtn, THEME.line, 1, 0)
	local headLbl = new("TextLabel", {
		Name = "Value",
		BackgroundTransparency = 1,
		Active = false,
		Position = UDim2.fromOffset(11, 0),
		Size = UDim2.new(1, -42, 1, 0),
		Font = FONT,
		TextSize = 14,
		TextColor3 = THEME.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
	}, headBtn)
	local chev = new("TextLabel", {
		Name = "Chevron",
		BackgroundTransparency = 1,
		Active = false,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		Font = FONT_B,
		TextSize = 13,
		TextColor3 = THEME.accent,
		Text = "v",
	}, headBtn)

	-- รายการตัวเลือก: หุบไว้ก่อน (Visible=false สูง 0) แล้วกางด้วยการ tween ความสูง
	local list = new("Frame", {
		Name = "List",
		BackgroundColor3 = THEME.bgDeep,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		ClipsDescendants = true,
		Visible = false,
		LayoutOrder = 4,
	}, card)
	withCorner(list, 9)
	withStroke(list, THEME.line, 1, 0.2)
	local scroll = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollingEnabled = true,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = THEME.accentDim,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
	}, list)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 3),
	}, scroll)

	local api = {}

	local function findItem(v)
		for _, it in ipairs(items) do
			if it.value == v then
				return it
			end
		end
		return nil
	end

	local function currentValue()
		if spec.normalize then
			return spec.normalize(cfg[key])
		end
		return cfg[key]
	end

	local function labelForValue(v)
		local it = findItem(v)
		if it then
			return it.label
		end
		if spec.fallbackLabel then
			return spec.fallbackLabel(v)
		end
		return tostring(v)
	end

	local function refreshHead()
		headLbl.Text = labelForValue(currentValue())
	end

	local function selectedIndex()
		local cv = currentValue()
		for i, it in ipairs(items) do
			if it.value == cv then
				return i
			end
		end
		return nil
	end

	local function sigOf(list2)
		local parts = {}
		for _, it in ipairs(list2) do
			parts[#parts + 1] = tostring(it.value) .. "\1" .. it.label
		end
		return table.concat(parts, "\2")
	end

	local function wantedHeight()
		local n = #items
		local total = n * 30 + math.max(0, n - 1) * 3 + 8
		return math.min(total, LIST_MAX)
	end

	local pick -- ประกาศตัวจริงหลัง buildItemButtons

	local function restyleItems()
		local sel = selectedIndex()
		for i, btn in ipairs(itemBtns) do
			if i == sel then
				btn.BackgroundColor3 = THEME.accent
				btn.TextColor3 = THEME.bgDeep
			else
				btn.BackgroundColor3 = THEME.panel
				btn.TextColor3 = THEME.text
			end
		end
	end

	local function closeList(animate)
		if not isOpen then
			return
		end
		isOpen = false
		if activeDropdown == api then
			activeDropdown = nil
		end
		chev.Text = "v"
		tween(headStroke, TWEEN_FAST, { Color = THEME.line })
		tween(headBtn, TWEEN_FAST, { BackgroundColor3 = THEME.panel })
		if animate then
			local t = tween(list, TWEEN_MID, { Size = UDim2.new(1, 0, 0, 0) })
			t.Completed:Once(function()
				if not isOpen then
					list.Visible = false
				end
			end)
		else
			list.Visible = false
			list.Size = UDim2.new(1, 0, 0, 0)
		end
	end

	local function buildItemButtons()
		local sig = sigOf(items)
		if sig == itemsSig then
			return
		end
		itemsSig = sig
		for _, b in ipairs(itemBtns) do
			b:Destroy()
		end
		table.clear(itemBtns)
		for idx, it in ipairs(items) do
			local btn = new("TextButton", {
				Name = "Item" .. idx,
				AutoButtonColor = false,
				BackgroundColor3 = THEME.panel,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 30),
				LayoutOrder = idx,
				Font = FONT,
				TextSize = 14,
				TextColor3 = THEME.text,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = it.label,
			}, scroll)
			withCorner(btn, 7)
			new("UIPadding", {
				PaddingLeft = UDim.new(0, 9),
				PaddingRight = UDim.new(0, 9),
			}, btn)
			itemBtns[idx] = btn
			btn.MouseEnter:Connect(function()
				if selectedIndex() ~= idx then
					tween(btn, TWEEN_FAST, { BackgroundColor3 = THEME.panelHi })
				end
			end)
			btn.MouseLeave:Connect(function()
				if selectedIndex() ~= idx then
					tween(btn, TWEEN_FAST, { BackgroundColor3 = THEME.panel })
				end
			end)
			btn.Activated:Connect(function()
				pick(it)
			end)
		end
		restyleItems()
	end

	local function openList()
		if isOpen then
			return
		end
		if activeDropdown and activeDropdown ~= api then
			activeDropdown._close()
		end
		isOpen = true
		activeDropdown = api
		buildItemButtons()
		restyleItems()
		chev.Text = "^"
		headBtn.BackgroundColor3 = THEME.panelHi
		tween(headStroke, TWEEN_FAST, { Color = THEME.accent })
		list.Visible = true
		list.Size = UDim2.new(1, 0, 0, 0)
		scroll.CanvasPosition = Vector2.new(0, 0)
		tween(list, TWEEN_MID, { Size = UDim2.new(1, 0, 0, wantedHeight()) })
	end

	function pick(it)
		cfg[key] = it.value
		refreshHead()
		restyleItems()
		closeList(true)
	end

	api = {
		flag = flag,
		_open = openList,
		_close = function()
			closeList(true)
		end,
		Get = function()
			return cfg[key]
		end,
		Set = function(self, v)
			local it = findItem(v)
			if it then
				cfg[key] = it.value
				refreshHead()
				restyleItems()
			end
		end,
		SetItems = function(self, newItems)
			items = newItems or {}
			local sig = sigOf(items)
			if sig ~= itemsSig then
				for _, b in ipairs(itemBtns) do
					b:Destroy()
				end
				table.clear(itemBtns)
				itemsSig = ""
				if isOpen then
					buildItemButtons()
					tween(list, TWEEN_MID, { Size = UDim2.new(1, 0, 0, wantedHeight()) })
				end
			end
			refreshHead()
			restyleItems()
		end,
	}

	track(headBtn.Activated:Connect(function()
		if isOpen then
			closeList(true)
		else
			openList()
		end
	end))
	track(headBtn.MouseEnter:Connect(function()
		if not isOpen then
			tween(headBtn, TWEEN_FAST, { BackgroundColor3 = THEME.panelHi })
		end
	end))
	track(headBtn.MouseLeave:Connect(function()
		if not isOpen then
			tween(headBtn, TWEEN_FAST, { BackgroundColor3 = THEME.panel })
		end
	end))

	Flags[flag] = api
	refreshHead()
	return api
end

-- ---------------------------------------------------------------- ปุ่มกดทั่วไป
local function addButton(page, spec)
	local btn = new("TextButton", {
		Name = "Button",
		AutoButtonColor = false,
		BackgroundColor3 = THEME.panelHi,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = nextOrder(page),
		Font = FONT_B,
		TextSize = 14,
		TextColor3 = THEME.accent,
		TextWrapped = true,
		RichText = spec.rich == true,
		Text = spec.label,
	}, page)
	withCorner(btn, 10)
	new("UIPadding", {
		PaddingTop = UDim.new(0, 9),
		PaddingBottom = UDim.new(0, 9),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	}, btn)
	local st = withStroke(btn, THEME.line, 1, 0)
	track(btn.MouseEnter:Connect(function()
		tween(btn, TWEEN_FAST, { BackgroundColor3 = THEME.panelHover })
		tween(st, TWEEN_FAST, { Color = THEME.accentDim })
	end))
	track(btn.MouseLeave:Connect(function()
		tween(btn, TWEEN_FAST, { BackgroundColor3 = THEME.panelHi })
		tween(st, TWEEN_FAST, { Color = THEME.line })
	end))
	track(btn.Activated:Connect(function()
		if spec.onClick then
			spec.onClick()
		end
	end))
	return btn
end

-- ================================================================ แท็บ 1: ฟาร์ม
local farmPage = addTab("ฟาร์ม", 1)

addSection(farmPage, "เริ่มฟาร์ม")
addToggle(farmPage, {
	key = "farmOn",
	flag = "FarmOn",
	label = "เริ่มฟาร์ม",
	desc = "เปิด = เดินขึ้นเวทีชกเรื่อยๆ | ปิด = หยุดทันทีแล้วคืนการควบคุมให้ตัวละคร",
})
addToggle(farmPage, {
	key = "requeue",
	flag = "Requeue",
	label = "ชกแมทใหม่อัตโนมัติ",
	desc = "ปิด = ชกแค่แมทเดียวจบ แล้วรอสั่งเริ่มใหม่",
})

addSection(farmPage, "ตั้งค่าแมท (มีผลตอนเริ่มแมทถัดไป)")

local winnerDd = addDropdown(farmPage, {
	key = "winner",
	flag = "Winner",
	label = "ผู้ชนะ",
	desc = "ตั้งเหมือนกันทั้ง 2 เครื่อง | none = ไม่ตั้งใครชนะ ชกกันจริงจนจบแมท | ใช้ตอนปิด ชกกับคนอื่นในเซิฟ (โหมด 2 บัญชี)",
	items = { { label = "none", value = "none" } },
})

local refreshPlayers -- ประกาศตัวจริงข้างล่าง (ปุ่มรีลิสต์เรียกใช้)

addButton(farmPage, {
	label = "รีลิสต์ผู้เล่นในแมพ\n" .. '<font color="#cda09c" size="12">กดถ้ารายชื่อใน dropdown ผู้ชนะไม่ครบ</font>',
	rich = true,
	onClick = function()
		refreshPlayers(true)
	end,
})

addToggle(farmPage, {
	key = "solo",
	flag = "Solo",
	label = "ชกกับคนอื่นในเซิฟ (ไม่ต้องจับคู่)",
	desc = "เปิด = ชกกับคนที่ขึ้นเวทีจริง จนเกมจบ | ปิด = โหมดจับคู่ 2 บัญชี (ผู้ชนะ/Knockdown มีผล)",
})
addToggle(farmPage, {
	key = "retreatOn",
	flag = "RetreatOn",
	label = "หมดแรงแล้วถอยพัก",
	desc = "พลังต่ำกว่า 35 แล้วโดนรัว จะถอยออกไปพักก่อนเดินกลับมาชก",
})
addSlider(farmPage, {
	key = "loserKd",
	flag = "LoserKd",
	label = "Knockdown ที่ฝ่ายแพ้ต้องทำ",
	desc = "ฝ่ายแพ้ต้องต่อยให้ลงเท่านี้ก่อน สกอร์จะจบ 3-ค่านี้ | ใช้ตอนปิด ชกกับคนอื่นในเซิฟ",
	min = 0,
	max = 2,
	step = 1,
})
addToggle(farmPage, {
	key = "humanOn",
	flag = "HumanOn",
	label = "ทำจังหวะแบบคน",
	desc = "เปิด = จังหวะสุ่มเหมือนคนเล่น | ปิด = ชกตามค่าหนาระหว่างหมัดเป๊ะๆ",
})
addToggle(farmPage, {
	key = "fastOn",
	flag = "FastOn",
	label = "โหมดนัว จบแมทไวสุด",
	desc = "เปิด = ไม่ถ่วงจังหวะ ไล่ชกจริงทั้งคู่ (สไลเดอร์ หมัด/วินาทีเฉลี่ย ไม่มีผล)",
})
addToggle(farmPage, {
	key = "lockOn",
	flag = "LockOn",
	label = "ผู้ชนะชนะ 100%",
	desc = "ใช้ตอนตั้งผู้ชนะไว้จริง ฝ่ายแพ้จะหยุดชกหลังทำ Knockdown ครบ 2",
})
addToggle(farmPage, {
	key = "loserHeavy",
	flag = "LoserHeavy",
	label = "ฝ่ายแพ้ต่อยหนักจนครบโควตา",
	desc = "เปิด = ฝ่ายแพ้ใช้หมัดหนัก ทำ Knockdown ครบโควตาเร็วขึ้น",
})
addSlider(farmPage, {
	key = "easeMul",
	flag = "EaseMul",
	label = "ตัวคูณจังหวะช้าตอนประคอง",
	desc = "ยิ่งมาก สกอร์ยิ่งขยับช้า แมทยิ่งยาว | 1 = ไม่ช้าเลย | ใช้ตอนปิด ชกกับคนอื่นในเซิฟ",
	min = 1,
	max = 14,
	step = 1,
})
addSlider(farmPage, {
	key = "punchRange",
	flag = "PunchRange",
	label = "ระยะชก",
	desc = "ระยะห่างที่ยอมส่งหมัด (หน่วย studs)",
	min = 3,
	max = 10,
	step = 0.5,
	suffix = " studs",
})
addSlider(farmPage, {
	key = "fireGap",
	flag = "FireGap",
	label = "หนาระหว่างหมัด",
	desc = "น้อย = หมัดถี่ แต่ถ้าเน็ตหนืดจะส่งไม่ทัน",
	min = 0.03,
	max = 0.5,
	step = 0.01,
	suffix = " วิ",
})
addSlider(farmPage, {
	key = "punchRate",
	flag = "PunchRate",
	label = "หมัด/วินาทีเฉลี่ย",
	desc = "ความถี่เฉลี่ยทั้งแมท (คนจริงราว 0.7) | ไม่มีผลตอนเปิดโหมดนัว",
	min = 0.5,
	max = 1,
	step = 0.05,
	suffix = " หมัด/วิ",
})
addSlider(farmPage, {
	key = "ringId",
	flag = "RingId",
	label = "เลขเวที",
	desc = "ใช้ตอนปิด เดินไปเวทีที่ใกล้ที่สุด",
	min = 1,
	max = 4,
	step = 1,
})
addToggle(farmPage, {
	key = "ringNearest",
	flag = "RingNearest",
	label = "เดินไปเวทีที่ใกล้ที่สุด",
	desc = "เปิด = เลือกเวทีใกล้ตัวจริงทุกครั้ง (ข้ามเลขเวที) | ปิด = ใช้เลขเวทีที่ตั้งไว้",
})
addToggle(farmPage, {
	key = "hopOn",
	flag = "HopOn",
	label = "เซิร์ฟไม่มีคนชก ให้ข้ามเซิร์ฟเอง",
	desc = "เปิด = หาแมทไม่เจอหลายรอบติด จะย้ายเซิร์ฟเอง | ใช้ได้เฉพาะโหมดชกกับคนอื่นในเซิฟ",
})
addSlider(farmPage, {
	key = "hopAfter",
	flag = "HopAfter",
	label = "จำนวนรอบก่อนข้ามเซิร์ฟ",
	desc = "หาแมทไม่เจอกี่รอบติดต่อกัน แล้วค่อยข้ามเซิร์ฟ",
	min = 1,
	max = 6,
	step = 1,
	suffix = " รอบ",
})

addSection(farmPage, "ระหว่างชก (ปรับแล้วเริ่มใช้ตั้งแต่แมทถัดไป)")
addToggle(farmPage, {
	key = "m1",
	flag = "M1",
	label = "M1 รัว",
	desc = "เปิด = ต่อยหมัดเบาถี่ๆ ตลอด | ปิด = สลับหนักเบา",
})
addToggle(farmPage, {
	key = "guardOn",
	flag = "GuardOn",
	label = "ยกการ์ดกันหมัด",
	desc = "ยกการ์ดตอนอีกฝ่ายเหวี่ยงหมัด ปล่อยก่อนชกทุกครั้ง",
})
addToggle(farmPage, {
	key = "noTurtleOn",
	flag = "NoTurtleOn",
	label = "ไม่ค้างการ์ดหลังโดนหมัด",
	desc = "เปิด = กันเฉพาะตอนหมัดจะถึงจริง ชกกลับได้ทันที",
})
addToggle(farmPage, {
	key = "dashOn",
	flag = "DashOn",
	label = "dash หลบหมัด + สวนทันที",
	desc = "หลบตามจังหวะที่เกมเปิดให้ แล้วสวนหมัดทันที",
})
addToggle(farmPage, {
	key = "pdHeavyOn",
	flag = "PdHeavyOn",
	label = "หมัดหนักฟรีหลังหลบเนียน",
	desc = "เปิด = หลบเนียนแล้วสวนด้วยหมัดหนักทันที",
})
addToggle(farmPage, {
	key = "counterOn",
	flag = "CounterOn",
	label = "counter สวนหมัด",
	desc = "ส่งหมัดทันทีที่หน้าต่างสวนของอีกฝ่ายเปิด",
})
addToggle(farmPage, {
	key = "feintOn",
	flag = "FeintOn",
	label = "feint หมัดหลอก",
	desc = "เปิดชุดด้วยหมัดเบา แล้วตามด้วยหมัดหนักตอนหน้าต่างหลอกเปิด",
})
addToggle(farmPage, {
	key = "guardBreakOn",
	flag = "GuardBreakOn",
	label = "ตีเบาลดการ์ดก่อนต่อยหนัก",
	desc = "เปิด = ต่อยเบาลดการ์ดให้ครบจำนวนก่อน แล้วค่อยออกหมัดหนัก",
})
addSlider(farmPage, {
	key = "guardLights",
	flag = "GuardLights",
	label = "เบาที่ลงก่อนสอยหนัก (ลูก)",
	desc = "ใช้กับ ตีเบาลดการ์ดก่อนต่อยหนัก",
	min = 1,
	max = 6,
	step = 1,
	suffix = " ลูก",
})
addToggle(farmPage, {
	key = "ultBreakOn",
	flag = "UltBreakOn",
	label = "กดอันติตอนการ์ดเขาพัง",
	desc = "เปิด = กดอันติทันทีที่การ์ดอีกฝ่ายพัง",
})
addToggle(farmPage, {
	key = "adrGateOn",
	flag = "AdrGateOn",
	label = "งดหมัดหนักฟรีตอน adrenaline ต่ำ",
	desc = "เปิด = หลอด adrenaline ต่ำกว่าครึ่ง เปลี่ยนเป็นหมัดเบาแทน",
})
addToggle(farmPage, {
	key = "guardMeterOn",
	flag = "GuardMeterOn",
	label = "อ่านหลอดการ์ดอีกฝ่าย",
	desc = "เปิด = หลอดการ์ดอีกฝ่ายเหลือน้อย เร่งชกและสอยหนัก",
})
addToggle(farmPage, {
	key = "pdMeterOn",
	flag = "PdMeterOn",
	label = "อ่านหลอด PD สองฝ่าย",
	desc = "เปิด = หลอด PD อีกฝ่ายต่ำ เร่งรัวใส่ | หลอดเราต่ำ จะไม่เสีย dash เปล่าๆ",
})
addToggle(farmPage, {
	key = "stamMeterOn",
	flag = "StamMeterOn",
	label = "อ่านหลอดพลังอีกฝ่าย",
	desc = "เปิด = หลอดพลังอีกฝ่ายต่ำ เร่งรัวหมัดหนัก",
})
addToggle(farmPage, {
	key = "mixOn",
	flag = "MixOn",
	label = "เลิกซ้ำท่าเดิม (m2/feint)",
	desc = "เปิด = จำกัดการใช้หมัดหนักกับ feint ซ้ำๆ ให้อีกฝ่ายอ่านท่าน้อยลง",
})
addToggle(farmPage, {
	key = "pdM1On",
	flag = "PdM1On",
	label = "หลบเนียนแล้วสอย m1",
	desc = "เปิด = หลังหลบเนียน สอยด้วยหมัดเบาแทนหมัดหนักฟรี",
})
addToggle(farmPage, {
	key = "dashPunishOn",
	flag = "DashPunishOn",
	label = "สอยตอนอีกฝ่าย dash",
	desc = "เปิด = เห็นอีกฝ่าย dash แล้วสอยหมัดเบาตอน dash ใกล้จบ",
})
addToggle(farmPage, {
	key = "reachGateOn",
	flag = "ReachGateOn",
	label = "เช็คระยะก่อนต่อย (lag จริง 0.45 วิ)",
	desc = "เปิด = คิดระยะที่อีกฝ่ายจะถอยก่อนส่งหมัด ถ้าไม่ถึงจะไม่ส่ง",
})
addToggle(farmPage, {
	key = "ultOn",
	flag = "UltOn",
	label = "กดอันติ (ปุ่ม Q)",
	desc = "เปิด = กดอันติเมื่อพลังครบ 100",
})
addSlider(farmPage, {
	key = "ultHp",
	flag = "UltHp",
	label = "เลือดตัวเอง % ที่กดอันติ",
	desc = "กด Q ตอนเลือดเราเหลือเท่านี้ (ยิ่งน้อยยิ่งรอนาน)",
	min = 5,
	max = 90,
	step = 5,
	suffix = " %",
})

addSection(farmPage, "ภาพ/ความเร็วหน้าต่าง (ไม่เกี่ยวกับการชก)")
addToggle(farmPage, {
	key = "fpsOn",
	flag = "FpsOn",
	label = "boost FPS (ลบ effect, แสง, เมฆ, texture)",
	desc = "ลบของกินกำลังภาพในหน้าต่างนี้ ผลเฉพาะเครื่องนี้ rejoin แล้วกลับมาปกติ",
})

-- ================================================================ แท็บ 2: เควสต์
local questPage = addTab("เควสต์", 2)
addSection(questPage, "รับเควสต์อัตโนมัติ")
addToggle(questPage, {
	key = "questOn",
	flag = "QuestOn",
	label = "กดรับเควสต์อัตโนมัติ",
	desc = "เปิด = สคริปต์กดรับเควสต์ให้เอง",
})
addSlider(questPage, {
	key = "questScan",
	flag = "QuestScan",
	label = "เวลาเว้นแต่ละรอบ",
	desc = "ตรวจเควสต์ทุกกี่วินาที",
	min = 5,
	max = 120,
	step = 5,
	suffix = " วิ",
})
addSection(questPage, "เควสต์ที่ห้ามกดรับ (เก็บไว้กดเอง)")
for _, name in ipairs(PROTECTED) do
	addToggle(questPage, {
		flag = "Keep_" .. name,
		label = "ข้าม " .. name,
		desc = "เปิดไว้ = สคริปต์จะไม่กดรับเควสต์นี้ เก็บไว้กดเอง",
		read = function()
			return cfg.questSkip[name] ~= false
		end,
		write = function(v)
			cfg.questSkip[name] = v == true
		end,
	})
end

-- ================================================================ แท็บ 3: กันหลุด
local afkPage = addTab("กันหลุด", 3)
addSection(afkPage, "กันหลุดเพราะ idle")
addToggle(afkPage, {
	key = "afkOn",
	flag = "AfkOn",
	label = "ขยับเมาส์กันหลุด",
	desc = "ได้ผลเฉพาะตอนหน้าต่าง Roblox เป็นหน้าต่างที่อยู่หน้าสุด",
})
addSlider(afkPage, {
	key = "afkEvery",
	flag = "AfkEvery",
	label = "ขยับทุก",
	desc = "ขยับเมาส์ทุกกี่วินาที",
	min = 5,
	max = 120,
	step = 5,
	suffix = " วิ",
})

-- ================================================================ แท็บ 4: หมุน style
local spinPage = addTab("หมุน style", 4)
addSection(spinPage, "หมุน style อัตโนมัติ")
addToggle(spinPage, {
	key = "spinOn",
	flag = "SpinOn",
	label = "หมุน style อัตโนมัติ",
	desc = "เปิด = สคริปต์สั่งหมุนให้เองตอนที่ไม่ได้ชก | ปิด = ไม่หมุนเลย | การหมุนจริงทำงานใน style_spin.luau",
})
addDropdown(spinPage, {
	key = "spinMode",
	flag = "SpinMode",
	label = "หยุดเมื่อได้",
	desc = "แบบเจาะจง = เอา style ที่ชื่อตรงกันเท่านั้น | แบบระดับ = อะไรก็ได้ที่ความหายากตรงกับที่เลือก",
	items = {
		{ label = "style ที่เลือกไว้", value = "style" },
		{ label = "ระดับ (ความหายาก) ที่เลือกไว้", value = "rarity" },
	},
	normalize = function(v)
		if v == "rarity" then
			return "rarity"
		end
		return "style"
	end,
})
local spinStyleItems = {}
for _, s in ipairs(cfg.spinTable.list) do
	spinStyleItems[#spinStyleItems + 1] = { label = spinLabelOf(s), value = s.key }
end
addDropdown(spinPage, {
	key = "spinStyle",
	flag = "SpinStyle",
	label = "style ที่อยากได้",
	desc = "ใช้ในโหมด style ที่เลือกไว้ | เลขในวงเล็บคือโอกาสต่อ 1 ครั้ง (คำนวณจากที่ร้านโชว์)",
	items = spinStyleItems,
	fallbackLabel = function()
		return spinOptions[1] or "-"
	end,
})
local rarityItems = {}
for _, tier in ipairs(SPIN_TIERS) do
	rarityItems[#rarityItems + 1] = { label = tier, value = tier }
end
addDropdown(spinPage, {
	key = "spinRarity",
	flag = "SpinRarity",
	label = "ระดับที่อยากได้",
	desc = "ใช้ในโหมดระดับที่เลือกไว้ | Legendary 1% Shiny 0.015% หมุนนานมาก ตั้งเพดานครั้งไว้ด้วย",
	items = rarityItems,
})
addSlider(spinPage, {
	key = "spinMax",
	flag = "SpinMax",
	label = "หมุนมากที่สุดกี่ครั้ง",
	desc = "นับตั้งแต่เปิดสวิตช์ ครบแล้วหยุดเอง (ปิดแล้วเปิดใหม่เพื่อเริ่มนับใหม่)",
	min = 1,
	max = 500,
	step = 1,
	suffix = " ครั้ง",
})
addToggle(spinPage, {
	key = "spinLock",
	flag = "SpinLock",
	label = "ล็อกช่องเมื่อได้ของ",
	desc = "เปิด = ได้ของที่ต้องการแล้วสั่งล็อกช่องทันที กันการหมุนครั้งถัดไปทับ",
})
addToggle(spinPage, {
	key = "spinSkip",
	flag = "SpinSkip",
	label = "ข้ามอนิเมชันหมุน",
	desc = "เปิด = ไม่รออนิเมชันหมุน ประมาณ 0.6 วิ หมุนต่อทันที",
})
addToggle(spinPage, {
	key = "spinDump",
	flag = "SpinDump",
	label = "บันทึกข้อมูลร้านลง console",
	desc = "เปิด = พิมพ์ข้อมูลที่เซิร์ฟส่งมา ทุก 30 วิ ดูได้ที่หน้าต่าง log ของ Real",
})

-- ================================================================ รายชื่อผู้เล่นใน dropdown ผู้ชนะ
local playerSig = ""

function refreshPlayers(force)
	local names = {}
	for _, p in ipairs(Players:GetPlayers()) do
		names[#names + 1] = p.Name
	end
	table.sort(names)
	local sig = table.concat(names, ",")
	if (not force) and sig == playerSig then
		return
	end
	playerSig = sig
	local items = { { label = "none", value = "none" } }
	for _, n in ipairs(names) do
		items[#items + 1] = { label = n, value = n }
	end
	winnerDd:SetItems(items)
	if force then
		local content = table.concat(names, ", "):sub(1, 160)
		local here = cfg.winner == "none"
		for _, n in ipairs(names) do
			if n == cfg.winner then
				here = true
				break
			end
		end
		if not here then
			content = "ผู้ชนะที่ตั้งไว้ (" .. tostring(cfg.winner) .. ") ไม่ได้อยู่ในแมพนี้ | " .. content
		end
		if content == "" then
			content = "-"
		end
		showToast("เจอ " .. #names .. " คน: " .. content, 4)
	end
end

-- ================================================================ handle กลาง + cleanup + ลูปตรวจรายชื่อ
local handle = {}
handle.Flags = Flags

local function unload()
	if unloaded then
		return
	end
	unloaded = true
	saving = false
	activeDropdown = nil
	pcall(function()
		if _G.__farmUI == handle then
			_G.__farmUI = nil
		end
	end)
	for _, c in ipairs(conns) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(conns)
	pcall(function()
		gui:Destroy()
	end)
end

function handle.Unload(self)
	unload()
end

function handle.Get(self, flag)
	local ctl = Flags[flag]
	if ctl then
		return ctl:Get()
	end
	return nil
end

function handle.Set(self, flag, value)
	local ctl = Flags[flag]
	if ctl then
		ctl:Set(value)
		return true
	end
	return false
end

function handle.Notify(self, text, hold)
	showToast(text, hold)
end

_G.__farmUI = handle

if type(ST.onCleanup) == "function" then
	pcall(function()
		ST.onCleanup(unload)
	end)
end

refreshPlayers(false)
showTab(tabs[1], false)

task.spawn(function()
	while not unloaded do
		if _G.__farmUiGen ~= myUiGen then
			unload()
			break
		end
		if type(ST.alive) == "function" and not ST.alive() then
			unload()
			break
		end
		refreshPlayers(false)
		task.wait(1.5)
	end
end)
