-- Auto style roller: หมุนสุ่ม style ในร้าน Style Shop ซ้ำ ๆ จนกว่าจะได้แบบที่ตั้งไว้
-- มี 2 โหมดตามที่เลือกในเมนู
--   โหมด 1 "style ที่เจาะจง" = หมุนจนได้ style ตัวที่เลือก
--   โหมด 2 "ระดับที่กำหนด"   = หมุนจนได้ style ที่มีระดับ (ความหายาก) ตรงกับที่เลือก
--
-- v1.2 อ่านโครงสร้างจริงจาก client ที่ inject อยู่ (31 ธ.ค. 2026) แก้สาเหตุที่ยิงไปแล้วเงียบ
--   1) ฟิลด์ Style ที่เซิร์ฟเวอร์รอ ต้องเป็น "คีย์ module" (Takamura / EagleR / Monstrosity ...)
--      ไม่ใช่ข้อความที่โชว์บนหน้าจอ (SLUGGER STYLE) — อ้างอิง StyleShop.Initialize:1056-1065
--      ที่เขียน attribute DisplayedStyle = sourceTable[StyleSlot] แล้ว SpinScript:199 ส่งต่อ
--      TrySpin:Fire({RequestId = guid, Slot = displayedStyleSlot, Style = DisplayedStyle})
--      v1.0/v1.1 ส่งข้อความบนหน้าจอ เซิร์ฟจึงทิ้งคำสั่งโดยไม่ตอบอะไรกลับมา
--   2) เลิกพึ่ง attribute ของกรอบร้าน เพราะเกมเขียนมันเฉพาะตอนวาดการ์ดช่อง (ร้านปิด = ค่าว่าง)
--      เปลี่ยนไปขอ state จาก bridge ที่เกมยิงเองตอนเปิดร้าน
--        RequestStyleShopState:Fire() -> UpdateSpinInfo คืน
--        {Styles, StyleSlot, Spins, PitySpins, LuckySpins, LockedStyleSlots, BonusLegendary}
--        กับ {SpinPercent, SpinPrice, LegendaryPity}
--   3) ตัด "ได้ของแล้วใส่ให้เลย" ทิ้ง เพราะช่องที่หมุนคือช่องที่ใส่อยู่เดิมแล้ว
--      (Initialize:1056 ตั้ง Equipped.Visible ให้การ์ดช่องนั้น / SlotScript:126 ไม่ให้คลิกซ้ำ)
--      ใส่ "ล็อกช่องเมื่อได้ของ" แทน เพราะหมุนครั้งถัดไปจะทับของเพิ่งได้ (TryToggleLockSlot)
--
-- script ไม่แตะปุ่ม: firesignal และ Connection:Fire เป็น no-op เงียบ ๆ ใน Real (อ่านจากเอกสาร
-- API ของตัว executor เอง) การจำลองคลิกจึงดูเหมือนสำเร็จแต่ไม่มีอะไรเกิด
-- เลยส่งคำสั่ง TrySpin ชุดเดียวกับที่ปุ่มส่ง
--
-- v1.3 (รวม v1.2.1) ยิงสปินจริง 1 ครั้งกับ client UBG ที่ inject อยู่ (31 ธ.ค. 2026) แล้วเซิร์ฟรับจริง
--   ส่ง TrySpin:Fire({RequestId = <guid>, Slot = 1, Style = "Charge"}) -> ~2 วิต่อมา
--  เซิร์ฟ push UpdateSpinInfo กลับมาเอง Styles[1] เปลี่ยน Charge -> Volk, Spins 1001 -> 1000,
--   PitySpins 4 -> 5, ไม่มี SpinSelectionRejected, Spinning.Value กลับเป็น false เอง
--   ระหว่างยิงเจอ 1 บั๊กทำสคริปต์ตายทั้งตัว: BridgeNet2.ReferenceBridge ต้องเรียกแบบ dot
--   ถ้าเขียน mod:ReferenceBridge(name) จะเด้ง "identifierName takes string, got table"
--   และ ensureBridge ไม่ครอบ pcall ไว้ = ลูปจบตั้งแต่รอบแรก (v1.2 ที่ push ไปพังตรงนี้)
--   อีกจุดที่ยืนยัน: TempStyleTokens.ConfirmReplace ที่ปุ่มเรียกก่อนยิง เป็นแค่ popup เตือน
--   ตอนช่องนั้นเป็น temp token (Ryu/Akuma) ไม่มี side effect ฝั่งเซิร์ฟ ช่องธรรมดาข้ามได้
--   แล้วยังเจออีกบั๊กตอนรัน script จริงเทียบ: wantKey เคยหยิบค่าจาก byKey ซึ่งเก็บ "แถว"
--   (table) ไม่ใช่ string ทำให้ gate "ช่องเป็นของที่ตั้งอยู่แล้ว = ไม่ต้องหมุน" เทียบไม่ตรง
--   ตลอด = เสียสปินทิ้ง 1 ครั้งทุกครั้งที่เปิดสวิตช์แม้มีของอยู่ (อาการที่เจอคือ log เขียน
--   "ทับ Wolf Style" ทั้งที่ตั้ง Volk เพราะ DisplayName ของคีย์ Volk คือ "Wolf Style" คนละคำกัน)
--   บั๊กเดียวกันนี้ทำให้โหมด "style ที่เจาะจง" ไม่เคยนับว่า hit ด้วย (เทียบ string == table)
--
-- v1.3 เพิ่ม "ข้ามอนิเมชัน" ตามที่ขอมา (ดักอ่านตอนเขากดปุ่มจริง 35+ ครั้ง)
--   วัดได้: กดปุ่ม -> push ที่มี field "Spin=true" กลับมาใน 0.08-0.12 วิ จากนั้นเกมค้าง
--   Spinning=true อีก ~0.55-0.6 วิ purely เพื่อเล่นอนิเมชัน แล้วรอบถัดไปค่อยเริ่ม
--   รวมเป็น ~0.65-0.75 วิ/สปิน ทั้งที่ของจริงเซิร์ฟตอบเกือบทันที
--   - push ที่เป็นผลสปินจะมี key "Spin" ติดมาทุกครั้ง (LuckySpins PitySpins Spin Spins StyleSlot Styles)
--     จึงใช้มันเป็นตัวบอก "รอบนี้ตอบแล้ว" แทนการเดาจาก diff -> เจอผลเร็วขึ้นเยอะ
--     และรองรับเคสหมุนแล้วได้ตามเดิม (เห็นจริงหลายครั้ง เช่น Sendo ออกซ้ำช่องเดิม)
--   - รู้ผลแล้วตั้ง Spinning.Value = false ให้ (= ที่ FinishSpinReveal ทำ) ปลดการ์ดด้าของปุ่ม
--     และไม่ต้องรอรอบ refresh(2) เพิ่มอีก 2 วิ
--   - จังหวะลูปลดจาก 1 วิ เหลือ 0.3 วิตอนเปิดสวิตช์นี้
--   ข้อจำกัดที่ต้องบอกตรงๆ: tween ที่วิ่งอยู่แล้วหยุดจากข้างนอกไม่ได้ (u122 เป็น local ใน
--   Initialize) ดังนั้นภาพอนิเมชันอาจยังวิ่งต่อจนจบ แต่ script ไม่รอแล้ว = หมุนต่อทันที
--
-- v1.4 ยิงรัว 45 ครั้ง + เทสต์ล็อกช่องกับ client จริง (31 ธ.ค. 2026)
--   1) rate-limit: script ยิง TrySpin ติดกัน 45 ครั้งห่างกันราว 0.4 วิ เซิร์ฟตอบครบทุกครั้ง
--      ไม่มี SpinSelectionRejected สักครั้ง ไม่เจอหน่วง = เพดานยังเหลือเยอะ ไม่ต้องถอยจังหวะ
--   2) บั๊กจริงของ "ล็อกช่อง": v1.3 ส่ง tostring(slot) เพราะอ่าน SlotScript แล้วเห็นชื่อฟังก์ชัน
--      numbers_only แล้วนึกว่าได้ string แต่ตัว return คือ tonumber(v1) = number
--      ผลคือเซิร์ฟทิ้งคำสั่งเงียบ ๆ แต่ log ยังเขียน "ล็อกช่อง 2 แล้ว" = รายงานเท็จ
--      ทดสอบเทียบชัด ๆ: Fire(7) ทำให้ LockedStyleSlots 3,10,12,5,7 -> 3,10,12,5 (แล้วกลับมาเดิม)
--      ส่วน Fire("7") ไม่เกิดอะไรเลย v1.4 จึงส่ง number แล้วรออ่าน LockedStyleSlots ยืนยันก่อน
--      รายงานว่าล็อกติด ถ้าไม่ติดให้เขียนตรง ๆ ว่าล็อกไม่ติด
--   3) ของแถมจากการเทสต์: RequestStyleShopState โดน BridgeNet2 rate-limit แบบเงียบ ๆ
--      วัดได้ว่ายิงรัว 8 ครั้งรวดได้ reply 1 / ห่าง 0.5 วิ x6 = 2 / ห่าง 1 วิ x6 = 3 /
--      ห่าง 2 วิ x4 = 3 = เพดานราว 1 ครั้งต่อ 1.5-2 วิ (TrySpin ไม่โดนที่ 0.4 วิ/ครั้ง)
--      v1.4 ให้ refresh() รอจบช่อง 1.6 วิก่อนแล้วยิงทีเดียว แทนการยิงแล้วนั่งรอ timeout ฟรี

