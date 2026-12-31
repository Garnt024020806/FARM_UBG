-- Auto style roller: หมุนสุ่ม style ในร้าน Style Shop ซ้ำ ๆ จนกว่าจะได้แบบที่ตั้งไว้
-- มี 2 โหมดตามที่เลือกในเมนู
--   โหมด 1 "style ที่เจาะจง" = หมุนจนได้ style ตัวที่เลือก
--   โหมด 2 "ระดับที่กำหนด"   = หมุนจนได้ style ที่มีระดับ (ความหายาก) ตรงกับที่เลือก
--
-- v1.1 แก้ 2 จุดที่ทำให้ v1.0 ไม่ทำงานเลย (ผู้ใช้เทสแล้วรายงาน 31 ธ.ค. 2026)
--   1) ที่อยู่ของหน้าร้าน — v1.0 เขียนตายตัวว่า PlayerGui.Main.StyleShop แต่ร้านเป็น GUI ชั่วคราว
--      ที่เกมสร้าง/ลบตลอด และกรอบ ScreenGui ของ PC ก็ไม่ได้ชื่อ Main (farm_ui ใช้วิธี
--      FindFirstChild("StyleShop", true) กับร้านถุงมืออยู่ก่อนแล้ว จึงเอาวิธีเดียวกันมาใช้)
--   2) ตาราง style/ระดับ — v1.0 อ่านจาก QuickPlayLeaderboardStyleCatalog ซึ่งเป็นตารางของ
--      กระดานคะแนน quickplay ไม่ใช่ตารางหมุนของร้าน (ร้านมีระดับ Shiny, ในนั้นไม่มี)
--      v1.1 ใช้ตารางที่หน้าร้านโชว์จริงซึ่ง farm_ui เก็บไว้ (cfg.spinTable)
--   3) เพิ่มโหมด dump พิมพ์ชื่อกรอบในร้านลง console จะได้ไม่ต้องเดาโครงสร้างอีก
--
-- script ไม่แตะปุ่ม: firesignal และ Connection:Fire เป็น no-op เงียบ ๆ ใน Real (อ่านจากเอกสาร
-- API ของตัว executor เอง) การจำลองคลิกจึงดูเหมือนสำเร็จแต่ไม่มีอะไรเกิด
-- เลยส่งคำสั่ง TrySpin ชุดเดียวกับที่ปุ่มส่ง และใช้ช่อง/ของเดิมที่เกมเลือกไว้เองจาก attribute

local pl = game.Players.LocalPlayer
if not pl then
	return
end

local LOOP = 1 -- เช็คทีละ 1 วินาที (ไม่ใช่ตอนชก ไม่ต้องถี่ถึง 0.02 วิ)
local SPIN_TIMEOUT = 25 -- รอนานสุดต่อการหมุน 1 ครั้ง เกินนี้ถือว่าเกมไม่ตอบกลับมา
local SETTLE = 1.2 -- เห็นผลเปลี่ยนแล้วรอให้อนิเมชั่นจบก่อนค่อยอ่านชื่อของที่ได้
local SCAN_MISS = 5 -- ไม่เจอร้าน: เว้นห่าง ๆ ก่อนเดินหาใหม่ (recursive search ทั้ง PlayerGui แพง)
local READ_TTL = 0.3 -- ให้อ่านใหม่ทุกครั้งที่ลูปถาม (ตั้งให้น้อยกว่าจังหวะเช็ค 1 วิ)
local DUMP_LINES = 45 -- โหมด dump พิมพ์ได้มากสุดกี่บรรทัด

-- ------------------------------------------------------------ สถานะ
local store = _G.__spin or {}
_G.__spin = store
local rec = store[pl.Name] or {}
store[pl.Name] = rec
rec.log = rec.log or {}
rec.ver = "v1.1"
rec.stop = false
rec.gen = (rec.gen or 0) + 1
local myGen = rec.gen
rec.spins = 0
rec.hits = 0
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

-- ตาราง style อยู่ที่ farm_ui (dropdown ของเมนูก็สร้างจากตารางเดียวกันนี้)
local function spinTable()
	local tb = farm().spinTable
	return if type(tb) == "table" and type(tb.byName) == "table" and type(tb.tierOf) == "table" then tb else nil
end

-- ร้านเขียนชื่อตัวพิมพ์ใหญ่ บางแห่งมี (x3) หรือคำว่า Style ต่อท้าย ต้องตัดก่อนเทียบ
-- "EAGLE" / "Eagle Style" / "SLUGGER (x3)" -> "Eagle" / "Eagle" / "Slugger"
local function toName(tb, text)
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local t = text:upper():gsub("%s+", " "):match("^%s*(.-)%s*$")
	t = t:gsub("%s*%b()", "")
	t = t:gsub("[%.%?%!%-]+$", "")
	t = t:gsub("%s+STYLE$", "")
	t = t:gsub("%s+$", "")
	return tb.byName[t]
