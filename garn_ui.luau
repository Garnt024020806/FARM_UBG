-- garn_ui v2.0 - เมนูตั้งค่าฟาร์มบน WindUI (แบบกดเข้าหมวด แล้วกดปุ่มย้อนกลับ)
-- ต้องมีไฟล์ garnfarm/windui.lua อยู่ในเครื่องก่อน ถ้าไม่มีจะโหลดจาก GitHub แทน
-- โหลด library ไม่สำเร็จ = หยุดทันที เมนูเก่ายังทำงานต่อได้ ไม่ไปแตะ
--
-- หลักการทำงานเหมือน v1.0 ทุกข้อ:
--   * ค่าทุกตัวเก็บใน _G.__farm ตารางเดียวกับที่ boxer_auto / style_spin / quest_autoclaim / anti_afk อ่าน
--   * แตะอะไรในเมนู = เขียน _G.__farm ทันที ไม่ต้อง reload สคริปต์อื่น
--   * เซฟ garnfarm/cfg.txt เหมือนเดิม (บรรทัดละ key=value, ตารางไม่เซฟ) ทุก 2 วิเมื่อค่าเปลี่ยน
--   * เมนูซ้อนกันไม่ได้: ใช้ _G.__farmUiGen เหมือน farm_ui.luau ถ้ามีเมนูเก่าอยู่จะสั่ง Unload ก่อน
--   * ทางลัดเดิมยังใช้ได้: _G.__farmUI:Unload() / :Get(flag) / .Flags[flag]:Set(v) / :Notify(text)
--
-- หน้าตา: หน้าแรกมี 4 ปุ่ม (ฟาร์ม / เควสต์ / กันหลุด / หมุน style)
-- กดปุ่มไหนก็เข้าหน้านั้น ข้างในมีปุ่ม "ย้อนกลับ" กลับหน้าแรก
-- พื้นดำเกือบสนิท การ์ดเทาเข้ม สีแดงเข้มคือสถานะเปิด/เลือก และมีแสงแดงจางๆ ด้านล่าง

local Players = game:GetService("Players")
local pl = Players.LocalPlayer

-- STATE ของ Real (ตัวจัดการ live-reload) อาจไม่มีตอนบูตจาก autoexec -> ใส่ตัวสำรองเหมือนเดิม
local G = (type(getgenv) == "function" and getgenv()) or _G
local STATE = nil
do
	local ok, v = pcall(function()
		return rawget(G, "STATE")
	end)
	if ok and type(v) == "table" then
		STATE = v
	end
	if not STATE then
		local ok2, v2 = pcall(function()
			return rawget(_G, "STATE")
		end)
		if ok2 and type(v2) == "table" then
			STATE = v2
		end
	end
end
if not STATE then
	STATE = {
		alive = function()
			return true
		end,
		connect = function(sig, fn)
			return sig:Connect(fn)
		end,
		onCleanup = function() end,
	}
	G.STATE = STATE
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
	chainOn = false,
	wearyNearOn = false,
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

-- ---------------------------------------------------------------- โหลด WindUI (ในเครื่องก่อน ไม่ได้ค่อยโหลดจาก GitHub)
-- ยังไม่โหลดเสร็จ = ห้ามขยับ _G.__farmUiGen เพราะจะไปปิดเมนูเก่าทิ้งทั้งที่เมนูใหม่ยังไม่ขึ้น
local WIND_FILE = "garnfarm/windui.lua"
local WIND_URL = "https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"
local WindUI = nil
local loadErr = nil

do
	local data = nil
	local okRead, got = pcall(function()
		if type(readfile) ~= "function" then
			return nil
		end
		if type(isfile) == "function" and not isfile(WIND_FILE) then
			return nil
		end
		return readfile(WIND_FILE)
	end)
	if okRead and type(got) == "string" and #got > 0 then
		data = got
	end
	if data then
		local chunk, err = loadstring(data, "=garnfarm/windui.lua")
		if chunk then
			local okRun, res = pcall(chunk)
			if okRun and type(res) == "table" then
				WindUI = res
			else
				loadErr = tostring(res)
			end
		else
			loadErr = tostring(err)
		end
	end
	if not WindUI then
		local okNet, res = pcall(function()
			local src
			if game.HttpGet then
				src = game:HttpGet(WIND_URL)
			else
				src = game:GetService("HttpService"):GetAsync(WIND_URL)
			end
			local chunk = loadstring(src, "=windui/remote")
			if not chunk then
				return nil, "loadstring failed"
			end
			return chunk()
		end)
		if okNet and type(res) == "table" then
			WindUI = res
		else
			loadErr = tostring(res)
		end
	end
end

if not WindUI then
	local msg = "โหลด WindUI ไม่สำเร็จ เมนูเก่ายังใช้ได้ตามเดิม"
	pcall(function()
		local old = _G.__farmUI
		if old and type(old.Notify) == "function" then
			old:Notify(msg, 6)
		end
	end)
	warn("[Garn Farm] " .. msg .. " | " .. tostring(loadErr))
	return
end