local pl = game.Players.LocalPlayer
if not pl then
	return
end

local LOOP = 1 -- จังหวะเช็คหลัก ของจริงไม่ต้องถี่ระดับ 0.02 วิ
local FAST = 0.3 -- จังหวะตอนเปิด "ข้ามอนิเมชัน" (กดเองหน้าจอยังได้ ~0.7 วิ/ครั้ง)
local SPIN_TIMEOUT = 30 -- รอนานสุดต่อการหมุน 1 ครั้ง เกินนี้ถือว่าเซิร์ฟไม่ตอบกลับมา
local PUSH_WAIT = 5 -- รอปush แรกหลังขอ state
local ASK_EVERY = 3 -- ระหว่างรอผล ถ้าเงียบเกินนี้ให้ขอ state ใหม่เอง (บางทีร้านปิดแล้วเกมไม่ push)
local RETRY_WAIT = 6 -- ตอนยังหมุนไม่ได้ เว้นจังหวะก่อนลองใหม่ กันสถานะกระพริบ/ยิงรัว
local SCAN_MISS = 5 -- ไม่เจอกรอบร้าน: เว้นห่าง ๆ ก่อนเดินหาใหม่ (recursive search ทั้ง PlayerGui แพง)
local LOCK_WAIT = 4 -- รอนานสุดให้เซิร์ฟยืนยันว่าช่องเข้า LockedStyleSlots แล้ว หลังยิง TryToggleLockSlot
local TIERS = { "Uncommon", "Rare", "Mythic", "Legendary", "Shiny" }
-- ตัวเลขสำรองตอนอ่าน SpinPercent จากร้านไม่ได้ (ตรงกับที่ร้านโชว์ 31 ธ.ค. 2026)
local TIER_PCT = { Uncommon = 63, Rare = 27, Mythic = 9, Legendary = 1, Shiny = 0.015 }

