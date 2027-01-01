-- Farm menu: one Rayfield window that starts/stops the boxing run and holds every knob that used to be
-- hardcoded at the top of the other three scripts. Settings live in _G.__farm (shared by every script in
-- this client), and each worker script reads that table while it loops, so moving a slider here changes
-- the farm without reloading anything. Defaults are the values the scripts already had, so the workers
-- still run correctly if this menu is never loaded.
--
-- One menu per client. ผู้ชนะ + knockdown ฝ่ายแพ้ ต้องตั้งเหมือนกันทั้งสองบัญชี เพราะ _G แยกกันคนละ process
-- Reload-safe: label farm_ui, plus a generation number in _G so a copy started by farm_boot also retires
-- (its label is different, so live-reload alone cannot stop it) and cleanup calls window:Unload().

local pl = game.Players.LocalPlayer
local players = game:GetService("Players")

local REFRESH = 1.5
local LOG_LINES = 8
local PROTECTED = { "Jollysome's Gift", "Festive Re-Roll", "Christmas Unusual" }

local cfg = _G.__farm or {}
_G.__farm = cfg
local DEFAULTS = {
	farmOn = true,
	requeue = true,
	-- ค่าเริ่มต้นต้องจบแมทแล้วได้กล่องสุ่มทุกครั้ง = ชกกับคนอื่นในเซิร์ฟจริง ไม่ตั้งผู้ชนะ ไม่จัดฉาก
	-- (ถ้าจะจับคู่ชกกับบัญชีตัวเอง 2 เครื่อง: ปิด "ชกกับคนอื่นในเซิฟ" แล้วเลือกผู้ชนะเอง)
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
	-- 5.0 = ขอบที่หมัดยังลงจริงจาก histogram (3.5-4.5 ลง 62%, เกิน 5.0 ลง 0-25%) ค่าเดิม 6.5 ต่อยอากาศ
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
	-- 3 ตัวเลือกใหม่ ปิดเป็นค่าเริ่มต้นทั้งหมด = ทำงานเหมือนเดิม
	pdHeavyOn = false,
	noTurtleOn = false,
	guardBreakOn = false,
	guardLights = 6,
	-- 2 ตัวเลือกใหม่จาก tip research ปิดเป็นค่าเริ่มต้น
	ultBreakOn = false,
	adrGateOn = false,
	-- v1.47 3 ตัวเลือกอ่านหลอดของคู่ชก ปิดเป็นค่าเริ่มต้นทั้งหมด = เหมือน v1.46
	guardMeterOn = false,
	pdMeterOn = false,
	stamMeterOn = false,
	-- v1.48 3 ตัวเลือกเลิกซ้ำท่าเดิม/สอย m1 ปิดเป็นค่าเริ่มต้นทั้งหมด = เหมือน v1.47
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
	-- หมุน style อัตโนมัติ (ไฟล์ style_spin.luau) ปิดเป็นค่าเริ่มต้น = ไม่หมุนเลย
	-- spinStyle เก็บ "คีย์ module" ของเกม (ไม่ใช่ชื่อที่โชว์บนหน้าจอ) เพราะเซิร์ฟรับคีย์นี้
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
if type(cfg.questSkip) ~= "table" then
	cfg.questSkip = {}
	for _, name in ipairs(PROTECTED) do
		cfg.questSkip[name] = true
	end
end

-- Bag state for the "กระเป๋า" tab below. Declared before the cleanup hook because cleanup must
-- disconnect the bridge listener, and Lua only sees locals declared earlier.
local BAG_REFRESH = 60
local bag = { text = "กำลังขอข้อมูลจากเกม...", dataAt = 0, lastReq = 0, ready = false, conn = nil, req = nil }
-- ของ HUD มุมบนขวา (สร้างทีหลังใน section "Bag") วางไว้ตรงนี้เพราะ onCleanup ต้องมองเห็น
local HUD = { gui = nil, lbl = nil, text = "", luckyLbl = nil, luckyShop = nil, luckyScanAt = -30 }
local function requestBag(force)
	if not bag.ready then
		return
	end
	if (not force) and os.clock() - bag.lastReq < BAG_REFRESH then
		return
	end
	bag.lastReq = os.clock()
	pcall(function()
		bag.req:Fire("InventoryWithGloves")
	end)
end

-- More than one copy of this file can run at once: farm_boot launches it with task.spawn, so a live-reload
-- under the garnfarm/farm_ui.luau label cannot tear that copy down (different label, its own STATE). The
-- generation number in _G is shared by every copy in this client, so an older copy leaves its own loop and
-- the stale window is unloaded here instead of stacking a second menu on screen.
local myUiGen = (_G.__farmUiGen or 0) + 1
_G.__farmUiGen = myUiGen
pcall(function()
	if _G.__farmUI then
		_G.__farmUI:Unload()
	end
end)

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
local window = Rayfield:CreateWindow({
	name = "Garn Farm",
	subtitle = "boxing " .. pl.Name,
	sidebarLayout = true,
	configuration = { autoSave = true, autoLoad = true, fileName = "GarnFarm_" .. pl.Name },
})

local saving = true
STATE.onCleanup(function()
	_G.__farmUI = nil
	saving = false
	pcall(function()
		window:Unload()
		if HUD.gui then
			HUD.gui:Destroy()
			HUD.gui, HUD.lbl = nil, nil
		end
		if bag.conn then
			bag.conn:Disconnect()
			bag.conn = nil
		end
	end)
end)

-- เซฟค่าลงไฟล์ garnfarm/cfg.txt ทุก 2 วิที่ค่าเปลี่ยน
-- เพราะโดนเปลี่ยนเซิร์ฟเวอร์ทีไร _G หายทั้งก้อน boxer_auto จะอ่านไฟล์นี้กลับตอนรันแบบไม่มีเมนู
-- (ถ้า executor ไม่มี writefile ก็ข้ามไป ใช้เมนูเหมือนเดิม)
local CFG_FILE = "garnfarm/cfg.txt"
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

-- ทางลัดสำหรับ script/ทดสอบ: _G.__farmUI:Get("FarmOn") อ่านค่า, _G.__farmUI:Set("FarmOn", false) สลับสวิตช์
-- (ห้ามใช้ .Flags.FarmOn:Set(...) — Rayfield เก็บ "ค่า" ไว้ใน Flags ไม่ใช่ element object และตารางนี้ถูก
-- เติมผ่าน metatable แบบ lazy จึง นับด้วย pairs ไม่ได้เลย เห็นเป็น 0 คีย์เสมอ)
_G.__farmUI = window

-- Farm ----------------------------------------------------------------------
local farmTab = window:CreateTab({ name = "Farm", icon = 84750991656135 })

farmTab:CreateSection({ name = "Start farm" })
farmTab:CreateToggle({
	name = "Start Farm",
	description = "เปิด = เดินขึ้นเวทีชกเรื่อยๆ ปิด = หยุดทันทีพร้อมคืนการควบคุมให้ตัวละคร",
	flag = "FarmOn",
	value = cfg.farmOn,
	callback = function(on)
		cfg.farmOn = on
	end,
})
farmTab:CreateToggle({
	name = "ชกแมทใหม่อัตโนมัติ",
	description = "ปิดแล้วจะชกแค่แมทเดียวจบ แล้วรอให้กด start ใหม่อีกครั้ง",
	flag = "Requeue",
	value = cfg.requeue,
	callback = function(on)
		cfg.requeue = on
	end,
})

farmTab:CreateSection({ name = "Setting แมท (มีผลตอนเริ่มแมทถัดไป)" })
local winnerBox = farmTab:CreateDropdown({
	name = "ผู้ชนะ",
	description = "ตั้งเหมือนกันทั้ง 2 เครื่อง (ค่านี้จำแยกกันคนละ client) | เลือก none = ไม่ต้องเลือกว่าใครชนะ ชกนัวกันจนจบแมท | ใช้ตอนปิด 'ชกกับคนอื่นในเซิฟ' (โหมด 2 บัญชี) เท่านั้น",
	flag = "Winner",
	options = {},
	value = cfg.winner,
	callback = function(name)
		if name then
			cfg.winner = name
		end
	end,
})
local playerSig = ""
local playerNames = {}
local function refreshPlayers(force)
	local names = {}
	for _, p in ipairs(players:GetPlayers()) do
		table.insert(names, p.Name)
	end
	table.sort(names)
	local sig = table.concat(names, ",")
	if (not force) and sig == playerSig then
		return
	end
	playerSig = sig
	playerNames = names
	-- "none" = ไม่ตั้งผู้ชนะ สองฝ่ายชกกันจริงจนเกมจบ (ต้องมีในตัวเลือก dropdown ถึงเลือกได้)
	winnerBox:Refresh({ "none", table.unpack(names) })
end
refreshPlayers()
winnerBox:Refresh(winnerBox.value)

-- ลูปข้างล่างไล่รีชื่อให้อัตโนมัติทุก 1.5 วิอยู่แล้ว ปุ่มนี้ไว้กดตอน dropdown ว่างหรือชื่อเพื่อนยังไม่มา
-- และไว้เช็คว่าบัญชีที่ตั้งเป็นผู้ชนะยังอยู่ในแมพจริง (ถ้าหลุดออกไป สกอร์จะไม่มีทางเป็นตามที่ตั้ง)
farmTab:CreateButton({
	name = "รีลิสต์ผู้เล่นในแมพ",
	description = "กดถ้ารายชื่อใน dropdown ผู้ชนะไม่ครบ",
	callback = function()
		refreshPlayers(true)
		local content = table.concat(playerNames, ", "):sub(1, 160)
		if cfg.winner ~= "none" then
			local here = false
			for _, name in ipairs(playerNames) do
				if name == cfg.winner then
					here = true
					break
				end
			end
			if not here then
				content = "ผู้ชนะที่ตั้งไว้ (" .. tostring(cfg.winner) .. ") ไม่ได้อยู่ในแมพนี้ | " .. content
			end
		end
		window:Notify({ title = "เจอ " .. #playerNames .. " คน", content = content })
	end,
})

farmTab:CreateToggle({
	name = "ชกกับคนอื่นในเซิฟ (ไม่ต้องจับคู่)",
	description = "เดินไปยืนเบาะตรงข้ามคนที่ขึ้นมาบนเวทีก่อน แล้วชกกันจริงจนเกมจบ | ไม่ฟังเมนูผู้ชนะ/Knockdown ที่ตั้งไว้ (อีกฝ่ายไม่ใช่คู่ซ้อม) | รอคนขึ้นเวที 180 วิ | เปิด PvP ให้เองถ้าเมนูเกมปิดไว้ | ตั้งแค่อีกเครื่องก็พอ | เปิดสวิตช์นี้แล้วเมนู ผู้ชนะ / Knockdown ที่ฝ่ายแพ้ต้องทำ / ผู้ชนะชนะ 100% / ฝ่ายแพ้ต่อยหนักจนครบโควตา / ตัวคูณจังหวะช้าตอนประคอง จะไม่มีผล",
	flag = "Solo",
	value = cfg.solo,
	callback = function(on)
		cfg.solo = on
	end,
})
farmTab:CreateToggle({
	name = "หมดแรงแล้วถอยพัก (เดินเข้าเดินออก)",
	description = "หยุดชกอัตโนมัติตอนพลังเราเหลือต่ำกว่า 35 เสมอ (ปิดสวิตช์นี้ก็หยุด) เพราะ dash หลบต้องเหลือพลังอย่างน้อย 25 | เปิดสวิตช์นี้เพิ่ม = ถ้าพลังต่ำกว่า 35 และกำลังโดนรัว จะถอยเฉียงออกให้ห่าง 9 ยืนพักขั้นต่ำ 2.5 วิ (สูงสุด 8 วิ) แล้วเดินกลับเข้าไปชกใหม่ วัดจริงพลังฟื้นกลับเต็มในราว 1 วิ | โหมดนัวจะไม่ถอย เพราะเน้นปิดแมทไว",
	flag = "RetreatOn",
	value = cfg.retreatOn,
	callback = function(on)
		cfg.retreatOn = on
	end,
})
farmTab:CreateSlider({
	name = "Knockdown ที่ฝ่ายแพ้ต้องทำ",
	description = "ฝ่ายแพ้ต้องต่อยให้ลงเท่านี้ก่อน (สกอร์จะจบ 3-เลขนี้) ช่วงรอ มันกับฝ่ายชนะจะชกเบาๆ ประคองกันอยู่ ทั้งคู่ไม่ยืนนิ่ง | ใช้ตอนปิด 'ชกกับคนอื่นในเซิฟ' (โหมด 2 บัญชี) เท่านั้น",
	flag = "LoserKd",
	range = { 0, 2 },
	increment = 1,
	value = cfg.loserKd,
	callback = function(v)
		cfg.loserKd = v
	end,
})
farmTab:CreateToggle({
	name = "ทำจังหวะแบบคน",
	description = "เปิด = ชก 2-3 หมัด/วินาที จังหวะสุ่ม มีพักเป็นชุด มี reaction ช้า 0.1-0.24 วิ และหลุดรับหมัดบ้าง ปิด = ชกตามค่าหนาระหว่างหมัดเป๊ะๆ (stats ในเกมจะดูไม่เป็นคน)",
	flag = "HumanOn",
	value = cfg.humanOn,
	callback = function(on)
		cfg.humanOn = on
	end,
})
farmTab:CreateToggle({
	name = "โหมดนัว จบแมทให้ไวที่สุด",
	description = "ไม่ต้องมีผู้ชนะที่ตั้งไว้ ไม่มีฝ่ายประคองสกอร์ ไล่ชกกันจริงทั้งคู่ | 150 วิแรกยังถ่วงจังหวะไว้ (พักยาวกว่า) กันแมทจบเร็วเกิน เพราะเร็วไป stats จะดูไม่เป็นคน ตั้งแต่ v1.30 ถ้าเป็นโหมดชกกับคนอื่นในเซิฟ หมัดหนักใช้ได้เลยตั้งแต่ลูกแรก และค้างการ์ดสั้นลงเหลือ 0.5 วิ | ข้อควรระวัง: เปิดสวิตช์นี้แล้วสไลเดอร์ หมัด/วินาทีเฉลี่ย จะไม่มีผล",
	flag = "FastOn",
	value = cfg.fastOn,
	callback = function(on)
		cfg.fastOn = on
	end,
})
farmTab:CreateToggle({
	name = "ผู้ชนะชนะ 100%",
	description = "ใช้ได้ตอนตั้งผู้ชนะจริง (ไม่ใช่ none) — ฝ่ายที่ต้องแพ้จะทำ knockdown ได้แค่ 2 แล้วหยุดชกหยุดกัน ยืนให้เขาปิดแมทที่ 3-2 | ใช้ตอนปิด 'ชกกับคนอื่นในเซิฟ' (โหมด 2 บัญชี) เท่านั้น",
	flag = "LockOn",
	value = cfg.lockOn,
	callback = function(on)
		cfg.lockOn = on
	end,
})
farmTab:CreateToggle({
	name = "ฝ่ายแพ้ต่อยหนักจนครบโควตา",
	description = "เปิด = ฝ่ายที่ต้องทำ knockdown ส่งหมัดหนัก (m2) กว่าจะครบโควตาใช้เวลาน้อยลงมาก แมทจึงจบเร็วขึ้น ปิด = ใช้หมัดเบาเหมือนเวอร์ชันเก่า | ใช้ตอนปิด 'ชกกับคนอื่นในเซิฟ' (โหมด 2 บัญชี) เท่านั้น",
	flag = "LoserHeavy",
	value = cfg.loserHeavy,
	callback = function(on)
		cfg.loserHeavy = on
	end,
})
farmTab:CreateSlider({
	name = "ตัวคูณจังหวะช้าตอนประคอง",
	description = "ตอนรอให้อีกฝ่ายทำ knockdown ครบ ผู้ชนะจะชกช้าลงเท่านี้ (1 = ไม่ช้าเลย, ค่าน้อย = แมทจบเร็วขึ้น, ค่ามาก = สกอร์ค่อยๆ เคลื่อนดูเนียนกว่า) ค่าเก่า 12 ใช้เวลา ~6.5 นาที/แมท | ใช้ตอนปิด 'ชกกับคนอื่นในเซิฟ' (โหมด 2 บัญชี) เท่านั้น",
	flag = "EaseMul",
	range = { 1, 14 },
	increment = 1,
	value = cfg.easeMul,
	callback = function(v)
		cfg.easeMul = v
	end,
})
farmTab:CreateSlider({
	name = "ระยะชก",
	flag = "PunchRange",
	range = { 3, 10 },
	increment = 0.5,
	suffix = " studs",
	value = cfg.punchRange,
	callback = function(v)
		cfg.punchRange = v
	end,
})
farmTab:CreateSlider({
	name = "หนาระหว่างหมัด",
	description = "น้อย = หมัดถี่ แต่ถ้าเน็ตหนืดจะส่งไม่ทัน",
	flag = "FireGap",
	range = { 0.03, 0.5 },
	increment = 0.01,
	suffix = " วิ",
	value = cfg.fireGap,
	callback = function(v)
		cfg.fireGap = v
	end,
})
farmTab:CreateSlider({
	name = "หมัด/วินาทีเฉลี่ย",
	description = "ชกเป็นชุดแล้วพักให้ความถี่เฉลี่ย (นับรวมทั้งแมท รวมช่วงพัก) เท่านี้ | คนจริงวัดได้ 0.67-0.69 ตั้ง 0.7 | ต่ำกว่า 0.5 ไม่ได้ เพราะต้องยืนเฉยนานเกิน ไม่ดูเป็นคน | ตัวเลข 2-3 หมัด/วินาทีของสวิตช์ทำจังหวะแบบคนคือความถี่ตอนปล่อยหมัดเป็นชุด ไม่ใช่ค่าเฉลี่ยนี้ | ไม่มีผลตอนเปิดโหมดนัว",
	flag = "PunchRate",
	range = { 0.5, 1 },
	increment = 0.05,
	suffix = " หมัด/วิ",
	value = cfg.punchRate,
	callback = function(v)
		cfg.punchRate = v
	end,
})
farmTab:CreateSlider({
	name = "เลขเวที",
	flag = "RingId",
	range = { 1, 4 },
	increment = 1,
	value = cfg.ringId,
	callback = function(v)
		cfg.ringId = v
	end,
})
farmTab:CreateToggle({
	name = "เดินไปเวทีที่ใกล้ที่สุด",
	description = "เปิด = ทุกรอบที่จะขึ้นเวที วัดระยะจากตัวละครจริงแล้วเลือกเวทีที่ใกล้สุด (ข้ามช่อง เลขเวที) | ปิด = ใช้ช่อง เลขเวที เหมือนเดิมเป๊ะ | ในเซิร์ฟจริงมี 13 เวที ทั้งที่เมนูนี้เลือกได้แค่ 1-4",
	flag = "RingNearest",
	value = cfg.ringNearest,
	callback = function(on)
		cfg.ringNearest = on
	end,
})

farmTab:CreateToggle({
	name = "เซิร์ฟไม่มีคนชก ให้ข้ามเซิร์ฟเอง",
	description = "เปิด (ค่าเริ่มต้น) = เดินหาแมทไม่สำเร็จหลายรอบติด (ดูช่อง จำนวนรอบก่อนข้ามเซิร์ฟ รอบละรอ 180 วิ) จะ Teleport ไปเซิร์ฟอื่นเอง แล้วฟาร์มกลับมาทำงานต่อเอง | ปิด = นั่งรออยู่ในเซิร์ฟเดิม | ใช้ได้เฉพาะโหมด ชกกับคนอื่นในเซิฟ ถ้าปิดสวิตช์นั้นอยู่จะข้ามเซิร์ฟให้ไม่ได้ (โหมด 2 บัญชีต้องอยู่เซิร์ฟเดียวกัน)",
	flag = "HopOn",
	value = cfg.hopOn,
	callback = function(on)
		cfg.hopOn = on
	end,
})
farmTab:CreateSlider({
	name = "จำนวนรอบก่อนข้ามเซิร์ฟ",
	description = "นับรอบที่เดินหาแมทไม่สำเร็จติดกัน พอครบเท่านี้จึงข้ามเซิร์ฟ (ค่าเริ่มต้น 2) | ตั้งน้อย = หนีเซิร์ฟแห้งไว แต่เสี่ยงเจอเซิร์ฟที่แย่กว่า | ตั้งมาก = อดทนรอคนเข้าเซิร์ฟเดิมเพิ่ม | มีผลตั้งแต่รอบถัดไป",
	flag = "HopAfter",
	range = { 1, 6 },
	increment = 1,
	suffix = " รอบ",
	value = cfg.hopAfter,
	callback = function(v)
		cfg.hopAfter = v
	end,
})

-- ของที่ทำได้ตอนชก (เกมสุ่มกล่องรางวัลให้หลังจบแมท script นับให้ในแท็บ Status)
farmTab:CreateSection({ name = "ระหว่างชก (ปรับแล้วเริ่มใช้ตั้งแต่แมทถัดไป)" })
farmTab:CreateToggle({
	name = "M1 รัว",
	description = "เปิด = ต่อยหมัดเบาถี่ๆ ตลอด ปิด = สลับหนักเบา (หมัดหนักเร็วกว่าแต่หนืดกว่า)",
	flag = "M1",
	value = cfg.m1,
	callback = function(on)
		cfg.m1 = on
	end,
})
farmTab:CreateToggle({
	name = "ยกการ์ดกันหมัด",
	description = "ยกตอนอีกฝ่ายเหวี่ยงหมัดเท่านั้น ปล่อยก่อนชกทุกครั้ง (ตอนยกการ์ดเกมไม่รับหมัดเรา) พลังการ์ดใกล้หมดจะปล่อยกันการ์ดแตก",
	flag = "GuardOn",
	value = cfg.guardOn,
	callback = function(on)
		cfg.guardOn = on
	end,
})
farmTab:CreateToggle({
	name = "ไม่ค้างการ์ดหลังโดนหมัด",
	description = "เปิด = กันเฉพาะตอนมีหมัดจะถึงจริง ไม่ค้างการ์ดครึ่งวินาทีหลังโดน จึงชกกลับได้ทันที | ปิด = เหมือนเดิม | มีผลตั้งแต่แมทถัดไป",
	flag = "NoTurtleOn",
	value = cfg.noTurtleOn,
	callback = function(on)
		cfg.noTurtleOn = on
	end,
})
farmTab:CreateToggle({
	name = "dash หลบหมัด + สวนทันที",
	description = "รออีกฝ่ายเหวี่ยงก่อน พอเกมเปิดหน้าต่างหลบ (IncomingDodgeOpens/Closes กว้าง ~0.13 วิ) "
		.. "จะ dash ตามทิศที่เกมบอก แล้วตามด้วยหมัดสวนทันทีไม่ต้องรอจังหวะ",
	flag = "DashOn",
	value = cfg.dashOn,
	callback = function(on)
		cfg.dashOn = on
	end,
})
farmTab:CreateToggle({
	name = "หมัดหนักฟรีหลังหลบเนียน",
	description = "เปิด = หลบเนียนแล้วสวนด้วยหมัดหนักทันที ไม่สุ่มเป็นเบา (ระหว่างถ่วงจังหวะยังไม่ใช้) | ปิด = เหมือนเดิม | มีผลตั้งแต่แมทถัดไป",
	flag = "PdHeavyOn",
	value = cfg.pdHeavyOn,
	callback = function(on)
		cfg.pdHeavyOn = on
	end,
})
farmTab:CreateToggle({
	name = "counter สวนหมัด",
	description = "ส่งหมัดทันทีที่หน้าต่างสวนของอีกฝ่ายเปิด ไม่ต้องรอจังหวะปกติ",
	flag = "CounterOn",
	value = cfg.counterOn,
	callback = function(on)
		cfg.counterOn = on
	end,
})
farmTab:CreateToggle({
	name = "feint หมัดหลอก",
	description = "ลูกเปิดชุดใหม่ ๆ เป็น m1 เสมอ (ยกเว้นตอนเขา stun หรือยกการ์ด) แล้วตาม m2 ตอนหน้าต่าง TimeForFeint "
		.. "ยังเปิดอยู่ อีกฝ่ายเห็นเป็น yap แต่ลงเป็นหมัดหนัก",
	flag = "FeintOn",
	value = cfg.feintOn,
	callback = function(on)
		cfg.feintOn = on
	end,
})
farmTab:CreateToggle({
	name = "ตีเบาลดการ์ดก่อนต่อยหนัก",
	description = "เปิด = ตอนเขายกการ์ด จะต่อยเบาให้ลงก่อนจนครบจำนวนที่ตั้ง แล้วค่อยออกหมัดหนัก (ตามกติกาเกม: เบาใช้ลดการ์ด หนักไว้ปิดชุดและทำ damage ที่รักษาไม่ได้) | ปิด = สอยหนักใส่การ์ดทันทีเหมือนเดิม | มีผลตั้งแต่แมทถัดไป",
	flag = "GuardBreakOn",
	value = cfg.guardBreakOn,
	callback = function(on)
		cfg.guardBreakOn = on
	end,
})
farmTab:CreateSlider({
	name = "เบาที่ลงก่อนสอยหนัก (ลูก)",
	description = "ตัวเลขยังไม่เคยวัดในเกมว่าต้องเบากี่ลูกถึงการ์ดพัง ค่าเริ่มต้น 6 = สอยหนักช้าที่สุด (หนักไม่ไปโดนการ์ดเต็มบ่อย) ลองตั้ง 1-6 ได้ | ใช้กับสวิตช์ 'ตีเบาลดการ์ดก่อนต่อยหนัก' เท่านั้น",
	flag = "GuardLights",
	range = { 1, 6 },
	increment = 1,
	suffix = " ลูก",
	value = cfg.guardLights,
	callback = function(v)
		cfg.guardLights = v
	end,
})
farmTab:CreateToggle({
	name = "กดอันติตอนการ์ดเขาพัง",
	description = "เปิด = พอเกมเขียน BlockBroken ไว้บนตัวเขา (การ์ดพัง) กดอันติทันทีตามที่คลิปแนะนำ (อันติลงตอนการ์ดพัง = ไม่ถูกบล็อก) | ปิด = กดตามเลือดตัวเองเหมือนเดิม | มีผลตั้งแต่แมทถัดไป",
	flag = "UltBreakOn",
	value = cfg.ultBreakOn,
	callback = function(on)
		cfg.ultBreakOn = on
	end,
})
farmTab:CreateToggle({
	name = "งดหมัดหนักฟรีตอน adrenaline ต่ำ",
	description = "เปิด = หลังหลบเนียน ถ้าหลอด adrenaline ต่ำกว่าครึ่ง ยิงหมัดเบาแทนหมัดหนักฟรี (หมัดหนักตอนหลอดไม่เต็มคือ damage ที่เขารักษาคืนได้ เกมลดให้ตามหลอด) | ปิด = ยิงหมัดหนักฟรีเสมอเหมือนเดิม | ใช้กับ 'หมัดหนักฟรีหลังหลบเนียน' | มีผลตั้งแต่แมทถัดไป",
	flag = "AdrGateOn",
	value = cfg.adrGateOn,
	callback = function(on)
		cfg.adrGateOn = on
	end,
})
farmTab:CreateToggle({
	name = "อ่านหลอดการ์ดอีกฝ่าย (Guard)",
	description = "เปิด = ถ้าหลอดการ์ดเขาเหลือ 3 ใน 10 หรือน้อยกว่า เราจะเร่งชกและสอยหนัก (วัดสด: หมัดเบาที่โดนการ์ดลดหลอด ~4 หมัดหนัก ~12-16 จากหลอดเต็มราว 43 = เหลือ 30% แปลว่าอีกราว 3 หมัดเบาการ์ดพัง ไม่ได้พังด้วยหมัดเดียว); ปิด = เหมือนเดิม; ถ้าเกมไม่ส่งข้อมูลมาจะข้ามเอง; มีผลตั้งแต่แมทถัดไป",
	flag = "GuardMeterOn",
	value = cfg.guardMeterOn,
	callback = function(on)
		cfg.guardMeterOn = on
	end,
})
farmTab:CreateToggle({
	name = "อ่านหลอด PD สองฝ่าย",
	description = "เปิด = ถ้าหลอด PD เขาต่ำกว่า 30 เขาหลบเนียนไม่ได้ ให้รัวใส่ทันที; และถ้าหลอดเราต่ำกว่า 30 จะไม่เสีย dash กับช่องหลบเปล่าๆ; ปิด = เหมือนเดิม; มีผลตั้งแต่แมทถัดไป",
	flag = "PdMeterOn",
	value = cfg.pdMeterOn,
	callback = function(on)
		cfg.pdMeterOn = on
	end,
})
farmTab:CreateToggle({
	name = "อ่านหลอดพลังอีกฝ่าย",
	description = "เปิด = ถ้าหลอดพลังเขาต่ำกว่า 25 เขา dash หนีไม่ได้ ให้เร่งรัวหมัดหนัก; ปิด = เหมือนเดิม; มีผลตั้งแต่แมทถัดไป",
	flag = "StamMeterOn",
	value = cfg.stamMeterOn,
	callback = function(on)
		cfg.stamMeterOn = on
	end,
})
farmTab:CreateToggle({
	name = "เลิกซ้ำท่าเดิม (m2/feint)",
	description = "เปิด = จำกัด m2 กับ feint รวมกันไม่เกิน 2 ลูก และ feint ไม่เกิน 1 ลูก ใน 8 ลูกหลังสุด เว้นหมัดหนักติดกัน 1.2 วิ และ feint ติดกัน 2.5 วิ แล้วสุ่มหมัดหนักแค่ 12% (ของเดิม 25%) เพื่อไม่ให้อีกฝ่ายอ่านท่าเดิมออก; ปิด = เหมือนเดิม; มีผลตั้งแต่แมทถัดไป",
	flag = "MixOn",
	value = cfg.mixOn,
	callback = function(on)
		cfg.mixOn = on
	end,
})
farmTab:CreateToggle({
	name = "หลบเนียนแล้วสอย m1",
	description = "เปิด = หลังหลบเนียน สอยด้วยหมัดเบา m1 แทนหมัดหนักฟรี (เบากว่า เร็วกว่า แลกหมัดแล้วเจ็บน้อยกว่า); ปิด = เหมือนเดิม; ถ้าเปิดคู่กับ หมัดหนักฟรีหลังหลบเนียน ตัวนี้ชนะ; มีผลตั้งแต่แมทถัดไป",
	flag = "PdM1On",
	value = cfg.pdM1On,
	callback = function(on)
		cfg.pdM1On = on
	end,
})
farmTab:CreateToggle({
	name = "สอยตอนอีกฝ่าย dash",
	description = "เปิด = เห็นอีกฝ่าย dash แล้วสอย m1 ตอน dash ใกล้จบ หน้าต่างมาจากค่า DashClearTime ที่เกมเขียนไว้ล่วงหน้าเอง: ยิงก่อนจบ 0.16 วิ ถึงหลังจบ 0.30 วิ (วัดสด 2026-12-31: เกมบอกเวลาจบ dash ล่วงหน้า 0.07-0.32 วิ); ปิด = เหมือนเดิม; มีผลตั้งแต่แมทถัดไป",
	flag = "DashPunishOn",
	value = cfg.dashPunishOn,
	callback = function(on)
		cfg.dashPunishOn = on
	end,
})
farmTab:CreateToggle({
	name = "เช็คระยะก่อนต่อย (lag จริง 0.45 วิ)",
	description = "เปิด = ก่อนส่งหมัด วัดระยะที่อีกฝ่ายจะถอยออกไปด้วยเวลาจริงตั้งแต่สั่งจนหมัดลง (probe จอ KAT ที่ระยะชก 5.0 วัดได้เฉลี่ย 0.42 วิ n=40 max 0.93 ไม่ใช่ 0.15 ที่ตั้งไว้เดิม) แล้วเกลี่ยความเร็วถอยด้วยค่าเฉลี่ย ถ้า proj ยังพ้นขอบระยะ = ไม่ส่งหมัดลูกนั้น; ปิด = ใช้ 0.15 แบบเดิม; มีผลตั้งแต่แมทถัดไป",
	flag = "ReachGateOn",
	value = cfg.reachGateOn,
	callback = function(on)
		cfg.reachGateOn = on
	end,
})
farmTab:CreateToggle({
	name = "ต่อยต่อทันทีหลังหมัดลง",
	description = "เปิด = พอหมัดก่อนหน้าลงจริง รีบส่งลูกถัดไปทันที ไม่รอจังหวะที่ตั้งไว้ตอนยิงลูกก่อน (เดิมรอช้าไปหนึ่งลูก); ปิด = เหมือนเดิมทุกประการ; มีผลตั้งแต่แมทถัดไป",
	flag = "ChainOn",
	value = cfg.chainOn,
	callback = function(on)
		cfg.chainOn = on
	end,
})
farmTab:CreateToggle({
	name = "ถอยพักสั้นลง (ยืนใกล้ขึ้น)",
	description = "ตอนพลังหมดจะถอยไปพัก: เดิมถอยจนห่าง 9 แล้วหยุดพักอย่างน้อย 2.5 วิ | เปิด = ถอยแค่พ้นระยะหมัด +1 แล้วหยุด, พักอย่างน้อย 1.2 วิ "
		.. "=(เวลาที่ยืนไกลเกินระยะหายไป แต่เสี่ยงโดนตีระหว่างพักมากขึ้น เพราะโดนตีแล้วการฟื้นพลังเริ่มใหม่) | ปิด = เหมือนเดิมทุกประการ | มีผลตั้งแต่แมทถัดไป",
	flag = "WearyNearOn",
	value = cfg.wearyNearOn,
	callback = function(on)
		cfg.wearyNearOn = on
	end,
})
farmTab:CreateToggle({
	name = "กดอันติ (ปุ่ม Q)",
	description = "อันติ = TryPunch IsUltimate เกมยอมให้กดตอนพลังครบ 100",
	flag = "UltOn",
	value = cfg.ultOn,
	callback = function(on)
		cfg.ultOn = on
	end,
})
farmTab:CreateSlider({
	name = "เลือดตัวเอง % ที่กดอันติ",
	description = "กด Q ตอนเลือดเราเหลือเท่านี้ (ยิ่งน้อยยิ่งรอเสียนาน) และห้าม dash หลบอันติทุกครั้ง",
	flag = "UltHp",
	range = { 5, 90 },
	increment = 5,
	suffix = " %",
	value = cfg.ultHp,
	callback = function(v)
		cfg.ultHp = v
	end,
})

-- Boost FPS -----------------------------------------------------------------
-- ต้องอยู่หลังไฟล์อื่นเพราะ fps_boost.luau ยังไม่ถูกโหลดตอนบรรทัดนี้รัน ค่า default อยู่ใน DEFAULTS ข้างบน
farmTab:CreateSection({ name = "ภาพ/ความเร็วหน้าต่าง (ไม่เกี่ยวกับการชก)" })
farmTab:CreateToggle({
	name = "boost FPS (ลบ effect, แสง, เมฆ, texture)",
	description = "ลบของกิน GPU ที่ไม่ใช่เกมเพลย์ในหน้าต่างนี้ ผลเฉพาะ client = rejoin แล้วกลับมาปกติ "
		.. "ของที่ลบไปแล้วคืนไม่ได้ทันที ถ้าภาพมืด/งงให้ปิดสวิตช์แล้ว rejoin ตัวเลข fps เขียนไว้ใน stats_ชื่อ.txt (บรรทัด FPS)",
	flag = "FpsOn",
	value = cfg.fpsOn,
	callback = function(on)
		cfg.fpsOn = on
	end,
})

-- Quests --------------------------------------------------------------------
local questTab = window:CreateTab({ name = "Quest", icon = 93364949241311 })

questTab:CreateSection({ name = "Auto claim" })
questTab:CreateToggle({
	name = "กดรับเควสต์อัตโนมัติ",
	flag = "QuestOn",
	value = cfg.questOn,
	callback = function(on)
		cfg.questOn = on
	end,
})
questTab:CreateSlider({
	name = "เวลาเว้นแต่ละรอบ",
	flag = "QuestScan",
	range = { 5, 120 },
	increment = 5,
	suffix = " วิ",
	value = cfg.questScan,
	callback = function(v)
		cfg.questScan = v
	end,
})
questTab:CreateSection({ name = "เควสต์ที่ห้ามกดรับ (เก็บไว้กดเอง)" })
for _, name in ipairs(PROTECTED) do
	questTab:CreateToggle({
		name = "ข้าม " .. name,
		description = "เปิดไว้ = สคริปต์จะไม่กดรับเควสต์นี้",
		flag = "Keep_" .. name,
		value = cfg.questSkip[name] ~= false,
		callback = function(keep)
			cfg.questSkip[name] = keep
		end,
	})
end

-- Bag -------------------------------------------------------------------------
-- The game answers a "RequestInventory" BridgeNet2 bridge call by pushing the whole bag on the
-- "UpdateInventory" bridge (this is exactly what the shop's Owned tab does). The payload is a
-- Bitbuffer: int32 item count, then per item a wire name and a UUID. One token is one entry, so
-- counting entries per crate gives the stack size. Measured live 2026-12-29 on dog498765320:
-- Jolly2024 = FROST TOKEN x18, Halloween2026 = HAUNT TOKEN x8, Valentines2026 = HEART TOKEN x5.
-- Only pushes with a1[2] == nil are full snapshots; a1[2] ~= nil is a single-item delta.
local bagTab = window:CreateTab({ name = "กระเป๋า", icon = 85925158736685 })
bagTab:CreateSection({ name = "โทเคนในกระเป๋า" })
local bagText = bagTab:CreateText({ name = "bag", text = bag.text })
bagTab:CreateButton({
	name = "อัปเดตตอนนี้",
	description = "ขอรายการของจากเซิร์ฟใหม่ (เป็นการขอเดียวกับที่แท็บ Owned ของร้านถุงมือทำ)",
	callback = function()
		requestBag(true)
	end,
})

task.spawn(function()
	local ok, err = pcall(function()
		local RS = game:GetService("ReplicatedStorage")
		local BN = require(game:GetService("ReplicatedFirst"):WaitForChild("BridgeNet2", 10))
		local BB = require(RS:WaitForChild("Bitbuffer", 10))
		local CTH = require(RS.Modules:WaitForChild("CrateTokenHelper", 10))
		bag.req = BN.ReferenceBridge("RequestInventory")
		bag.conn = BN.ReferenceBridge("UpdateInventory"):Connect(function(a1)
			if a1[2] ~= nil then
				return
			end
			local okd, res = pcall(function()
				local b = BB(a1[1])
				local counts = {}
				for _ = 1, b.readInt32() do
					local nm = b.readString()
					b.readString()
					local okp, _, crate = pcall(function()
						return CTH.ParseWireName(nm)
					end)
					if okp and crate ~= nil then
						local key = tostring(crate)
						counts[key] = (counts[key] or 0) + 1
					end
				end
				local lines = {}
				local total = 0
				for crate, c in pairs(counts) do
					local oki, info = pcall(function()
						return CTH.GetTokenInfo(crate)
					end)
					local label = if oki and type(info) == "table" then tostring(info.DisplayName) else crate
					lines[#lines + 1] = label .. " x" .. c
					total += c
				end
				table.sort(lines)
				bag.lines = lines
				bag.total = total
				bag.counts = counts
				return if #lines > 0 then table.concat(lines, "   |   ") else "ยังไม่มีโทเคนในกระเป๋า"
			end)
			if okd then
				bag.text = res
				bag.dataAt = os.clock()
				-- นาฬิกาจริง ณ ตอนที่ snapshot แรกมาถึง ใส่ไว้ตรงนี้เพื่อให้ค่าที่ต่อท้ายข้อความ
				-- เปลี่ยนเฉพาะตอนที่มีข้อมูลใหม่จริง (เดิมไปเรียก os.date ในลูป = เปลี่ยนทุก 1.5 วิ)
				bag.dataAtText = os.date("%H:%M:%S")
			end
		end)
		bag.ready = true
		requestBag(true)
	end)
	if not ok then
		bag.text = "เชื่อมต่อโมดูลกระเป๋าของเกมไม่ได้: " .. tostring(err):sub(1, 140)
	end
end)

-- HUD มุมบนขวา -----------------------------------------------------------------
-- ตัวเลขโทเคนใช้ snapshot เดียวกับแท็บ "กระเป๋า" (ไม่ยิง RequestInventory ซ้ำ) ส่วน lucky crate
-- อ่านจาก label ของหน้าร้านที่เกมเขียนเอง "LUCKY CRATES: n" — วัดสด 12-29 03:00 จอ dog: snapshot
-- ทั้งใบมีแค่ CrateToken/Emote/StreetCamera/TempStyleToken ไม่มี lucky crate อยู่ในกระเป๋าเลย
-- ตำแหน่งเว้นจากขอบขวา 196px เพราะ leaderboard Roblox ยืนตรงนั้น (StarterGui playerList = true)
local function hudLabel()
	if HUD.lbl and HUD.lbl.Parent then
		return HUD.lbl
	end
	local core = game:GetService("CoreGui")
	local stale = core:FindFirstChild("GarnHud")
	if stale then
		stale:Destroy()
	end
	local sg = Instance.new("ScreenGui")
	sg.Name = "GarnHud"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 1000
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0, 180, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.AnchorPoint = Vector2.new(1, 0)
	lbl.Position = UDim2.new(1, -196, 0, 6)
	lbl.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
	lbl.BackgroundTransparency = 0.4
	lbl.BorderSizePixel = 0
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.TextSize = 15
	lbl.Font = Enum.Font.GothamBold
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Top
	lbl.Text = "โทเคน: กำลังขอข้อมูลจากเกม..."
	lbl.Parent = sg
	sg.Parent = core
	-- จอนี้เกมซ่อน topbar ทำให้จุด (0,0) ของ ScreenGui อยู่เหนือขอบบน viewport ราว 58px
	-- (วัดสด CoreGui.GarnHud จอ dog 03:00: AbsolutePosition.Y = -52 ทั้งที่ตั้ง offset 6)
	-- เลยคำนวณ offset ย้อนจากตำแหน่งที่วัดได้จริง จะได้ติดขอบบน viewport ทุกจอโดยไม่ทับ topbar
	lbl.Position = UDim2.new(1, -196, 0, 6 + (6 - lbl.AbsolutePosition.Y))
	HUD.gui, HUD.lbl = sg, lbl
	return lbl
end

-- TTL สแกนหา label "LUCKY CRATES:" ของหน้าร้านถุงมือ ของแพงจริงคือ FindFirstChild(..., true) ที่ต้อง
-- เดินทั้ง PlayerGui (ร้านเป็น GUI ชั่วคราวที่เกมสร้าง/ลบตลอด) จึง cache ตัวร้านไว้สแกนเฉพาะ subtree
-- HUD.luckyScanAt ตั้งต้น -30 เพื่อให้รอบแรกที่เมนูเปิดยังสแกนทันที ไม่ต้องรอ TTL เหมือนเดิม
local LUCKY_SCAN = 10 -- เจอร้านแล้ว: GetDescendants ในร้านถูกกว่ามาก คง 10 วิไว้ให้เลขไวเหมือนเดิม
local LUCKY_SCAN_MISS = 30 -- ไม่เจอร้าน: ให้ค่าเดิมค้างได้นานขึ้น ไม่ต้องเดินทั้ง PlayerGui ถี่ ๆ

local function luckyCount()
	if HUD.luckyLbl and not HUD.luckyLbl.Parent then
		HUD.luckyLbl = nil
	end
	if HUD.luckyShop and not HUD.luckyShop.Parent then
		HUD.luckyShop = nil
	end
	local scanGap = if HUD.luckyShop then LUCKY_SCAN else LUCKY_SCAN_MISS
	if not HUD.luckyLbl and os.clock() - HUD.luckyScanAt > scanGap then
		HUD.luckyScanAt = os.clock()
		-- ใช้ร้านที่ cache ไว้ก่อน ถ้าเกมเปลี่ยน tree จน cache หมด Parent ก็กลับไปหาแบบ recursive เดิม
		local shop = HUD.luckyShop
		if not shop then
			local pg = pl:FindFirstChildOfClass("PlayerGui")
			shop = pg and pg:FindFirstChild("GloveShop", true)
			HUD.luckyShop = shop
		end
		for _, d in ipairs(shop and shop:GetDescendants() or {}) do
			if d:IsA("TextLabel") and d.Text:find("^LUCKY CRATES:") then
				HUD.luckyLbl = d
				break
			end
		end
	end
	if not HUD.luckyLbl then
		return nil
	end
	return tonumber((HUD.luckyLbl.Text:match("(%d+)")))
end

local function drawHud()
	local lines = { "โทเคนในกระเป๋า" }
	for _, l in ipairs(bag.lines or {}) do
		lines[#lines + 1] = (l:gsub(" TOKEN", ""))
	end
	if #lines == 1 then
		lines[2] = "ยังไม่มีโทเคน"
	end
	lines[#lines + 1] = "รวม " .. tostring(bag.total or 0)
	lines[#lines + 1] = "LUCKY CRATE: " .. tostring(luckyCount() or "-")
	local t = table.concat(lines, "\n")
	if t ~= HUD.text then
		HUD.text = t
		hudLabel().Text = t
	end
end

-- Anti-AFK ------------------------------------------------------------------
local afkTab = window:CreateTab({ name = "Anti-AFK", icon = 100604009889706 })

afkTab:CreateSection({ name = "กันหลุดเพราะ idle" })
afkTab:CreateToggle({
	name = "ขยับเมาส์กันหลุด",
	description = "ได้ผลเฉพาะตอนหน้าต่าง Roblox เป็นหน้าต่างที่อยู่หน้าสุด",
	flag = "AfkOn",
	value = cfg.afkOn,
	callback = function(on)
		cfg.afkOn = on
	end,
})
afkTab:CreateSlider({
	name = "ขยับทุก",
	flag = "AfkEvery",
	range = { 5, 120 },
	increment = 5,
	suffix = " วิ",
	value = cfg.afkEvery,
	callback = function(v)
		cfg.afkEvery = v
	end,
})

-- Style spin ----------------------------------------------------------------
-- หมุนสุ่ม style ในร้านจนได้ของที่ตั้ง (style_spin.luau เป็นคนทำงาน)
-- v1.2: ใช้ "คีย์ module" ของเกม ไม่ใช่ข้อความบนหน้าจอ เพราะคีย์นั้นคือค่าที่เซิร์ฟเวอร์
-- ตรวจใน TrySpin (เช่น Takamura = Slugger Style, EagleR = Eagle Style, Date = Corkscrew Style)
-- ปกติอ่านตารางสดจาก require(ReplicatedStorage.Modules.Styles) ซึ่งเป็นตารางเดียวกับที่
-- หน้าร้านใช้วาดแผง odds เอง ถ้า require ไม่ได้จึงใช้ SPIN_FALLBACK ด้านล่าง
-- farm_ui เป็นเจ้าของตารางนี้ เพราะ dropdown ต้องมีรายการตั้งแต่ตอนสร้างเมนู
-- แล้วส่งต่อให้ตัวทำงานผ่าน cfg.spinTable (ค่าใน cfg.spinStyle = คีย์ module)
local spinTab = window:CreateTab({ name = "หมุน style", icon = 84750991656135 })
local SPIN_TIERS = { "Uncommon", "Rare", "Mythic", "Legendary", "Shiny" }
-- โอกาสของทั้งระดับต่อการหมุน 1 ครั้ง ตรงกับโฟลเดอร์ SpinPercent ในร้าน (อ่าน 31 ธ.ค. 2026)
local SPIN_TIER_PCT = { Uncommon = 63, Rare = 27, Mythic = 9, Legendary = 1, Shiny = 0.015 }
-- ตัวที่เกมเพิ่มน้ำหนักเป็น 3 เท่า (state BonusLegendary) = Slugger 0.25% ขณะที่ตัวอื่น 0.0833%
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
		-- กติกาเดียวกับ RaritiesScript: ตัวที่ไม่ Hidden และ (Rarity ตรงระดับ หรือ Shiny=true สำหรับระดับ Shiny)
		-- ต้องมี DisplayName ด้วย — ใน module มีตัวที่ไม่มีชื่ออยู่จริง (GodspeedShinyFocus) ซึ่งเป็นไฟล์ helper ไม่ใช่ของในร้าน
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
	-- % ต่อ 1 ตัว = % ของระดับ หารจำนวนตัวของระดับนั้น (ตัวหาร +2 สำหรับตัวโบนัสที่ถูกนับ 3 เท่า)
	for _, t in ipairs(SPIN_TIERS) do
		local n = #out.keysFor[t]
		if out.tierOf[SPIN_BONUS] == t then
			n += 2
		end
		out.rawOf[t] = if n > 0 then (SPIN_TIER_PCT[t] or 0) / n else 0
		out.pctOf[t] = math.floor(out.rawOf[t] * 10000) / 10000
	end
	for _, s in ipairs(rows) do
		-- ระดับ Shiny เกมไม่ได้แจกน้ำหนักเท่ากันทุกตัว ตัวเลขที่โชว์จึงเป็นค่าเฉลี่ย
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

-- dropdown เขียน "ชื่อdisplay | ระดับ (โอกาส)" แล้วแปลงกลับเป็นคีย์ module
local function spinLabelOf(s)
	return s.name .. " | " .. s.tier .. " (" .. tostring(s.pct) .. "%)"
end
local spinOptions = {}
for _, s in ipairs(cfg.spinTable.list) do
	spinOptions[#spinOptions + 1] = spinLabelOf(s)
end
local function spinKeyFor(label)
	local nm = tostring(label):match("^(.-) | ")
	if not nm then
		return cfg.spinStyle
	end
	local up = nm:upper()
	return cfg.spinTable.byUpper[up] or cfg.spinTable.byUpper[up:gsub("%s+STYLE$", "")] or cfg.spinStyle
end
local function spinLabelFor(key)
	for _, s in ipairs(cfg.spinTable.list) do
		if s.key == key then
			return spinLabelOf(s)
		end
	end
	return spinOptions[1]
end

spinTab:CreateSection({ name = "หมุน style อัตโนมัติ" })
spinTab:CreateToggle({
	name = "หมุน style อัตโนมัติ",
	description = "เปิด = สคริปต์สั่งหมุนให้เองเรื่อยๆ เฉพาะตอนที่ไม่ได้กำลังชก | ปิด = ไม่หมุนเลย | สคริปต์หมุนทับช่องที่ร้านเลือกอยู่ (ช่องที่ใส่ style อยู่) และอ่านสปินที่เหลือกับของในช่องจาก state ของเซิร์ฟ ไม่ต้องคลิกอะไรเพิ่ม",
	flag = "SpinOn",
	value = cfg.spinOn,
	callback = function(on)
		cfg.spinOn = on
	end,
})
spinTab:CreateDropdown({
	name = "หยุดเมื่อได้",
	description = "เลือกแบบเจาะจง = เอา style ที่ชื่อตรงกันเท่านั้น | เลือกระดับ = อะไรก็ได้ที่มีความหายากตรงกับที่เลือก",
	flag = "SpinMode",
	options = { "style ที่เลือกไว้", "ระดับ (ความหายาก) ที่เลือกไว้" },
	value = if cfg.spinMode == "rarity" then "ระดับ (ความหายาก) ที่เลือกไว้" else "style ที่เลือกไว้",
	callback = function(name)
		cfg.spinMode = if name == "ระดับ (ความหายาก) ที่เลือกไว้" then "rarity" else "style"
	end,
})
spinTab:CreateDropdown({
	name = "style ที่อยากได้",
	description = "ใช้ในโหมด 'style ที่เลือกไว้' เท่านั้น | เลขในวงเล็บคือโอกาสต่อ 1 ครั้งคำนวณจากที่ร้านโชว์ (ระดับ Shiny ไม่เท่ากันทุกตัว = ตัวเลขเป็นค่าเฉลี่ย)",
	flag = "SpinStyle",
	options = spinOptions,
	value = spinLabelFor(cfg.spinStyle),
	callback = function(name)
		cfg.spinStyle = spinKeyFor(name)
	end,
})
spinTab:CreateDropdown({
	name = "ระดับที่อยากได้",
	description = "ใช้ในโหมด 'ระดับที่กำหนด' เท่านั้น | Legendary 1% Shiny 0.015% = หมุนนานมาก ตั้งเพดานครั้งไว้ด้วย",
	flag = "SpinRarity",
	options = SPIN_TIERS,
	value = cfg.spinRarity,
	callback = function(name)
		cfg.spinRarity = name
	end,
})
spinTab:CreateSlider({
	name = "หมุนมากที่สุดกี่ครั้ง",
	description = "นับตั้งแต่เปิดสวิตช์ ครบแล้วจะหยุดเอง (ปิดแล้วเปิดใหม่เพื่อเริ่มนับใหม่) กันหมุนไม่เลิก",
	flag = "SpinMax",
	range = { 1, 500 },
	increment = 1,
	suffix = " ครั้ง",
	value = cfg.spinMax,
	callback = function(v)
		cfg.spinMax = v
	end,
})
spinTab:CreateToggle({
	name = "ล็อกช่องเมื่อได้ของ",
	description = "เปิด = พอได้ของที่ต้องการ สคริปต์สั่งล็อกช่องทันที (TryToggleLockSlot) กันการหมุนครั้งถัดไปทับของเพิ่งได้ | v1.4 ล็อกได้จริงแล้ว (v1.3 ส่งค่าผิดแบบเลยเงียบ) และสคริปต์รอให้เซิร์ฟยืนยันว่าช่องเข้า LockedStyleSlots ก่อนค่อยรายงานว่าล็อกติด ถ้าไม่ติดมันเขียนว่าล็อกไม่ติดตรง ๆ | ปิด = หยุดอย่างเดียว ให้กดล็อกเอง",
	flag = "SpinLock",
	value = cfg.spinLock,
	callback = function(on)
		cfg.spinLock = on
	end,
})
spinTab:CreateToggle({
	name = "ข้ามอนิเมชันหมุน",
	description = "เปิด (ค่าเริ่มต้น) = พอเซิร์ฟตอบผลมา สคริปต์ปลดสถานะ Spinning ของร้านทิ้งแล้วหมุนต่อทันที ไม่ต้องรออนิเมชัน ~0.6 วิจบ (วัดจริง: เซิร์ฟตอบใน 0.1 วิ ที่เหลือคืออนิเมชัน) ภาพ tween อาจยังวิ่งต่อจนจบแต่สคริปต์ไม่รอ | ปิด = เดินจังหวะช้า ๆ แบบเดิม",
	flag = "SpinSkip",
	value = cfg.spinSkip,
	callback = function(on)
		cfg.spinSkip = on
	end,
})
spinTab:CreateToggle({
	name = "dump state ของร้าน",
	description = "เปิด = สคริปต์พิมพ์ค่าที่เซิร์ฟส่งมา (Styles/Spins/Pity/BonusLegendary) และจำนวน style ต่อระดับลง console ของ Real (กด F9 ดู) ทุก 30 วินาที ใช้ตอนอยากรู้ว่าเกมเห็นอะไรบ้าง",
	flag = "SpinDump",
	value = cfg.spinDump,
	callback = function(on)
		cfg.spinDump = on
	end,
})
spinTab:CreateText({
	name = "spinNote",
	text = "v1.4: สคริปต์ไม่กดปุ่มใดๆ (การจำลองคลิกใน Real เป็น no-op เงียบๆ) มันยิง TrySpin ด้วย {RequestId, Slot, Style} แบบเดียวกับปุ่ม โดย Style = คีย์ module ที่เซิร์ฟต้องการ ผลการหมุนดูจาก push ที่มี field Spin=true ซึ่งมาใน ~0.1 วิ เปิด \"ข้ามอนิเมชัน\" ไว้จะหมุนต่อทันทีไม่ต้องรอ ~0.6 วิของร้าน | วัดกับ client จริง: ยิงรัว 45 ครั้งห่าง ~0.4 วิ เซิร์ฟตอบครบไม่โดน rate-limit สักครั้ง | ล็อกช่องแก้แล้ว (ต้องส่งเป็นตัวเลข ไม่ใช่ข้อความ) = ได้ของที่ต้องการแล้วช่องนั้นปลอดภัยจากการหมุนรอบถัดไป",
})

-- Status --------------------------------------------------------------------
local statusTab = window:CreateTab({ name = "Status", icon = 85925158736685 })

statusTab:CreateSection({ name = "ตอนนี้" })
local nowText = statusTab:CreateText({ name = "สถานะ", text = "กำลังอ่านข้อมูล..." })
statusTab:CreateSection({ name = "เหตุการณ์ล่าสุด" })
local logBox = statusTab:CreateConsole({ name = "log", height = 220, follow = true, maxLines = 40 })

statusTab:CreateSection({ name = "เวลาที่ใช้แต่ละแมท" })
local histBox = statusTab:CreateConsole({ name = "history", height = 150, follow = true, maxLines = 12 })

local function short(v)
	local s = tostring(v)
	return #s > 22 and string.sub(s, 1, 22) .. ".." or s
end

local function tail(log)
	local out = {}
	for i = math.max(1, #log - LOG_LINES + 1), #log do
		table.insert(out, log[i])
	end
	return out
end

local function statusLine(tag, rec, keys)
	local bits = {}
	for _, key in ipairs(keys) do
		table.insert(bits, key .. "=" .. short(rec[key]))
	end
	return tag .. " " .. table.concat(bits, " ")
end

-- Rayfield วัดความสูงของข้อความอธิบาย (description) ตอนที่ยังไม่ได้หน้ากว้างจริง ตอนนั้นมันกว้างแค่ ~8px
-- เลยตัดบรรทัดทีละตัวอักษร กลายเป็นกล่องสูง 700-900px ดันของอื่นข้างล่างหลุดไปนอกจอ (เมนูเหลือเห็นแต่สวิตช์บนสุด)
-- แตะข้อความเป็นค่าเดิมให้เกมวัดใหม่ ความสูงจะกลับมาเป็นบรรทัดเดียว
local function refit()
	local fixed = 0
	for _, tab in pairs(window.tabs) do
		for _, lbl in ipairs(tab.tabPage:GetDescendants()) do
			if lbl:IsA("TextLabel") and lbl.TextBounds.X < 24 and lbl.TextBounds.Y > 40 then
				local t = lbl.Text
				lbl.Text = ""
				lbl.Text = t
				fixed += 1
			end
		end
	end
	return fixed
end

window:Navigate(farmTab)
refit()

local refitLeft = 8
local bagLastShown = ""
local nowLastShown = ""
local logLastShown = ""
local histLastShown = ""
while STATE.alive() and _G.__farmUiGen == myUiGen do
	-- หน้าจอขยายตัวช้ากว่าตอนสร้างของในเมนู เลยต้องวัดซ้ำอีกพักหนึ่งก่อนปล่อยให้นิ่ง
	if refitLeft > 0 then
		refit()
		refitLeft -= 1
	end
	refreshPlayers()
	-- ของในกระเป๋า: ขอใหม่เองทุก BAG_REFRESH วิ ข้อความในแท็บจะเปลี่ยนเฉพาะตอนข้อมูลเปลี่ยน
	requestBag()
	-- เวลาที่ต่อท้ายต้องเป็น "เวลาที่ข้อมูลมา" (bag.dataAtText) ไม่ใช่ os.date ตอนนี้ เพราะ os.date
	-- ในลูปเปลี่ยนทุก 1.5 วิ ทำให้เกตข้างล่างพังเสมอ = เขียน UI ทิ้งทุกรอบทั้งที่ข้อมูลไม่ได้เปลี่ยน
	local bagShown = bag.text .. (if bag.dataAt > 0 then "\nข้อมูลเมื่อ " .. (bag.dataAtText or "-") else "")
	if bagShown ~= bagLastShown then
		bagLastShown = bagShown
		bagText:Set(bagShown)
	end
	drawHud()
	local b = (_G.__boxer or {})[pl.Name] or {}
	local q = (_G.__quest or {})[pl.Name] or {}
	local a = (_G.__antiafk or {})[pl.Name] or {}
	local sp = (_G.__spin or {})[pl.Name] or {}
	local nowShown = string.format(
		"farm %s | boxer %s | แมท %s (%s) | เวลาแมทนี้ %s | สไตล์ %s %s/s vs %s %s/s\nหมัด %s หลบ %s perfect %s การ์ด %s สวน %s หลอก %s อันติ %s รางวัล %s\nสวนหลังหลบ %s (ลอง/รอด) ยิงสวน %s ลูก | ตัดเพราะเขาถอย %s | หลอกหลังหมัดเปิด %s\nquest %s | รับแล้ว %s | เงิน %s\nanti-afk %s | ขยับ %s | เข้าจริง %s | idle %s\nspin %s | หมุน %s ครั้ง | ได้ %s | ล่าสุด %s (%s) | %s",
		if cfg.farmOn then "ON" else "OFF",
		short(b.ver or "ไม่รัน"),
		short(b.phase or "-"),
		short(b.score or b.status or "-"),
		short(b.elapsed or "-"),
		short(b.style or "-"),
		tostring(b.myRate or 0),
		short(b.oppStyle or "-"),
		tostring(b.oppRate or 0),
		tostring(b.punches or 0),
		tostring(b.dashes or 0),
		tostring(b.pdodges or 0),
		tostring(b.blocks or 0),
		tostring(b.counters or 0),
		tostring(b.feints or 0),
		tostring(b.ults or 0),
		tostring(b.rewards or 0),
		-- ตัวนับกลไกใหม่ v1.37: pd = "Dash ในหน้าต่างหลบที่ยังไม่ถูกใช้ / ตัดสินว่าหมัดนั้นไม่โดน"
		-- (ใช้ Health+BlockEnergy ไม่ลดเป็นหลักฐาน เพราะ PerfectDodged ไม่ replicate) ยิงสวน = หมัดที่จ่ายใน 0.6 วิหลัง Dash
		short(b.pd or "0/0"),
		tostring(b.pdFire or 0),
		tostring(b.cut or 0),
		short(b.fop or "0/0"),
		short(q.ver or "ไม่รัน"),
		tostring(q.claims or 0),
		tostring(q.cash or "-"),
		short(a.status or "ไม่รัน"),
		tostring(a.pokes or 0),
		tostring(a.arrivals or 0),
		tostring(a.idled or 0),
		short(sp.ver or "ไม่รัน"),
		tostring(sp.spins or 0),
		tostring(sp.hits or 0),
		short(sp.last or "-"),
		short(sp.lastRarity or "-"),
		short(sp.status or "-")
	)
	-- เก็บค่าที่ Set ไปล่าสุดเทียบก่อน (สถานะเฝือ = ตัวเลขบนจอหยุดเดิน จึงต้องเทียบทุกจุด)
	if nowShown ~= nowLastShown then
		nowLastShown = nowShown
		nowText:Set(nowShown)
	end
	local lines = {}
	for _, src in ipairs({
		{ "boxer", b, { "phase", "status", "score", "style", "myRate", "oppStyle", "oppRate", "thrown", "landed", "pw", "easeSec", "closeSec", "punches", "dashes", "pdodges", "blocks", "counters", "ults", "rewards", "done", "missed", "hops", "prize", "opp", "stall", "pd", "pdFire", "cut", "fop" } },
		{ "quest", q, { "phase", "status", "claims", "cash" } },
		{ "afk", a, { "phase", "status", "pokes", "arrivals", "idled" } },
		{ "spin", sp, { "status", "spins", "hits", "last", "lastRarity" } },
	}) do
		table.insert(lines, statusLine(src[1], src[2], src[3]))
		for _, line in ipairs(tail(src[2].log or {})) do
			table.insert(lines, "  " .. line)
		end
	end
	local logShown = table.concat(lines, "\n")
	if logShown ~= logLastShown then
		logLastShown = logShown
		logBox:Set(logShown)
	end
	-- ประวัติแมทข้าม reload ไม่ได้ (rec.history เก็บต่อ) แต่ถ้าเปลี่ยน accountrecord ใหม่จะว่าง
	local histShown = table.concat(b.history or {}, "\n")
	if histShown ~= histLastShown then
		histLastShown = histShown
		histBox:Set(histShown)
	end
	task.wait(REFRESH)
end