end

-- ------------------------------------------------------------ ตัวส่งคำสั่ง
-- TrySpin / TryEquipSlot ไม่ใช่ RemoteEvent ธรรมดา เกมนี้ส่งผ่าน BridgeNet2
local bridgeReady = false
local TrySpin, TryEquipSlot = nil, nil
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
	local a = mod:ReferenceBridge("TrySpin")
	local b = mod:ReferenceBridge("TryEquipSlot")
	if not a or not b then
		rec.status = "BridgeNet2 ไม่มี TrySpin/TryEquipSlot"
		return false
	end
	TrySpin, TryEquipSlot, bridgeReady = a, b, true
	return true
end

-- ------------------------------------------------------------ หาหน้าร้าน + อ่านข้อความ
local shopCache, missAt = nil, 0

-- กำลังชกอยู่ไหม = เกมเขียนชื่อคู่ชกค้างไว้ที่ CharacterData.Opponent
local function inMatch()
	local st = workspace.States:FindFirstChild(pl.Name)
	local cd = st and st:FindFirstChild("CharacterData")
	local opp = cd and cd:FindFirstChild("Opponent")
	return opp ~= nil and opp.Value ~= nil
end

-- style ที่เกมใส่อยู่จริง (server เขียนลงมาเอง เชื่อได้กว่าอ่านจากหน้าจอ)
local function equipped()
	local st = workspace.States:FindFirstChild(pl.Name)
	local pd = st and st:FindFirstChild("PlayerData")
	local s = pd and pd:FindFirstChild("Style")
	return s and s.Value
end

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

-- อ่านทุกอย่างที่ต้องการในการเดิน tree ครั้งเดียว แล้ว cache ไว้ READ_TTL วินาที
-- current = style ที่ร้านโชว์อยู่, spinsLeft/pity/lucky = เลขบนหน้าจอ
-- ไม่เก็บ "รายชื่อ style ที่เห็นในร้าน" ไว้ใช้เทียบก่อน/หลัง เพราะแผง odds เขียนชื่อไว้
-- ครบทุกตัวอยู่แล้ว การขยายแผงจะทำให้เข้าใจผิดว่าหมุนได้ของใหม่
local readCache = { at = 0, shop = nil, data = nil }

local function readShop(shop, tb)
	if readCache.shop == shop and readCache.data and os.clock() - readCache.at < READ_TTL then
		return readCache.data
	end
	local out = { current = nil, spinsLeft = nil, pity = nil, lucky = nil, slotAt = nil, styleAt = nil, slotHost = nil }
	local anchor = nil
	for _, d in ipairs(shop:GetDescendants()) do
		-- เกมเขียนว่าช่องไหนถูกเลือกไว้เป็น attribute ของกรอบ (ปุ่มหมุนอ่านจากตรงนี้)
		-- ไม่รู้แน่ชัดว่าอยู่กรอบไหน จึงเก็บจากกรอบแรกที่เจอ
		if out.slotAt == nil then
			local a = d:GetAttribute("DisplayedStyleSlot")
			local b = d:GetAttribute("DisplayedStyle")
			if a ~= nil or b ~= nil then
				out.slotAt = a
				out.styleAt = b
				out.slotHost = d:GetFullName()
			end
		end
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible then
			local t = d.Text
			if type(t) == "string" and t ~= "" then
				local up = t:upper()
				if up:find("^SPINS LEFT") then
					out.spinsLeft = tonumber((up:match("(%d+)")))
				elseif up:find("^LUCKY SPINS") then
					out.lucky = tonumber((up:match("(%d+)")))
				elseif up:find("^PITY") then
					out.pity = tonumber((up:match("(%d+)")))
				end
				if up:find("CURRENT STYLE") then
					anchor = d.Parent
				end
			end
		end
	end
	-- หัวข้อ "CURRENT STYLE:" อยู่คนละกรอบกับค่า (ค่าคือชื่อตัวใหญ่) มองหาจากพี่น้องร่วมพ่อ
	if anchor then
		for _, d in ipairs(anchor:GetChildren()) do
			if d:IsA("TextLabel") then
				local n = toName(tb, d.Text)
				if n then
					out.current = n
					break
				end
			end
		end
	end
	-- ถ้าอ่านจากหน้าจอไม่เจอ ใช้ style ที่เกมใส่ไว้จริงเป็นตัวสำรอง (ค่าเดียวกันตอนไม่ได้หมุนทับ)
	if not out.current then
		out.current = toName(tb, equipped())
	end
	readCache = { at = os.clock(), shop = shop, data = out }
	return out