-- จับ ScreenGui 4 ตัวที่ WindUI รอบนี้สร้างเอง (ชื่อซ้ำกันระหว่าง 2 copy ในห้องได้)
local OWN_GUIS = {}
for _, k in ipairs({ "ScreenGui", "NotificationGui", "DropdownGui", "TooltipGui" }) do
	local g = WindUI[k]
	if typeof(g) == "Instance" then
		OWN_GUIS[#OWN_GUIS + 1] = g
	end
end

-- กันเมนูซ้อน: มีมากกว่า 1 copy ได้ (farm_boot ปล่อยด้วย label คนละอันกับ live-reload)
-- เลข generation ใน _G ใช้ร่วมกันทุก copy -> copy เก่าถูกสั่ง Unload ทิ้งที่นี่ (หลังโหลด library สำเร็จแล้วเท่านั้น)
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

-- ---------------------------------------------------------------- ธีม: ดำเกือบสนิท + เทาเข้ม + แดงเข้ม + แสงแดงจางๆ ด้านล่าง
-- ชื่อ theme ต้องไม่ซ้ำของ WindUI (ของในตัวคือ Dark, Light, Rose, Plant, Red, ...)
local THEME_NAME = "GarnFarm"
local THEME = {
	red = Color3.fromHex("#c22222"), -- ปุ่ม/สวิตช์/แถบเลื่อนตอนเปิด
	redDeep = Color3.fromHex("#8f1d1d"), -- สีรอง/ขอบปุ่ม
	text = Color3.fromHex("#f2f2f4"),
	muted = Color3.fromHex("#a0a0a8"),
	card = Color3.fromHex("#1c1c20"),
	cardHover = Color3.fromHex("#28282e"),
	icon = Color3.fromHex("#c4c4cc"),
	dialog = Color3.fromHex("#141417"),
	popup = Color3.fromHex("#17171a"),
	line = Color3.fromHex("#33333a"),
	top = Color3.fromHex("#0b0b0d"),
}

WindUI:AddTheme({
	Name = THEME_NAME,
	Accent = THEME.redDeep,
	Dialog = THEME.dialog,
	Text = THEME.text,
	Placeholder = THEME.muted,
	-- พื้นหลังหน้าต่าง (รวมแถบหัว) ดำเกือบสนิท
	WindowBackground = THEME.top,
	-- แผงเนื้อหาด้านใน: ดำด้านบน แล้วค่อยๆ เรืองแดงอ่อนๆ ด้านล่าง
	PanelBackground = WindUI:Gradient({
		["0"] = { Color = Color3.fromHex("#0d0d0f"), Transparency = 0 },
		["55"] = { Color = Color3.fromHex("#121114"), Transparency = 0 },
		["80"] = { Color = Color3.fromHex("#2c0c0e"), Transparency = 0 },
		["100"] = { Color = Color3.fromHex("#5c1515"), Transparency = 0 },
	}, { Rotation = 90 }),
	PanelBackgroundTransparency = 0,
	Background = WindUI:Gradient({
		["0"] = { Color = Color3.fromHex("#0b0b0d"), Transparency = 0 },
		["60"] = { Color = Color3.fromHex("#121013"), Transparency = 0 },
		["100"] = { Color = Color3.fromHex("#3f1011"), Transparency = 0 },
	}, { Rotation = 90 }),
	Button = THEME.redDeep,
	Toggle = THEME.red,
	ToggleBar = Color3.fromHex("#ffffff"),
	Slider = THEME.red,
	SliderThumb = Color3.fromHex("#ffffff"),
	SliderIcon = Color3.fromHex("#b0b0b8"),
	Checkbox = THEME.red,
	Primary = THEME.red,
	Icon = THEME.icon,
	ElementBackground = THEME.card,
	ElementBackgroundTransparency = 0,
	ElementBackgroundHover = THEME.cardHover,
	ElementTitle = THEME.text,
	ElementDesc = THEME.muted,
	ElementIcon = Color3.fromHex("#b8b8c0"),
	Notification = THEME.popup,
	DropdownBackground = THEME.popup,
	DropdownTabBackground = Color3.fromHex("#222227"),
	DropdownTabBorder = THEME.line,
	PopupBackground = Color3.fromHex("#121215"),
	LabelBackground = Color3.fromHex("#101012"),
	Tooltip = Color3.fromHex("#1c1c20"),
})

local win = WindUI:CreateWindow({
	Title = "Garn Farm - " .. pl.Name,
	Theme = THEME_NAME,
	Folder = nil, -- ต้องเป็น nil: ไม่งั้น WindUI จะเปิดระบบเซฟ config ของมันเองแล้วเขียนไฟล์เพิ่ม
	Size = UDim2.new(0, 600, 0, 450),
	MinSize = Vector2.new(560, 350),
	MaxSize = Vector2.new(850, 560),
	SideBarWidth = 0, -- ซ่อนแถบแท็บด้านซ้าย ใช้ปุ่มในหน้าแรกแทน
	HideSearchBar = true,
	Resizable = true,
	IgnoreAlerts = true, -- กด X แล้วปิดเลย ไม่เด้งกล่องคำถามภาษาอังกฤษของ WindUI
	ToggleKey = Enum.KeyCode.RightShift, -- มีผลตอนกดปุ่มย่อ (minus) ไว้เปิดกลับ
})

-- ---------------------------------------------------------------- ตัวช่วยสร้างปุ่ม/ช่องควบคุม
local Flags = {}
local unloaded = false

-- ลำดับการวางของในแต่ละหน้า/แต่ละ section (WindUI ตั้ง LayoutOrder เท่ากันทุกตัวมาให้)
local function newOrder()
	local count = 0
	return function(el)
		count += 1
		if el and el.ElementFrame then
			el.ElementFrame.LayoutOrder = count
		end
		return count
	end
end

local function notify(text, hold)
	if unloaded or not WindUI then
		return nil
	end
	local ok, res = pcall(function()
		return WindUI:Notify({
			Title = "Garn Farm",
			Content = tostring(text),
			Duration = tonumber(hold) or 3,
		})
	end)
	if ok then
		return res
	end
	return nil
end

local function addSection(parentTab, order, title)
	local sec = parentTab:Section({
		Title = title,
		Opened = true, -- ต้องสั่งเปิดเอง ค่าเริ่มต้นของ WindUI คือหุบ
	})
	order(sec)
	return sec
end

local function addParagraph(parent, order, title, desc)
	local el = parent:Paragraph({
		Title = title,
		Desc = desc,
	})
	order(el)
	return el
end

local function addButton(parent, order, spec)
	local el = parent:Button({
		Title = spec.label,
		Desc = spec.desc,
		Icon = spec.icon,
		IconAlign = spec.iconAlign,
		Justify = spec.justify,
		Callback = function()
			if spec.onClick then
				spec.onClick()
			end
		end,
	})
	order(el)
	return el
end

local function addToggle(parent, order, spec)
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
	local el = parent:Toggle({
		Title = spec.label,
		Desc = spec.desc,
		Value = on,
		Callback = function(v)
			write(v == true)
		end,
	})
	order(el)
	Flags[flag] = {
		flag = flag,
		Get = function()
			return read() == true
		end,
		Set = function(self, value)
			local v = value == true
			write(v)
			-- false = เลื่อนสวิตช์ให้ดูแต่ไม่ยิง Callback ซ้ำ (เขียนค่าเองไปแล้ว)
			el:Set(v, false)
		end,
	}
	return el
end

-- ตัวเลขที่พิมพ์มาแบบไหนก็ได้ (ติดลบ จุด/จุลภาคเป็นทศนิยม เกินขอบ) -> ตัวเลข หรือ nil
local function parseNumber(text)
	if type(text) == "string" then
		local raw = text:match("[%-]?%d+[%.,]?%d*")
		if raw then
			return tonumber((raw:gsub(",", ".")))
		end
	end
	return nil
end

local function addSlider(parent, order, spec)
	local key = spec.key
	local flag = spec.flag
	local minV, maxV, stepV = spec.min, spec.max, spec.step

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

	local el = parent:Slider({
		Title = spec.label,
		Desc = spec.desc,
		Value = { Min = minV, Max = maxV, Default = value },
		Step = stepV,
		Callback = function(v)
			value = snapAndClamp(tonumber(v) or value)
			cfg[key] = value
		end,
	})
	order(el)

	Flags[flag] = {
		flag = flag,
		Get = function()
			return value
		end,
		Set = function(self, raw)
			local num = raw
			if type(raw) == "string" then
				num = parseNumber(raw)
			end
			local v = snapAndClamp(tonumber(num) or value)
			cfg[key] = v
			value = v
			el:Set(v)
			return v
		end,
	}
	return el
end

-- dropdown ของ WindUI: Values เป็นตาราง {Title=ข้อความที่โชว์, value=ค่าจริงที่เก็บลง cfg}
-- (ส่งเป็นตารางได้ ข้อความไทยจะได้โชว์แทนคีย์อังกฤษ และ Callback จะได้ตารางนี้กลับมา)
local function addDropdown(parent, order, spec)
	local key = spec.key
	local flag = spec.flag
	local items = spec.items or {}
	local entries = {}
	local byValue = {}
	for _, it in ipairs(items) do
		local entry = { Title = it.label, value = it.value }
		entries[#entries + 1] = entry
		byValue[it.value] = entry
	end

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

	-- ค่าที่ส่งให้ WindUI โชว์: ถ้าอยู่ในรายการใช้ตัวนั้น ถ้าไม่ใช้ข้อความสำรอง
	local startEntry
	do
		local cv = currentValue()
		startEntry = byValue[cv]
		if not startEntry then
			local label
			if spec.fallbackLabel then
				label = spec.fallbackLabel(cv)
			else
				label = tostring(cv)
			end
			startEntry = { Title = label, value = cv }
		end
	end

	local el = parent:Dropdown({
		Title = spec.label,
		Desc = spec.desc,
		Values = entries,
		Value = startEntry,
		Callback = function(v)
			if type(v) == "table" then
				cfg[key] = v.value
			else
				cfg[key] = v
			end
		end,
	})
	order(el)

	Flags[flag] = {
		flag = flag,
		Get = function()
			return cfg[key]
		end,
		Set = function(self, v)
			local it = findItem(v)
			if it then
				cfg[key] = it.value
				el:Select(byValue[it.value])
			end
		end,
	}
	return el
end

-- ---------------------------------------------------------------- แท็บ (หน้าละ 1 แท็บ ไม่มีแถบแท็บโชว์)
local homeTab = win:Tab({ Title = "หน้าแรก" })
local farmTab = win:Tab({ Title = "ฟาร์ม" })
local questTab = win:Tab({ Title = "เควสต์" })
local afkTab = win:Tab({ Title = "กันหลุด" })
local spinTab = win:Tab({ Title = "หมุน style" })

local SUB_FARM = "เริ่มฟาร์ม ตั้งค่าแมท ระหว่างชก และภาพ/ความเร็วหน้าต่าง"
local SUB_QUEST = "รับเควสต์อัตโนมัติ และเลือกเควสต์ที่ห้ามกดรับ"
local SUB_AFK = "กันหลุดเพราะ idle"
local SUB_SPIN = "หมุน style อัตโนมัติ"

-- ---------------------------------------------------------------- หน้าแรก: 4 ปุ่มเขาหมวด
local homeOrder = newOrder()
addParagraph(homeTab, homeOrder, "หน้าแรก", "เลือกหมวดที่ต้องการตั้งค่า")
addButton(homeTab, homeOrder, {
	label = "ฟาร์ม",
	desc = SUB_FARM,
	icon = "chevron-right",
	onClick = function()
		win:SelectTab(farmTab.Index)
	end,
})
addButton(homeTab, homeOrder, {
	label = "เควสต์",
	desc = SUB_QUEST,
	icon = "chevron-right",
	onClick = function()
		win:SelectTab(questTab.Index)
	end,
})
addButton(homeTab, homeOrder, {
	label = "กันหลุด",
	desc = SUB_AFK,
	icon = "chevron-right",
	onClick = function()
		win:SelectTab(afkTab.Index)
	end,
})
addButton(homeTab, homeOrder, {
	label = "หมุน style",
	desc = SUB_SPIN,
	icon = "chevron-right",
	onClick = function()
		win:SelectTab(spinTab.Index)
	end,
})

-- หัวหน้าของแต่ละหมวด: ปุ่มย้อนกลับ + ชื่อหมวดตัวใหญ่ + คำอธิบายสั้น
local function addPageHead(tab, order, title, subtitle)
	addButton(tab, order, {
		label = "ย้อนกลับ",
		icon = "arrow-left",
		iconAlign = "Left",
		justify = "Left",
		onClick = function()
			win:SelectTab(homeTab.Index)
		end,
	})
	addParagraph(tab, order, title, subtitle)
end

-- ================================================================ หมวด 1: ฟาร์ม
local farmOrder = newOrder()
addPageHead(farmTab, farmOrder, "ฟาร์ม", SUB_FARM)

local startSec = addSection(farmTab, farmOrder, "เริ่มฟาร์ม")
local startOrd = newOrder()
addToggle(startSec, startOrd, {
	key = "farmOn",
	flag = "FarmOn",
	label = "เริ่มฟาร์ม",
	desc = "เปิด = เดินขึ้นเวทีชกเรื่อยๆ | ปิด = หยุดทันทีแล้วคืนการควบคุมให้ตัวละคร",
})
addToggle(startSec, startOrd, {
	key = "requeue",
	flag = "Requeue",
	label = "ชกแมทใหม่อัตโนมัติ",
	desc = "ปิด = ชกแค่แมทเดียวจบ แล้วรอสั่งเริ่มใหม่",
})

local matchSec = addSection(farmTab, farmOrder, "ตั้งค่าแมท (มีผลตอนเริ่มแมทถัดไป)")
local matchOrd = newOrder()

-- dropdown ผู้ชนะ: สร้างใหม่ทั้งตัวทุกครั้งที่รายชื่อผู้เล่นเปลี่ยน (destroy + create)
local winnerDd = nil
local winnerOrder = nil

local function buildWinner(names)
	local entries = {}
	local byValue = {}
	do
		local e = { Title = "none", value = "none" }
		entries[#entries + 1] = e
		byValue["none"] = e
	end
	for _, n in ipairs(names) do
		local e = { Title = n, value = n }
		entries[#entries + 1] = e
		byValue[n] = e
	end
	local cur = cfg.winner
	local startEntry = byValue[cur]
	if not startEntry then
		startEntry = { Title = tostring(cur), value = cur }
	end

	if winnerDd then
		-- เมนูลอยของ dropdown อยู่บน ScreenGui อีกตัว (WindUI/Dropdowns) ต้องเก็บเองก่อน
		pcall(function()
			local canvas = winnerDd.UIElements and winnerDd.UIElements.MenuCanvas
			if canvas then
				canvas:Destroy()
			end
		end)
		pcall(function()
			winnerDd:Destroy()
		end)
		winnerDd = nil
	end

	local el = matchSec:Dropdown({
		Title = "ผู้ชนะ",
		Desc = "ตั้งเหมือนกันทั้ง 2 เครื่อง | none = ไม่ตั้งใครชนะ ชกกันจริงจนจบแมท | ใช้ตอนปิด ชกกับคนอื่นในเซิฟ (โหมด 2 บัญชี)",
		Values = entries,
		Value = startEntry,
		Callback = function(v)
			if type(v) == "table" then
				cfg.winner = v.value
			else
				cfg.winner = v
			end
		end,
	})
	if winnerOrder then
		el.ElementFrame.LayoutOrder = winnerOrder
	else
		winnerOrder = matchOrd(el)
	end
	winnerDd = el

	Flags.Winner = {
		flag = "Winner",
		Get = function()
			return cfg.winner
		end,
		Set = function(self, v)
			local e = byValue[v]
			if e then
				cfg.winner = e.value
				el:Select(e)
			end
		end,
	}
	return el
end

-- ---------------------------------------------------------------- รายชื่อผู้เล่นใน dropdown ผู้ชนะ
local playerSig = ""

local function refreshPlayers(force)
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
	buildWinner(names)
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
		notify("เจอ " .. #names .. " คน: " .. content, 4)
	end
end

refreshPlayers(false)

addButton(matchSec, matchOrd, {
	label = "รีลิสต์ผู้เล่นในแมพ\n" .. '<font color="#cda09c" size="12">กดถ้ารายชื่อใน dropdown ผู้ชนะไม่ครบ</font>',
	onClick = function()
		refreshPlayers(true)
	end,
})
addToggle(matchSec, matchOrd, {
	key = "solo",
	flag = "Solo",
	label = "ชกกับคนอื่นในเซิฟ (ไม่ต้องจับคู่)",
	desc = "เปิด = ชกกับคนที่ขึ้นเวทีจริง จนเกมจบ | ปิด = โหมดจับคู่ 2 บัญชี (ผู้ชนะ/Knockdown มีผล)",
})
addToggle(matchSec, matchOrd, {
	key = "retreatOn",
	flag = "RetreatOn",
	label = "หมดแรงแล้วถอยพัก",
	desc = "พลังต่ำกว่า 35 แล้วโดนรัว จะถอยออกไปพักก่อนเดินกลับมาชก",
})
addSlider(matchSec, matchOrd, {
	key = "loserKd",
	flag = "LoserKd",
	label = "Knockdown ที่ฝ่ายแพ้ต้องทำ",
	desc = "ฝ่ายแพ้ต้องต่อยให้ลงเท่านี้ก่อน สกอร์จะจบ 3-ค่านี้ | ใช้ตอนปิด ชกกับคนอื่นในเซิฟ",
	min = 0,
	max = 2,
	step = 1,
})
addToggle(matchSec, matchOrd, {
	key = "humanOn",
	flag = "HumanOn",
	label = "ทำจังหวะแบบคน",
	desc = "เปิด = จังหวะสุ่มเหมือนคนเล่น | ปิด = ชกตามค่าหนาระหว่างหมัดเป๊ะๆ",
})
addToggle(matchSec, matchOrd, {
	key = "fastOn",
	flag = "FastOn",
	label = "โหมดนัว จบแมทไวสุด",
	desc = "เปิด = ไม่ถ่วงจังหวะ ไล่ชกจริงทั้งคู่ (สไลเดอร์ หมัด/วินาทีเฉลี่ย ไม่มีผล)",
})
addToggle(matchSec, matchOrd, {
	key = "lockOn",
	flag = "LockOn",
	label = "ผู้ชนะชนะ 100%",
	desc = "ใช้ตอนตั้งผู้ชนะไว้จริง ฝ่ายแพ้จะหยุดชกหลังทำ Knockdown ครบ 2",
})
addToggle(matchSec, matchOrd, {
	key = "loserHeavy",
	flag = "LoserHeavy",
	label = "ฝ่ายแพ้ต่อยหนักจนครบโควตา",
	desc = "เปิด = ฝ่ายแพ้ใช้หมัดหนัก ทำ Knockdown ครบโควตาเร็วขึ้น",
})
addSlider(matchSec, matchOrd, {
	key = "easeMul",
	flag = "EaseMul",
	label = "ตัวคูณจังหวะช้าตอนประคอง",
	desc = "ยิ่งมาก สกอร์ยิ่งขยับช้า แมทยิ่งยาว | 1 = ไม่ช้าเลย | ใช้ตอนปิด ชกกับคนอื่นในเซิฟ",
	min = 1,
	max = 14,
	step = 1,
})
addSlider(matchSec, matchOrd, {
	key = "punchRange",
	flag = "PunchRange",
	label = "ระยะชก",
	desc = "ระยะห่างที่ยอมส่งหมัด (หน่วย studs)",
	min = 3,
	max = 10,
	step = 0.5,
})
addSlider(matchSec, matchOrd, {
	key = "fireGap",
	flag = "FireGap",
	label = "หนาระหว่างหมัด",
	desc = "น้อย = หมัดถี่ แต่ถ้าเน็ตหนืดจะส่งไม่ทัน",
	min = 0.03,
	max = 0.5,
	step = 0.01,
})
addSlider(matchSec, matchOrd, {
	key = "punchRate",
	flag = "PunchRate",
	label = "หมัด/วินาทีเฉลี่ย",
	desc = "ความถี่เฉลี่ยทั้งแมท (คนจริงราว 0.7) | ไม่มีผลตอนเปิดโหมดนัว",
	min = 0.5,
	max = 1,
	step = 0.05,
})
addSlider(matchSec, matchOrd, {
	key = "ringId",
	flag = "RingId",
	label = "เลขเวที",
	desc = "ใช้ตอนปิด เดินไปเวทีที่ใกล้ที่สุด",
	min = 1,
	max = 4,
	step = 1,
})
addToggle(matchSec, matchOrd, {
	key = "ringNearest",
	flag = "RingNearest",
	label = "เดินไปเวทีที่ใกล้ที่สุด",
	desc = "เปิด = เลือกเวทีใกล้ตัวจริงทุกครั้ง (ข้ามเลขเวที) | ปิด = ใช้เลขเวทีที่ตั้งไว้",
})
addToggle(matchSec, matchOrd, {
	key = "hopOn",
	flag = "HopOn",
	label = "เซิร์ฟไม่มีคนชก ให้ข้ามเซิร์ฟเอง",
	desc = "เปิด = หาแมทไม่เจอหลายรอบติด จะย้ายเซิร์ฟเอง | ใช้ได้เฉพาะโหมดชกกับคนอื่นในเซิฟ",
})
addSlider(matchSec, matchOrd, {
	key = "hopAfter",
	flag = "HopAfter",
	label = "จำนวนรอบก่อนข้ามเซิร์ฟ",
	desc = "หาแมทไม่เจอกี่รอบติดต่อกัน แล้วค่อยข้ามเซิร์ฟ",
	min = 1,
	max = 6,
	step = 1,
})

local fightSec = addSection(farmTab, farmOrder, "ระหว่างชก (ปรับแล้วเริ่มใช้ตั้งแต่แมทถัดไป)")
local fightOrd = newOrder()
addToggle(fightSec, fightOrd, {
	key = "m1",
	flag = "M1",
	label = "M1 รัว",
	desc = "เปิด = ต่อยหมัดเบาถี่ๆ ตลอด | ปิด = สลับหนักเบา",
})
addToggle(fightSec, fightOrd, {
	key = "guardOn",
	flag = "GuardOn",
	label = "ยกการ์ดกันหมัด",
	desc = "ยกการ์ดตอนอีกฝ่ายเหวี่ยงหมัด ปล่อยก่อนชกทุกครั้ง",
})
addToggle(fightSec, fightOrd, {
	key = "noTurtleOn",
	flag = "NoTurtleOn",
	label = "ไม่ค้างการ์ดหลังโดนหมัด",
	desc = "เปิด = กันเฉพาะตอนหมัดจะถึงจริง ชกกลับได้ทันที",
})
addToggle(fightSec, fightOrd, {
	key = "dashOn",
	flag = "DashOn",
	label = "dash หลบหมัด + สวนทันที",
	desc = "หลบตามจังหวะที่เกมเปิดให้ แล้วสวนหมัดทันที",
})
addToggle(fightSec, fightOrd, {
	key = "pdHeavyOn",
	flag = "PdHeavyOn",
	label = "หมัดหนักฟรีหลังหลบเนียน",
	desc = "เปิด = หลบเนียนแล้วสวนด้วยหมัดหนักทันที",
})
addToggle(fightSec, fightOrd, {
	key = "counterOn",
	flag = "CounterOn",
	label = "counter สวนหมัด",
	desc = "ส่งหมัดทันทีที่หน้าต่างสวนของอีกฝ่ายเปิด",
})
addToggle(fightSec, fightOrd, {
	key = "feintOn",
	flag = "FeintOn",
	label = "feint หมัดหลอก",
	desc = "เปิดชุดด้วยหมัดเบา แล้วตามด้วยหมัดหนักตอนหน้าต่างหลอกเปิด",
})
addToggle(fightSec, fightOrd, {
	key = "guardBreakOn",
	flag = "GuardBreakOn",
	label = "ตีเบาลดการ์ดก่อนต่อยหนัก",
	desc = "เปิด = ต่อยเบาลดการ์ดให้ครบจำนวนก่อน แล้วค่อยออกหมัดหนัก",
})
addSlider(fightSec, fightOrd, {
	key = "guardLights",
	flag = "GuardLights",
	label = "เบาที่ลงก่อนสอยหนัก (ลูก)",
	desc = "ใช้กับ ตีเบาลดการ์ดก่อนต่อยหนัก",
	min = 1,
	max = 6,
	step = 1,
})
addToggle(fightSec, fightOrd, {
	key = "ultBreakOn",
	flag = "UltBreakOn",
	label = "กดอันติตอนการ์ดเขาพัง",
	desc = "เปิด = กดอันติทันทีที่การ์ดอีกฝ่ายพัง",
})
addToggle(fightSec, fightOrd, {
	key = "adrGateOn",
	flag = "AdrGateOn",
	label = "งดหมัดหนักฟรีตอน adrenaline ต่ำ",
	desc = "เปิด = หลอด adrenaline ต่ำกว่าครึ่ง เปลี่ยนเป็นหมัดเบาแทน",
})
addToggle(fightSec, fightOrd, {
	key = "guardMeterOn",
	flag = "GuardMeterOn",
	label = "อ่านหลอดการ์ดอีกฝ่าย",
	desc = "เปิด = หลอดการ์ดอีกฝ่ายเหลือน้อย เร่งชกและสอยหนัก",
})
addToggle(fightSec, fightOrd, {
	key = "pdMeterOn",
	flag = "PdMeterOn",
	label = "อ่านหลอด PD สองฝ่าย",
	desc = "เปิด = หลอด PD อีกฝ่ายต่ำ เร่งรัวใส่ | หลอดเราต่ำ จะไม่เสีย dash เปล่าๆ",
})
addToggle(fightSec, fightOrd, {
	key = "stamMeterOn",
	flag = "StamMeterOn",
	label = "อ่านหลอดพลังอีกฝ่าย",
	desc = "เปิด = หลอดพลังอีกฝ่ายต่ำ เร่งรัวหมัดหนัก",
})
addToggle(fightSec, fightOrd, {
	key = "mixOn",
	flag = "MixOn",
	label = "เลิกซ้ำท่าเดิม (m2/feint)",
	desc = "เปิด = จำกัดการใช้หมัดหนักกับ feint ซ้ำๆ ให้อีกฝ่ายอ่านท่าน้อยลง",
})
addToggle(fightSec, fightOrd, {
	key = "pdM1On",
	flag = "PdM1On",
	label = "หลบเนียนแล้วสอย m1",
	desc = "เปิด = หลังหลบเนียน สอยด้วยหมัดเบาแทนหมัดหนักฟรี",
})
addToggle(fightSec, fightOrd, {
	key = "dashPunishOn",
	flag = "DashPunishOn",
	label = "สอยตอนอีกฝ่าย dash",
	desc = "เปิด = เห็นอีกฝ่าย dash แล้วสอยหมัดเบาตอน dash ใกล้จบ",
})
addToggle(fightSec, fightOrd, {
	key = "reachGateOn",
	flag = "ReachGateOn",
	label = "เช็คระยะก่อนต่อย (lag จริง 0.45 วิ)",
	desc = "เปิด = คิดระยะที่อีกฝ่ายจะถอยก่อนส่งหมัด ถ้าไม่ถึงจะไม่ส่ง",
})
addToggle(fightSec, fightOrd, {
	key = "chainOn",
	flag = "ChainOn",
	label = "ต่อยต่อทันทีหลังหมัดลง",
	desc = "เปิด = หมัดก่อนหน้าลงปุ๊บ ส่งลูกถัดไปต่อทันที ไม่รอจังหวะเดิม | ปิด = เหมือนเดิม | มีผลตั้งแต่แมทถัดไป",
})
addToggle(fightSec, fightOrd, {
	key = "wearyNearOn",
	flag = "WearyNearOn",
	label = "ถอยพักสั้นลง (ยืนใกล้ขึ้น)",
	desc = "เปิด = พลังหมดแล้วถอยแค่พ้นระยะหมัด+1 แล้วพักสั้นลง (เดิมถอยไป 9 พัก 2.5วิ) | เสี่ยงโดนตีระหว่างพักมากขึ้น | ปิด = เหมือนเดิม | มีผลตั้งแต่แมทถัดไป",
})
addToggle(fightSec, fightOrd, {
	key = "ultOn",
	flag = "UltOn",
	label = "กดอันติ (ปุ่ม Q)",
	desc = "เปิด = กดอันติเมื่อพลังครบ 100",
})
addSlider(fightSec, fightOrd, {
	key = "ultHp",
	flag = "UltHp",
	label = "เลือดตัวเอง % ที่กดอันติ",
	desc = "กด Q ตอนเลือดเราเหลือเท่านี้ (ยิ่งน้อยยิ่งรอนาน)",
	min = 5,
	max = 90,
	step = 5,
})

local fpsSec = addSection(farmTab, farmOrder, "ภาพ/ความเร็วหน้าต่าง (ไม่เกี่ยวกับการชก)")
local fpsOrd = newOrder()
addToggle(fpsSec, fpsOrd, {
	key = "fpsOn",
	flag = "FpsOn",
	label = "boost FPS (ลบ effect, แสง, เมฆ, texture)",
	desc = "ลบของกินกำลังภาพในหน้าต่างนี้ ผลเฉพาะเครื่องนี้ rejoin แล้วกลับมาปกติ",
})

-- ================================================================ หมวด 2: เควสต์
local questOrder = newOrder()
addPageHead(questTab, questOrder, "เควสต์", SUB_QUEST)

local questAutoSec = addSection(questTab, questOrder, "รับเควสต์อัตโนมัติ")
local questAutoOrd = newOrder()
addToggle(questAutoSec, questAutoOrd, {
	key = "questOn",
	flag = "QuestOn",
	label = "กดรับเควสต์อัตโนมัติ",
	desc = "เปิด = สคริปต์กดรับเควสต์ให้เอง",
})
addSlider(questAutoSec, questAutoOrd, {
	key = "questScan",
	flag = "QuestScan",
	label = "เวลาเว้นแต่ละรอบ",
	desc = "ตรวจเควสต์ทุกกี่วินาที",
	min = 5,
	max = 120,
	step = 5,
})

local questKeepSec = addSection(questTab, questOrder, "เควสต์ที่ห้ามกดรับ (เก็บไว้กดเอง)")
local questKeepOrd = newOrder()
for _, name in ipairs(PROTECTED) do
	addToggle(questKeepSec, questKeepOrd, {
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

-- ================================================================ หมวด 3: กันหลุด
local afkOrder = newOrder()
addPageHead(afkTab, afkOrder, "กันหลุด", SUB_AFK)

local afkSec = addSection(afkTab, afkOrder, "กันหลุดเพราะ idle")
local afkSecOrd = newOrder()
addToggle(afkSec, afkSecOrd, {
	key = "afkOn",
	flag = "AfkOn",
	label = "ขยับเมาส์กันหลุด",
	desc = "ได้ผลเฉพาะตอนหน้าต่าง Roblox เป็นหน้าต่างที่อยู่หน้าสุด",
})
addSlider(afkSec, afkSecOrd, {
	key = "afkEvery",
	flag = "AfkEvery",
	label = "ขยับทุก",
	desc = "ขยับเมาส์ทุกกี่วินาที",
	min = 5,
	max = 120,
	step = 5,
})

-- ================================================================ หมวด 4: หมุน style
local spinOrder = newOrder()
addPageHead(spinTab, spinOrder, "หมุน style", SUB_SPIN)

local spinSec = addSection(spinTab, spinOrder, "หมุน style อัตโนมัติ")
local spinSecOrd = newOrder()
addToggle(spinSec, spinSecOrd, {
	key = "spinOn",
	flag = "SpinOn",
	label = "หมุน style อัตโนมัติ",
	desc = "เปิด = สคริปต์สั่งหมุนให้เองตอนที่ไม่ได้ชก | ปิด = ไม่หมุนเลย | การหมุนจริงทำงานใน style_spin.luau",
})
addDropdown(spinSec, spinSecOrd, {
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
addDropdown(spinSec, spinSecOrd, {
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
addDropdown(spinSec, spinSecOrd, {
	key = "spinRarity",
	flag = "SpinRarity",
	label = "ระดับที่อยากได้",
	desc = "ใช้ในโหมดระดับที่เลือกไว้ | Legendary 1% Shiny 0.015% หมุนนานมาก ตั้งเพดานครั้งไว้ด้วย",
	items = rarityItems,
})
addSlider(spinSec, spinSecOrd, {
	key = "spinMax",
	flag = "SpinMax",
	label = "หมุนมากที่สุดกี่ครั้ง",
	desc = "นับตั้งแต่เปิดสวิตช์ ครบแล้วหยุดเอง (ปิดแล้วเปิดใหม่เพื่อเริ่มนับใหม่)",
	min = 1,
	max = 500,
	step = 1,
})
addToggle(spinSec, spinSecOrd, {
	key = "spinLock",
	flag = "SpinLock",
	label = "ล็อกช่องเมื่อได้ของ",
	desc = "เปิด = ได้ของที่ต้องการแล้วสั่งล็อกช่องทันที กันการหมุนครั้งถัดไปทับ",
})
addToggle(spinSec, spinSecOrd, {
	key = "spinSkip",
	flag = "SpinSkip",
	label = "ข้ามอนิเมชันหมุน",
	desc = "เปิด = ไม่รออนิเมชันหมุน ประมาณ 0.6 วิ หมุนต่อทันที",
})
addToggle(spinSec, spinSecOrd, {
	key = "spinDump",
	flag = "SpinDump",
	label = "บันทึกข้อมูลร้านลง console",
	desc = "เปิด = พิมพ์ข้อมูลที่เซิร์ฟส่งมา ทุก 30 วิ ดูได้ที่หน้าต่าง log ของ Real",
})

-- ================================================================ handle กลาง + cleanup + ลูปตรวจรายชื่อ
local handle = {}
handle.Flags = Flags
-- เปิดหน้าจากโค้ดได้ เพราะ client นี้จำลองคลิกไม่ได้ (VirtualUser ไม่ส่ง input เข้าเกม)
handle.Window = win
handle.Tabs = { home = homeTab, farm = farmTab, quest = questTab, afk = afkTab, spin = spinTab }

local function unload()
	if unloaded then
		return
	end
	unloaded = true
	saving = false
	pcall(function()
		if _G.__farmUI == handle then
			_G.__farmUI = nil
		end
	end)
	pcall(function()
		win:Destroy()
	end)
	-- เก็บ ScreenGui ของ WindUI ทันที ไม่รอ task ของ win:Destroy (กันหน้าต่างซ้อนตอน reload เร็วๆ)
	-- เก็บเฉพาะของรอบนี้ ไม่งั้นตอน reload จะไปเผลอลบหน้าต่างของรอบใหม่ที่เพิ่งสร้าง
	pcall(function()
		for _, gui in ipairs(OWN_GUIS) do
			if gui then
				gui:Destroy()
			end
		end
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
	notify(text, hold)
end

_G.__farmUI = handle

if typeof(STATE) == "table" and type(STATE.onCleanup) == "function" then
	pcall(function()
		STATE.onCleanup(unload)
	end)
end

refreshPlayers(false)
win:SelectTab(homeTab.Index)

task.spawn(function()
	while not unloaded do
		if _G.__farmUiGen ~= myUiGen then
			unload()
			break
		end
		if typeof(STATE) == "table" and type(STATE.alive) == "function" and not STATE.alive() then
			unload()
			break
		end
		refreshPlayers(false)
		task.wait(1.5)
	end
end)