-- ------------------------------------------------------------ สถานะ
local store = _G.__spin or {}
_G.__spin = store
local rec = store[pl.Name] or {}
store[pl.Name] = rec
rec.log = rec.log or {}
rec.ver = "v1.4"
-- คนละ build กัน = log เดิมไม่ใช่หลักฐานของรอบนี้ ล้างทิ้งกันสับสนตอนอ่านแท็บ Status
if rec.logVer ~= rec.ver then
	rec.logVer = rec.ver
	rec.log = {}
end
rec.stop = false
rec.gen = (rec.gen or 0) + 1
local myGen = rec.gen
rec.spins = 0
rec.hits = 0
rec.skipped = 0
rec.status = "boot"
rec.last = "?"
rec.lastRarity = "?"

-- ถ้ามีสำเนาใหม่มาทับ (ตอน reload) สำเนาเก่าต้องหยุด ไม่งั้นจะมี 2 ลูปหมุนแข่งกัน
local function alive()
	return rec.gen == myGen and not rec.stop
end

local function note(msg)
	table.insert(rec.log, string.format("[%.1f %s] %s", os.clock(), rec.ver, msg))
	if #rec.log > 40 then
		table.remove(rec.log, 1)
	end
	rec.status = msg
	print("[spin] " .. msg)
end

-- อ่าน cfg ใหม่ทุกครั้งที่ใช้: เมนู farm_ui อาจสร้าง _G.__farm ทีหลังไฟล์นี้เริ่มรัน
local function farm()
	return _G.__farm or {}
end
local function num(key, dflt)
	return tonumber(farm()[key]) or dflt
end
local function str(key, dflt)
	local v = farm()[key]
	return if type(v) == "string" and v ~= "" then v else dflt
end
local function yes(key, dflt)
	local v = farm()[key]
	return if v == nil then dflt else v == true
end

-- ------------------------------------------------------------ state ของร้าน (จากเซิร์ฟ)
-- บาง push ส่งมาแค่บางฟิลด์ จึงต้อง merge ทับของเดิม (เกมเองก็ทำแบบนี้ใน MergeSpinData)
local state = { rev = 0 }
local pushConn = nil

local function merge(t)
	if type(t) ~= "table" then
		return
	end
	for k, v in pairs(t) do
		if type(k) == "string" then
			state[k] = v
			state.rev += 1
		end
	end
end

-- push ที่เซิร์ฟตอบผลการหมุนจะมี field "Spin" ติดมาด้วยเสมอ (ดักอ่านจาก client จริง 31 ธ.ค. 2026
-- ทุก push ของการกดปุ่ม: LuckySpins PitySpins Spin=true Spins StyleSlot Styles)
-- นับไว้เป็นสัญญาณว่า "รอบนี้ตอบแล้ว" จะได้ไม่ต้องเดาจาก diff อย่างเดียว
local spinSeq = 0

local function onPush(a1)
	if type(a1) ~= "table" then
		return
	end
	local data = a1[2]
	if type(data) == "table" and data.Spin ~= nil then
		spinSeq += 1
	end
	merge(a1[1]) -- {SpinPercent, SpinPrice, LegendaryPity}
	merge(data) -- {Styles, StyleSlot, Spins, PitySpins, LockedStyleSlots, ...}
end

local bridgeReady = false
local TrySpin, TryToggleLockSlot, RequestState = nil, nil, nil