end

-- พิมพ์โครงสร้างร้านลง console (โหมด dump) เพื่อหยุดการเดาชื่อกรอบ
local function dumpShop(shop)
	local lines = 0
	for _, d in ipairs(shop:GetDescendants()) do
		if lines >= DUMP_LINES then
			note("dump ครบ " .. DUMP_LINES .. " บรรทัดแล้ว (ปิดสวิตช์ dump ได้)")
			return
		end
		local extra = ""
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			extra = " text=" .. tostring(d.Text):gsub("\n", " "):sub(1, 30)
		end
		local a = d:GetAttribute("DisplayedStyleSlot")
		local b = d:GetAttribute("DisplayedStyle")
		if a ~= nil or b ~= nil then
			extra = extra .. " | DisplayedStyleSlot=" .. tostring(a) .. " DisplayedStyle=" .. tostring(b)
		end
		print(string.format("[spin-dump] %s %s%s", d.ClassName, d.Name, extra))
		lines += 1
	end
end

-- ------------------------------------------------------------ ยิงคำสั่ง
-- เกมเขียนไว้ที่กรอบร้านว่าตอนนี้อันไหนถูกเลือกอยู่ (attribute) ต้องใช้ค่าของเกม
-- เพราะเซิร์ฟเวอร์ตรวจว่า Slot/Style ตรงกับที่หน้าร้านแสดงจริง
local function fireSpin(shop, slot, shown)
	local guid = game:GetService("HttpService"):GenerateGUID(false)
	pcall(function()
		shop:SetAttribute("NormalSpinRequestId", guid)
	end)
	local ok, err = pcall(function()
		TrySpin:Fire({ RequestId = guid, Slot = slot, Style = shown })
	end)
	return ok, err
end

-- ผลของการหมุนไม่มีปุ่มส่งกลับมา จึงวัดจาก 3 สัญญาณที่เกมเขียนเอง (คืนชื่อสัญญาณที่เจอ)
local function waitResult(shop, tb, before)
	local beforeEquip = equipped()
	local beforeLeft = before.spinsLeft
	local deadline = os.clock() + SPIN_TIMEOUT
	while alive() and os.clock() < deadline do
		task.wait(1) -- จังหวะเช็คผล: สปิน 1 ครั้งอนิเมชั่นยาวเกินนี้เยอะ
		local now = readShop(shop, tb)
		if now.spinsLeft and beforeLeft and now.spinsLeft < beforeLeft then
			return "สปินลด", now
		end
		if now.current and now.current ~= before.current then
			return "โชว์เปลี่ยน", now
		end
		local eq = equipped()
		if eq and eq ~= beforeEquip then
			return "ใส่อยู่เปลี่ยน", now
		end
	end
	return nil, nil
end

local function tryEquip(slot)
	if type(slot) ~= "number" then
		note("ใส่ style ให้ไม่ได้ เพราะเกมไม่ได้บอกว่าเลือกช่องไหน")
		return
	end
	local ok, err = pcall(function()
		TryEquipSlot:Fire(slot)
	end)
	note(if ok then "สั่งใส่ style ช่อง " .. slot else "สั่งใส่ไม่สำเร็จ " .. tostring(err):sub(1, 70))
end