-- TrySpin / TryToggleLockSlot ไม่ใช่ RemoteEvent ธรรมดา เกมนี้ส่งผ่าน BridgeNet2
local function ensureBridge()
	if bridgeReady then
		return true
	end
	local bn = game:GetService("ReplicatedFirst"):FindFirstChild("BridgeNet2", true)
	if not bn then
		rec.status = "ไม่เจอ BridgeNet2 ใน ReplicatedFirst"
		return false
	end
	local ok, mod = pcall(require, bn)
	if not ok or type(mod) ~= "table" or type(mod.ReferenceBridge) ~= "function" then
		rec.status = "require BridgeNet2 ไม่ได้"
		return false
	end
	-- อ้างอิงแบบ dot เท่านั้น: BridgeNet2.ReferenceBridge(name) ไม่ใช่ method
	-- ถ้าเขียน mod:ReferenceBridge(...) จะส่ง table ของ module เป็น identifierName
	-- แล้วเด้ง "[BridgeNet2] ReferenceIdentifier parameter identifierName takes string, got table"
	-- (ตรวจกับ client UBG จริง 31 ธ.ค. 2026 และตรงกับที่ farm_ui ใช้กับ RequestInventory)
	local a = mod.ReferenceBridge("TrySpin")
	local b = mod.ReferenceBridge("TryToggleLockSlot")
	local c = mod.ReferenceBridge("UpdateSpinInfo")
	local d = mod.ReferenceBridge("RequestStyleShopState")
	if not a or not b or not c or not d then
		rec.status = "BridgeNet2 ไม่มี TrySpin/UpdateSpinInfo/RequestStyleShopState"
		return false
	end
	-- ฟัง push ครั้งเดียวทั้งรอบ: ทุกครั้งที่เซิร์ฟขยับ state จะเข้าที่นี่
	-- STATE มีให้เฉพาะตอนรันผ่าน Real live-reload (auto-disconnect ให้ตอน reload)
	-- ส่วนทาง boot จริง (execute-file) ต้อง connect เองแล้ว disconnect ตอนออก
	local okc, conn = pcall(function()
		if type(STATE) == "table" and type(STATE.connect) == "function" then
			return STATE.connect(c, onPush)
		end
		return c:Connect(onPush)
	end)
	if not okc or not conn then
		rec.status = "ฟัง UpdateSpinInfo ไม่ได้"
		return false
	end
	pushConn = conn
	TrySpin, TryToggleLockSlot, RequestState = a, b, d
	bridgeReady = true
	return true
end

-- ขอ state ใหม่จากเซิร์ฟ แล้วรอให้มี push เข้ามาคืน
-- BridgeNet2 จำกัดความถี่ของ RequestStyleShopState แบบเงียบ ๆ (วัด 31 ธ.ค. 2026: ยิงรัว 8 ครั้ง
-- ได้ reply แค่ 1 / ห่าง 0.5 วิ x6 = 2 / ห่าง 1 วิ x6 = 3 / ห่าง 2 วิ x4 = 3 = เพดาน ~1 ต่อ 1.5-2 วิ)
-- การเรียกทับในช่วงที่ถูกจำกัดไม่ error มันแค่นิ่ง ผู้เรียกจึงเสียเวลา timeout ฟรี
-- v1.4 รอให้จบช่องก่อนแล้วยิงทีเดียว หรือถ้าผู้เรียกรอไม่ไหวก็ตอบ false ไปตรง ๆ
local REFRESH_GAP = 1.6
local lastRefresh = -99

local function refresh(maxWait)
	local gap = REFRESH_GAP - (os.clock() - lastRefresh)
	if gap > 0 then
		if gap > (maxWait or PUSH_WAIT) then
			return false
		end
		task.wait(gap)
	end
	local seen = state.rev
	local ok = pcall(function()
		RequestState:Fire()
	end)
	if not ok then
		return false
	end
	lastRefresh = os.clock()
	local deadline = os.clock() + (maxWait or PUSH_WAIT)
	while alive() and state.rev == seen and os.clock() < deadline do
		task.wait(0.1)
	end
	return state.rev > seen
end

-- ------------------------------------------------------------ หากรอบร้าน
local shopCache, missAt = nil, 0

local function shopFrame()
	if shopCache and shopCache.Parent then
		return shopCache
	end
	shopCache = nil
	if os.clock() - missAt < SCAN_MISS then
		return nil
	end
	missAt = os.clock()
	local pg = pl:FindFirstChildOfClass("PlayerGui")
	local f = pg and pg:FindFirstChild("StyleShop", true)
	if f then
		shopCache = f
	end
	return f
end

-- กำลังชกอยู่ไหม = เกมเขียนชื่อคู่ชกค้างไว้ที่ CharacterData.Opponent
-- ตอนชกไม่หมุน เพราะเปลี่ยน style กลางแมททำให้ท่าที่ใช้อยู่เปลี่ยนกลางคัน
local function inMatch()
	local st = workspace.States:FindFirstChild(pl.Name)
	local cd = st and st:FindFirstChild("CharacterData")
	local opp = cd and cd:FindFirstChild("Opponent")
	return opp ~= nil and opp.Value ~= nil
end

-- ------------------------------------------------------------ ตาราง style (จาก module ของเกม)
local cat, catAt = nil, 0

-- โฟลเดอร์ SpinPercent ในร้าน (NumberValue ต่อระดับ) ใช้แทนค่าสำรอง
local function readPct()
	local out = {}
	local src = state.SpinPercent
	if type(src) == "table" then
		for _, t in ipairs(TIERS) do
			out[t] = tonumber(src[t])
		end
		return out
	end
	local shop = shopFrame()
	local f = shop and shop:FindFirstChild("SpinPercent", true)
	if f then
		for _, c in ipairs(f:GetChildren()) do
			if c:IsA("NumberValue") then
				out[c.Name] = tonumber(c.Value)
			end
		end
	end
	return out