-- ------------------------------------------------------------ ลูปหลัก
local wasOn = false
local dumpedFor = nil
while alive() do
	task.wait(LOOP)

	if not yes("spinOn", false) then
		rec.status = "ปิดอยู่"
		wasOn = false
		continue
	end
	-- เปิดสวิตช์ใหม่ = เริ่มนับรอบใหม่ ไม่งั้นพอชนเพดานครั้งแล้วจะไม่มีทางหมุนอีกเลย
	if not wasOn then
		wasOn = true
		rec.spins = 0
		rec.hits = 0
	end

	local tb = spinTable()
	if not tb then
		rec.status = "ตาราง style ยังไม่มี (เปิดเมนู farm_ui ก่อน)"
		continue
	end

	if not ensureBridge() then
		continue
	end

	if inMatch() then
		rec.status = "กำลังชกอยู่ รอให้จบแมทก่อน"
		continue
	end

	local shop = shopFrame()
	if not shop then
		rec.status = "ไม่เจอร้าน StyleShop ใน PlayerGui (เปิดร้าน style ค้างไว้)"
		continue
	end

	-- dump ทีละครั้งต่อร้านหนึ่งกรอบ (ร้านถูกสร้างใหม่ได้ตลอด)
	if yes("spinDump", false) and dumpedFor ~= shop then
		dumpedFor = shop
		note("dump โครงสร้างร้านลง console (กด F9 ใน Real)")
		dumpShop(shop)
	end

	local mode = if str("spinMode", "style") == "rarity" then "rarity" else "style"
	local wantName = str("spinStyle", "")
	local wantTier = str("spinRarity", "")
	local maxSpins = math.max(1, math.floor(num("spinMax", 40)))
	local equip = yes("spinEquip", true)

	if mode == "style" and not tb.byName[tostring(wantName):upper()] then
		note("style ที่เลือกไม่อยู่ในตารางร้าน (" .. wantName .. ") เลือกใหม่ในเมนู")
		continue
	end
	local tierOK = false
	for _, t in ipairs(tb.tiers or {}) do
		if t == wantTier then
			tierOK = true
		end
	end
	if mode == "rarity" and not tierOK then
		note("ระดับที่เมนูส่งมาไม่รู้จัก: " .. wantTier)
		continue
	end

	local data = readShop(shop, tb)

	-- เกมเขียนไว้ที่กรอบร้านว่าตอนนี้อันไหนถูกเลือกอยู่ ต้องใช้ค่าของเกม
	-- เพราะเซิร์ฟเวอร์ตรวจว่า Slot/Style ตรงกับที่หน้าร้านแสดงจริง
	local slot = shop:GetAttribute("DisplayedStyleSlot") or data.slotAt
	local shown = shop:GetAttribute("DisplayedStyle") or data.styleAt
	if type(slot) ~= "number" or type(shown) ~= "string" then
		-- แยก 2 เคสให้ตอนอ่าน log: ไม่มี attribute เลย (เกมไม่ได้เลือกช่อง) กับ มีแต่ค่าไม่ใช่แบบที่รอ
		rec.status = if data.slotHost then "attribute อยู่ที่ " .. data.slotHost .. " แต่ค่าไม่ตรง (slot="
			.. tostring(slot) .. " style=" .. tostring(shown) .. ")"
		else "เกมยังไม่ได้เลือกช่อง style — คลิกช่องในร้าน 1 ครั้งก่อน"
		continue
	end
	local locked = shop:FindFirstChild("CurrentSlotLocked", true)
	if locked and locked.Value == true then
		rec.status = "ช่องที่เลือกถูกล็อกอยู่ (เกมไม่ยอมให้หมุนช่องนี้)"
		continue
	end

	rec.last = data.current or "?"
	rec.lastRarity = if data.current then (tb.tierOf[data.current] or "?") else "?"
	local nowTier = if data.current then tb.tierOf[data.current] else nil

	if (mode == "style" and data.current == wantName) or (mode == "rarity" and nowTier == wantTier) then
		rec.status = "ได้ " .. tostring(data.current) .. " ตามที่ตั้งแล้ว หยุดหมุน"
		continue
	end

	if rec.spins >= maxSpins then
		rec.status = "หมุนครบ " .. maxSpins .. " ครั้งแล้วไม่ได้ของ (ปิดแล้วเปิดใหม่เพื่อเริ่มนับใหม่)"
		continue
	end
	if data.spinsLeft ~= nil and data.spinsLeft <= 0 then
		note("สปินเหลือ 0 ครั้ง — script นี้ไม่ซื้อสปินให้เอง")
		continue
	end

	rec.spins += 1
	local fired, ferr = fireSpin(shop, slot, shown)
	if not fired then
		note("ส่งคำสั่งหมุนไม่ได้ " .. tostring(ferr):sub(1, 70))
		rec.spins -= 1
		continue
	end
	note(string.format("หมุนครั้งที่ %d ช่อง %s ของเดิม %s (สปินเหลือ %s)",
		rec.spins, tostring(slot), shown, tostring(data.spinsLeft)))

	local how, after = waitResult(shop, tb, data)
	if not how then
		note("หมุนไปแล้วแต่ไม่เห็นอะไรเปลี่ยนใน " .. SPIN_TIMEOUT .. " วิ = คำสั่งไม่ออก หรืออ่านผลไม่ถูกจุด")
		continue
	end

	task.wait(SETTLE)
	after = readShop(shop, tb)
	local got = after.current or data.current or "?"
	local tier = tb.tierOf[got] or "?"
	rec.last = got
	rec.lastRarity = tier
	local hit = if mode == "style" then got == wantName else (tier == wantTier)
	if hit then
		rec.hits += 1
	end
	note(string.format("ได้ %s (%s) | สัญญาณที่เจอ: %s | %s",
		got, tier, how, if hit then "ตรงตามที่ตั้ง" else "ไม่ตรงที่ตั้ง"))
	if hit and equip then
		tryEquip(slot)
	end
end

rec.status = "หยุดแล้ว"