end

-- หน้าร้านวาดแผง odds จาก require(ReplicatedStorage.Modules.Styles) ด้วยกติกาเดียวกัน
-- (RaritiesScript): เอาตัวที่ไม่ Hidden และ (Rarity ตรงระดับ หรือ Shiny=true สำหรับระดับ Shiny)
local function buildCatalog()
	local ok, styles = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local m = rs and rs:FindFirstChild("Modules")
		local f = m and m:FindFirstChild("Styles")
		if not f then
			return nil
		end
		return require(f)
	end)
	if not ok or type(styles) ~= "table" then
		return nil
	end
	local out = { byKey = {}, byUpper = {}, tierOf = {}, keysFor = {}, pctOf = {}, list = {}, tiers = TIERS }
	for _, t in ipairs(TIERS) do
		out.keysFor[t] = {}
	end
	for key, v in pairs(styles) do
		if type(v) == "table" and not v.Hidden then
			local tier = if v.Shiny == true then "Shiny" else (if type(v.Rarity) == "string" then v.Rarity else nil)
			local want = false
			for _, t in ipairs(TIERS) do
				if t == tier then
					want = true
				end
			end
			if want then
				-- ต้องมี DisplayName ด้วย: ใน module มีไฟล์ helper ที่ไม่มีชื่ออยู่จริง (GodspeedShinyFocus)
				local disp = if type(v.DisplayName) == "string" and v.DisplayName ~= "" then v.DisplayName else nil
				if disp then
					local row = { key = key, name = disp, tier = tier }
					out.byKey[key] = row
					out.tierOf[key] = tier
					out.byUpper[key:upper()] = key
					out.byUpper[disp:upper()] = key
					out.byUpper[disp:upper():gsub("%s+STYLE$", "")] = key
					table.insert(out.keysFor[tier], key)
					table.insert(out.list, row)
				end
			end
		end
	end
	-- % ต่อ 1 style = % ของระดับ หารจำนวนของในระดับนั้น ตามที่ร้านคำนวณ
	-- ตัวที่อยู่ใน BonusLegendary หนักกว่าเพื่อน 3 เท่า จึงบวกตัวหารเพิ่มอีก 2
	local pct = readPct()
	local bonus = if type(state.BonusLegendary) == "string" then state.BonusLegendary else nil
	for _, t in ipairs(TIERS) do
		local n = #out.keysFor[t]
		if bonus and out.tierOf[bonus] == t then
			n += 2
		end
		out.pctOf[t] = if n > 0 then (tonumber(pct[t]) or TIER_PCT[t] or 0) / n else 0
	end
	local rank = {}
	for i, t in ipairs(TIERS) do
		rank[t] = i
	end
	table.sort(out.list, function(x, y)
		if rank[x.tier] ~= rank[y.tier] then
			return rank[x.tier] < rank[y.tier]
		end
		return x.key < y.key
	end)
	return out
end

-- ใช้ตารางที่ farm_ui ส่งมาก่อน แล้วค่อยสร้างใหม่ทุก 60 วิ (BonusLegendary เปลี่ยนได้)
local function catalog()
	if cat and os.clock() - catAt < 60 then
		return cat
	end
	local tb = farm().spinTable
	if type(tb) == "table" and type(tb.byKey) == "table" and type(tb.keysFor) == "table" then
		cat, catAt = tb, os.clock()
		return cat
	end
	local live = buildCatalog()
	if live then
		cat, catAt = live, os.clock()
		return cat
	end
	return nil
end

-- ชื่อในเมนู/ที่พิมพ์เอง -> คีย์ module ที่เซิร์ฟรู้จัก
local function toKey(catTB, text)
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local t = text:upper():gsub("%s+", " "):match("^%s*(.-)%s*$")
	t = t:gsub("%s*%b()", "")
	t = t:gsub("[%.%?%!%-]+$", "")
	t = t:gsub("%s+STYLE$", "")
	t = t:gsub("%s+$", "")
	return catTB.byUpper[t] or catTB.byUpper[text:upper()]
end

local function displayName(catTB, key)
	local row = catTB.byKey and catTB.byKey[key]
	return if row then row.name else tostring(key)
end

-- ------------------------------------------------------------ ยิงคำสั่ง
-- เกมเขียน RequestId ไว้ที่กรอบร้านเพื่อให้ดักเคสเซิร์ฟปฏิเสธ (SpinSelectionRejected)
-- ไม่มีกรอบร้านก็ยังหมุนได้ แค่จะแยกไม่ออกว่า "ถูกปฏิเสธ" หรือ "ยังไม่มี response"
local function fireSpin(slot, key)
	local guid = game:GetService("HttpService"):GenerateGUID(false)
	local shop = shopFrame()
	if shop then
		pcall(function()
			shop:SetAttribute("NormalSpinRequestId", guid)
		end)
	end
	local ok, err = pcall(function()
		TrySpin:Fire({ RequestId = guid, Slot = slot, Style = key })
	end)
	return guid, ok, err
end

-- ผลการหมุนไม่มี bridge ตอบเฉพาะ จึงวัดจาก push ที่มี field "Spin" + state ที่ขยับ (Styles/Spins)
-- คืน "rejected" / "ของเปลี่ยน" / "ได้ของเดิม" / "สปินลด" / nil (หมดเวลา)
local function waitResult(guid, slot, beforeKey, beforeSpins)
	local deadline = os.clock() + SPIN_TIMEOUT
	local lastAsk = os.clock()
	local seq0 = spinSeq
	-- เปิดโหมดข้ามอนิเมชัน = เฝ้าถี่ลง เพราะเซิร์ฟตอบใน ~0.1 วิ (วัดจริง 31 ธ.ค.) ที่ช้าคืออนิเมชัน
	local poll = if yes("spinSkip", true) then 0.05 else 0.25
	while alive() and os.clock() < deadline do
		task.wait(poll)
		if state.SpinSelectionRejected == guid then
			return "rejected"
		end
		local styles = state.Styles
		local answered = spinSeq > seq0
		if answered and type(styles) == "table" and styles[slot] ~= nil and styles[slot] ~= beforeKey then
			return "ของเปลี่ยน"
		end
		local now = tonumber(state.Spins)
		if answered then
			-- เซิร์ฟตอบรอบนี้แล้วแต่ของในช่องไม่เปลี่ยน = หมุนแล้วได้ซ้ำของเดิม
			-- (เจอจริงตอนดักอ่าน เช่น Sendo ออกทับช่องเดิมหลายรอบ)
			return "ได้ของเดิม"
		end
		if now ~= nil and beforeSpins ~= nil and now < beforeSpins then
			return "สปินลด"
		end
		if os.clock() - lastAsk > ASK_EVERY then
			lastAsk = os.clock()
			refresh(1.5)
		end
	end
	return nil
end

-- กด skip ตามที่เกมทำเองตอนจบอนิเมชัน (Initialize:FinishSpinReveal)
-- FinishSpinReveal เป็น local จึงเรียกไม่ได้ แต่ผลที่มันทำกับ GUI คือตั้ง Spinning=false
-- + ล้าง attribute RequestId ตรงนี้อาศัยแค่ Spinning เพราะ attribute ปล่อยให้เป็นของเกม
-- ประโยชน์คือปลดการ์ดด้า (`SpinScript` เช็ค Spinning.Value ก่อนยิง) แล้วไปรอบต่อได้ทันที
-- อนิเมชันที่เริ่มไปแล้วเป็น tween ของฝั่ง client เอง หยุดไม่ได้จากข้างนอก = ยังเห็นมันวิ่งต่อ
local function skipReveal()
	local shop = shopFrame()
	if not shop then
		return false
	end
	local flag = shop:FindFirstChild("Spinning", true)
	if flag and flag.Value == true then
		flag.Value = false
		return true
	end
	return false
end

-- ล็อกช่องทันทีที่ได้ของที่ต้องการ เพราะการหมุนครั้งถัดไปจะทับช่องเดิมทิ้ง
-- ต้องส่งเป็น NUMBER: numbers_only ใน SlotScript:33 ชื่อหลอก ค่าที่ return จริงคือ tonumber(v1)
-- v1.3 ส่ง tostring(slot) ตามชื่อฟังก์ชัน = เซิร์ฟทิ้งเงียบ ๆ แต่ log ยังรายงานว่าล็อกสำเร็จ
-- (พิสูจน์ 31 ธ.ค. 2026: Fire(7) ทำให้ LockedStyleSlots 3,10,12,5,7 -> 3,10,12,5แล้วยิงซ้ำก็กลับมาเดิม
--  ส่วน Fire("7") ไม่ขยับเลย และการ์ด Slot7.IsLocked เปลี่ยนตามแบบ number เท่านั้น)
-- เลยไม่รายงานจาก pcall ผ่าน/fail อย่างเดียว แต่รอให้เซิร์ฟยืนยันผ่าน state ก่อน
local function lockState(slot)
	local l = state.LockedStyleSlots
	if type(l) ~= "table" then
		return nil
	end
	local found = false
	for _, n in pairs(l) do
		if tonumber(n) == slot then
			found = true
		end
	end
	return found
end

local function tryLock(slot)
	if lockState(slot) then
		note("ช่อง " .. slot .. " ล็อกอยู่แล้ว")
		return true
	end
	local ok, err = pcall(function()
		TryToggleLockSlot:Fire(slot)
	end)
	if not ok then
		note("ยิงล็อกช่องไม่ได้ " .. tostring(err):sub(1, 70))
		return false
	end
	local lastAsk = os.clock()
	local deadline = os.clock() + LOCK_WAIT
	while os.clock() < deadline do
		if lockState(slot) then
			note("ล็อกช่อง " .. slot .. " แล้ว (เซิร์ฟใส่ช่องนี้ใน LockedStyleSlots)")
			return true
		end
		task.wait(0.15)
		-- การล็อกทำให้เซิร์ฟ push เองหรือเปล่า ยังดักอ่านไม่ได้ (รอบนี้เห็นแต่ตอนเราขอ state)
		-- จึงขอเองเป็นระยะถ้าเงียบ
		if os.clock() - lastAsk > 1.2 then
			lastAsk = os.clock()
			refresh(1)
		end
	end
	note("ยิงล็อกช่อง " .. slot .. " แล้วแต่เซิร์ฟไม่ตอบสนอง LockedStyleSlots ยังไม่เปลี่ยน")
	return false
end

-- พิมพ์ state + ตารางที่อ่านได้ลง console (โหมด dump) ตอนอยากรู้ว่าเกมเห็นอะไรบ้าง
local function dumpState(catTB)
	for k, v in pairs(state) do
		if k ~= "rev" then
			if type(v) == "table" then
				local n = 0
				for _ in pairs(v) do
					n += 1
				end
				print("[spin-dump] state." .. k .. " = {" .. n .. "}")
			else
				print("[spin-dump] state." .. k .. " = " .. tostring(v))
			end
		end
	end
	if catTB then
		for _, t in ipairs(TIERS) do
			print(string.format("[spin-dump] %s: %d ตัว (%.4f%% ต่อตัว)", t, #catTB.keysFor[t], catTB.pctOf[t] or 0))
		end
	end
end

-- ------------------------------------------------------------ ลูปหลัก
local wasOn = false
local done = false -- ได้ของ + ล็อกช่องแล้ว = จบรอบ ต้องปิด/เปิดสวิตช์ใหม่ถึงเริ่มอีก
local retryAt = 0
local lastDump = 0
local skipped = 0 -- จำนวนครั้งที่ปลด Spinning ให้ก่อนอนิเมชันจบ

local function later(msg, secs)
	rec.status = msg
	retryAt = os.clock() + (secs or RETRY_WAIT)
end

while alive() do
	task.wait(if yes("spinSkip", true) then FAST else LOOP)

	if not yes("spinOn", false) then
		rec.status = "ปิดอยู่"
		wasOn = false
		continue
	end
	-- เปิดสวิตช์ใหม่ = เริ่มนับรอบใหม่ ไม่งั้นพอชนเพดานครั้งแล้วจะไม่มีทางหมุนอีกเลย
	if not wasOn then
		wasOn = true
		done = false
		skipped = 0
		rec.spins = 0
		rec.hits = 0
		rec.skipped = 0
	end

	if done then
		continue
	end

	if os.clock() < retryAt then
		continue
	end

	if not ensureBridge() then
		retryAt = os.clock() + RETRY_WAIT
		continue
	end

	local catTB = catalog()
	if not catTB then
		later("ยังไม่มีตาราง style (รอ require Modules.Styles หรือเปิดเมนู farm_ui)")
		continue
	end

	if inMatch() then
		later("กำลังชกอยู่ รอให้จบแมทก่อน", LOOP)
		continue
	end

	-- อ่านของจริงจากเซิร์ฟทุกครั้งที่ยังไม่มีในมือ หรือรอบก่อนเก่าเกิน 5 วิ
	if state.Styles == nil or os.clock() - (state.at or 0) > 5 then
		if not refresh() then
			later("ขอ state ร้านไม่ได้ — เปิดร้าน style ค้างไว้ 1 ครั้งแล้วปิดก็ได้")
			continue
		end
		state.at = os.clock()
	end

	local slot = tonumber(state.StyleSlot)
	local cur = if slot ~= nil and type(state.Styles) == "table" then state.Styles[slot] else nil
	if type(cur) ~= "string" then
		later("ร้านยังไม่ได้เลือกช่อง style (StyleSlot=" .. tostring(state.StyleSlot) .. ") — คลิกช่องในร้าน 1 ครั้ง")
		continue
	end
	if not catTB.byKey[cur] then
		later("ช่อง " .. slot .. " เป็น " .. cur .. " ซึ่งไม่อยู่ในตารางที่หมุนได้ (เช่นของ event/จำกัด) — เปลี่ยนไปเลือกช่องอื่นในร้าน")
		continue
	end

	if type(state.LockedStyleSlots) == "table" then
		local isLocked = false
		for _, n in pairs(state.LockedStyleSlots) do
			if tonumber(n) == slot then
				isLocked = true
			end
		end
		if isLocked then
			later("ช่อง " .. slot .. " ถูกล็อกอยู่ — ปลดล็อกก่อนถึงจะหมุนช่องนี้ได้")
			continue
		end
	end

	local mode = if str("spinMode", "style") == "rarity" then "rarity" else "style"
	local wantTier = str("spinRarity", "Legendary")
	local maxSpins = math.max(1, math.floor(num("spinMax", 200)))
	local lockOnHit = yes("spinLock", false)
	local skipOn = yes("spinSkip", true)
	local wantKey = nil

	if mode == "style" then
		local raw = str("spinStyle", "")
		-- byKey เก็บ "แถว" (มี key/name/tier) ไม่ใช่ string ถ้าเอา byKey[raw] มาใช้ตรงๆ
		-- gate "ช่องเป็นของตามที่ตั้งแล้ว หยุดหมุน" จะเทียบ string == table แล้วไม่ตรงสักที
		-- = หมุนทิ้ง 1 ครั้งทั้งที่ช่องมีของอยู่ เมนูส่งคีย์ module มาจึงชนทุกรอบ
		-- ใช้ toKey ก่อนเพราะคืนค่าเป็นคีย์ string (รองรับทั้งคีย์และข้อความบนหน้าจอ)
		wantKey = toKey(catTB, raw) or (catTB.byKey[raw] and raw)
		if not wantKey then
			note("style ที่เลือกไม่อยู่ในตารางร้าน (" .. raw .. ") เลือกใหม่ในเมนู")
			retryAt = os.clock() + RETRY_WAIT
			continue
		end
	else
		if type(catTB.keysFor[wantTier]) ~= "table" or #catTB.keysFor[wantTier] == 0 then
			note("ระดับที่เมนูส่งมาไม่รู้จักหรือไม่มีของ: " .. wantTier)
			retryAt = os.clock() + RETRY_WAIT
			continue
		end
		if (catTB.pctOf[wantTier] or 0) <= 0 then
			note("ระดับ " .. wantTier .. " ตอนนี้โอกาส 0% หมุนไปก็ไม่ออก ตั้งระดับอื่นในเมนู")
			retryAt = os.clock() + RETRY_WAIT
			continue
		end
	end

	local curTier = catTB.tierOf[cur] or "?"
	rec.last = displayName(catTB, cur)
	rec.lastRarity = curTier

	if yes("spinDump", false) and os.clock() - lastDump > 30 then
		lastDump = os.clock()
		note("dump state ร้านลง console (กด F9 ใน Real)")
		dumpState(catTB)
	end

	-- ของในช่องตรงตามที่ตั้งแล้ว = ไม่ต้องเสียสปินอีก
	if (mode == "style" and cur == wantKey) or (mode == "rarity" and curTier == wantTier) then
		rec.status = "ช่อง " .. slot .. " เป็น " .. rec.last .. " (" .. curTier .. ") ตามที่ตั้งแล้ว หยุดหมุน"
		continue
	end

	if rec.spins >= maxSpins then
		later("หมุนครบ " .. maxSpins .. " ครั้งแล้วไม่ได้ของ (ปิดแล้วเปิดสวิตช์เพื่อเริ่มนับใหม่)", 30)
		continue
	end

	local left = tonumber(state.Spins)
	if left ~= nil and left <= 0 then
		later("สปินฟรีหมดแล้ว — script นี้ไม่ซื้อสปินให้", 30)
		continue
	end

	rec.spins += 1
	local beforeSpins = left
	local guid, fired, ferr = fireSpin(slot, cur)
	if not fired then
		note("ส่งคำสั่งหมุนไม่ได้ " .. tostring(ferr):sub(1, 70))
		rec.spins -= 1
		retryAt = os.clock() + RETRY_WAIT
		continue
	end
	note(string.format("หมุนครั้งที่ %d ช่อง %d ทับ %s (%s) สปินเหลือ %s",
		rec.spins, slot, rec.last, curTier, tostring(left)))

	local how = waitResult(guid, slot, cur, beforeSpins)
	if skipOn then
		-- ได้ผลแล้วปลดล็อกอนิเมชันเลย อย่าเพิ่งปล่อยให้เห็น Spinning=true ค้าง
		if skipReveal() then
			skipped += 1
			rec.skipped = skipped
		end
	end
	if how == "rejected" then
		note("เซิร์ฟปฏิเสธการหมุนช่อง " .. slot .. " (SpinSelectionRejected) — ช่องนี้หมุนไม่ได้")
		retryAt = os.clock() + RETRY_WAIT
		continue
	end
	if not skipOn then
		refresh(2) -- ปิดโหมด skip ให้รอบที่เซิร์ฟเขียนครบทุกฟิลด์ก่อนค่อยตัดสิน
	end
	local styles = state.Styles
	local got = if type(styles) == "table" then styles[slot] else nil
	if how == nil then
		note("ยิงคำสั่งไปแล้วแต่ state ไม่เปลี่ยนใน " .. SPIN_TIMEOUT .. " วิ — น่าจะถูกเซิร์ฟเมิน")
		retryAt = os.clock() + RETRY_WAIT
		continue
	end
	if type(got) ~= "string" then
		later("อ่านผลไม่ได้: state ไม่มี Styles[" .. slot .. "]")
		continue
	end

	local gotTier = catTB.tierOf[got] or "?"
	local hit = if mode == "style" then got == wantKey else (gotTier == wantTier)
	rec.last = displayName(catTB, got)
	rec.lastRarity = gotTier
	if hit then
		rec.hits += 1
	end
	note(string.format("ได้ %s (%s) | สัญญาณ: %s | %s | skip อนิเมชัน %d ครั้ง",
		rec.last, gotTier, how, if hit then "ตรงตามที่ตั้ง" else "ไม่ตรงที่ตั้ง", skipped))
	if hit and lockOnHit then
		local locked = tryLock(slot)
		done = true
		rec.status = "ได้ " .. rec.last .. (if locked then " แล้วล็อกช่อง " .. slot .. " ไว้"
			else " แต่ล็อกช่อง " .. slot .. " ไม่ติด (หมุนรอบใหม่ทับได้)") .. " หยุดรอบนี้"
	end
end

rec.status = "หยุดแล้ว"
if pushConn then
	pcall(function()
		pushConn:Disconnect()
	end)
end
