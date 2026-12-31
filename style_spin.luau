-- Auto style roller: หมุนสุ่ม style ในร้าน Style Shop ซ้ำ ๆ จนกว่าจะได้แบบที่ตั้งไว้ แล้วใส่ให้เลย
-- มี 2 โหมดตามที่เลือกในเมนู
--   โหมด 1 "style ที่เจาะจง" = หมุนจนได้ style ตัวที่เลือก
--   โหมด 2 "ระดับที่กำหนด"   = หมุนจนได้ style ที่มีระดับ (rarity = ความหายาก) ตรงกับที่เลือก
-- script ส่งคำสั่งชุดเดียวกับที่ปุ่มในเกมส่ง คือ TrySpin:Fire({RequestId, Slot, Style})
-- และ TryEquipSlot:Fire(เลขช่อง) ชื่อทั้งหมดอ่านจากโค้ดจริงของเกม ไม่ได้เดา
-- script ไม่แตะปุ่ม ไม่แก้ค่าในเกม และจะหมุนเฉพาะตอนที่ไม่มีแมทกำลังชกอยู่เท่านั้น

local pl = game.Players.LocalPlayer
if not pl then
	return
end

local farm = _G.__farm or {}
_G.__farm = farm

local LOOP = 1 -- เช็คทีละ 1 วินาที (ไม่ใช่ตอนชก ไม่ต้องถี่ถึง 0.02 วิ)
local SPIN_TIMEOUT = 20 -- รอนานสุดต่อการหมุน 1 ครั้ง เกินนี้ถือว่าเกมไม่ตอบกลับมา
local SETTLE = 0.9 -- พอเห็นผลเปลี่ยนแล้วรอให้อีกร้านเขียนข้อความใหม่ก่อนค่อยอ่านซ้ำ
local RARITIES = { Uncommon = true, Rare = true, Mythic = true, Legendary = true, Limited = true }

local store = _G.__spin or {}
_G.__spin = store
local rec = store[pl.Name] or {}
store[pl.Name] = rec
rec.log = rec.log or {}
rec.ver = "v1.0"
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

local function num(key, dflt)
	return tonumber(farm[key]) or dflt
end
local function str(key, dflt)
	local v = farm[key]
	return if type(v) == "string" and v ~= "" then v else dflt
end
local function yes(key, dflt)
	local v = farm[key]
	return if v == nil then dflt else v == true
end

-- ------------------------------------------------------------ ตัวส่งคำสั่ง
-- TrySpin / TryEquipSlot ไม่ใช่ RemoteEvent ธรรมดา เกมนี้ส่งผ่าน BridgeNet2
-- (ระบบส่งข้อความที่เกมเขียนขึ้นเอง ต้องผ่านตัวเชื่อมที่เกมใช้ เซิร์ฟเวอร์จึงรับ)
local bridgeReady = false
local TrySpin, TryEquipSlot = nil, nil
local function ensureBridge()
	if bridgeReady then
		return true
	end
	local bn = game:GetService("ReplicatedFirst"):FindFirstChild("BridgeNet2")
	if not bn then
		return false
	end
	local ok, mod = pcall(require, bn)
	if not ok or type(mod) ~= "table" or type(mod.ReferenceBridge) ~= "function" then
		return false
	end
	local a = mod:ReferenceBridge("TrySpin")
	local b = mod:ReferenceBridge("TryEquipSlot")
	if not a or not b then
		return false
	end
	TrySpin, TryEquipSlot, bridgeReady = a, b, true
	return true
end

-- ------------------------------------------------------------ ตาราง style
-- เกมมีตารางอยู่ก้อนเดียวชื่อ QuickPlayLeaderboardStyleCatalog (id, ชื่อที่โชว์, ระดับ, ชื่อ alias)
-- ใช้ตอบ 2 คำถาม: ชื่อที่เราเลือกคือ id อะไร กับ style ที่ได้มาหายากระดับไหน
-- ของที่ไม่อยู่ในตาราง (เช่น style เปลวที่เกมพ่วงเข้ากับตัวเดิม) จะได้ "?" และไม่ถือว่าสำเร็จ
local cat = { byId = {}, byDisplay = {}, rarity = {}, alias = {}, loaded = false, bad = false }
local function loadCatalog()
	if cat.loaded or cat.bad then
		return
	end
	local v = game:GetService("ReplicatedStorage"):FindFirstChild("QuickPlayLeaderboardStyleCatalog")
	local hs = game:GetService("HttpService")
	local ok, data = pcall(function()
		return hs:JSONDecode(v.Value)
	end)
	if not ok or type(data) ~= "table" or type(data.styles) ~= "table" then
		cat.bad = true
		note("อ่านตาราง style ของเกมไม่สำเร็จ ยังไม่หมุน")
		return
	end
	for _, s in ipairs(data.styles) do
		if type(s.id) == "string" then
			cat.byId[s.id:lower()] = s.id
			if type(s.name) == "string" then
				cat.byDisplay[s.name:lower()] = s.id
			end
			cat.rarity[s.id] = s.rarity
		end
	end
	for from, to in pairs(data.aliases or {}) do
		cat.alias[from:lower()] = to
	end
	cat.loaded = true
end

-- ข้อความที่ร้านแสดง อาจเป็น id / ชื่อที่โชว์ / ชื่อ alias → แปลงเป็น id จริง
local function toId(text)
	if type(text) ~= "string" then
		return nil
	end
	local k = text:lower():match("^%s*(.-)%s*$")
	return cat.byId[k] or cat.byDisplay[k] or cat.alias[k]
end

local function rarityOf(id)
	return cat.rarity[id] or "?"
end

-- ------------------------------------------------------------ อ่านหน้าร้าน
local function shopFrame()
	local pg = pl:FindFirstChild("PlayerGui")
	local main = pg and pg:FindFirstChild("Main")
	return main and main:FindFirstChild("StyleShop")
end

-- ข้อความ style ในช่องที่ n กับชื่อกรอบที่เจอจริง (ช่องว่างร้านเขียนไว้ว่า "NONE")
local function slotText(shop, n)
	local slots = shop:FindFirstChild("Slots")
	if not slots then
		return nil, nil
	end
	for _, name in ipairs({ "Slot" .. n, "ExtraSlot" .. n, "ExtraSlot" }) do
		local f = slots:FindFirstChild(name)
		local m = f and f:FindFirstChild("Main")
		local lbl = m and m:FindFirstChild("StyleName")
		if lbl then
			return lbl.Text, name
		end
	end
	return nil, nil
end

-- กำลังชกอยู่ไหม = เกมเขียนชื่อคู่ชกค้างไว้ที่ CharacterData.Opponent
local function inMatch()
	local st = workspace.States:FindFirstChild(pl.Name)
	local cd = st and st:FindFirstChild("CharacterData")
	local opp = cd and cd:FindFirstChild("Opponent")
	return opp ~= nil and opp.Value ~= nil
end

-- เหลือสปินกี่ครั้งที่ไม่เสียเงิน + ราคาต่อครั้งถ้าต้องซื้อ (ใช้เกณฑ์เดียวกับปุ่มในเกมอ่าน)
local function spinCost(shop)
	local spin = shop:FindFirstChild("Spin")
	if not spin then
		return nil
	end
	local function digits(inst)
		if not inst then
			return 0
		end
		return tonumber((inst.Text:gsub("%D", ""))) or 0
	end
	local left = spin:FindFirstChild("SpinsLeft")
	return {
		free = if left and left.Visible then digits(left) else 0,
		cost = digits(spin:FindFirstChild("Price")),
	}
end

-- ------------------------------------------------------------ ยิงคำสั่ง
local function fireSpin(shop, slot, shown)
	local guid = game:GetService("HttpService"):GenerateGUID(false)
	-- ปุ่มในเกมเองก็เขียน RequestId ไว้ที่กรอบร้านก่อนยิง ทำตามให้ตรงกัน
	pcall(function()
		shop:SetAttribute("NormalSpinRequestId", guid)
	end)
	return pcall(function()
		TrySpin:Fire({ RequestId = guid, Slot = slot, Style = shown })
	end)
end

-- ผลของการหมุนไม่มีปุ่มบอก จึงวัดด้วยการดูว่าข้อความในช่องเปลี่ยน หรือ style ที่ใส่อยู่เปลี่ยน
local function waitResult(shop, n, beforeText, beforeStyle, secs)
	local pd = workspace.States:FindFirstChild(pl.Name)
	pd = pd and pd:FindFirstChild("PlayerData")
	local styleVal = pd and pd:FindFirstChild("Style")
	local deadline = os.clock() + secs
	while alive() and os.clock() < deadline do
		local now = slotText(shop, n)
		if now and now ~= beforeText then
			return true
		end
		if styleVal and styleVal.Value ~= beforeStyle then
			return true
		end
		task.wait(0.25)
	end
	return false
end

local function tryEquip(n)
	local ok, err = pcall(function()
		TryEquipSlot:Fire(n)
	end)
	note(if ok then "ใส่ style ช่อง " .. n .. " ให้แล้ว" else "สั่งใส่เองไม่สำเร็จ " .. tostring(err):sub(1, 70))
end

-- ข้อความที่ได้ มาตรงตามที่ตั้งไว้ไหม
local function matched(text, mode, wantStyle, wantRarity)
	local id = toId(text)
	if not id then
		return false, "?"
	end
	local rar = rarityOf(id)
	if mode == "rarity" then
		return rar == wantRarity, rar
	end
	return id == wantStyle, rar
end

-- ------------------------------------------------------------ ลูปหลัก
local wasOn = false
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

	if not ensureBridge() then
		note("หาตัวส่งคำสั่งของเกมไม่เจอ (BridgeNet2) ยังไม่หมุน")
		continue
	end

	loadCatalog()
	if cat.bad then
		continue
	end

	if inMatch() then
		rec.status = "กำลังชกอยู่ รอให้จบแมทก่อน"
		continue
	end

	local shop = shopFrame()
	if not shop then
		note("หน้าร้าน style ยังไม่โผล่ในเครื่องนี้ เปิดร้าน style ครั้งหนึ่งก่อน")
		continue
	end

	local mode = if str("spinMode", "style") == "rarity" then "rarity" else "style"
	local wantRaw = str("spinStyle", "")
	local wantStyle = toId(wantRaw) or wantRaw
	local wantRarity = str("spinRarity", "Legendary")
	local slotN = math.floor(num("spinSlot", 1))
	local maxSpins = math.floor(num("spinMax", 40))
	local maxCash = math.floor(num("spinCash", 0))
	local equip = yes("spinEquip", true)
	slotN = math.max(1, math.min(3, slotN))
	maxSpins = math.max(1, maxSpins)

	if mode == "style" and not cat.byId[tostring(wantStyle):lower()] then
		note("style ที่เลือกไม่อยู่ในตารางของเกม (" .. wantStyle .. ") เลือกใหม่ในเมนู")
		continue
	end
	if mode == "rarity" and not RARITIES[wantRarity] then
		note("ระดับที่เมนูส่งมาไม่รู้จัก: " .. wantRarity)
		continue
	end

	local shown, slotName = slotText(shop, slotN)
	if not shown then
		note("หาช่อง style ที่ " .. slotN .. " ในร้านไม่เจอ เปลี่ยนช่องในเมนูได้")
		continue
	end

	if slotName ~= "Slot" .. slotN then
		-- ชื่อกรอบไม่ตรงกับสูตรเลขช่องของปุ่มในเกม (ExtraSlot = ช่องที่ซื้อเพิ่ม) ส่งเลขตามที่เกมใช้
		slotN = if slotName == "ExtraSlot" then 10000 else tonumber((slotName:gsub("%D", ""))) or slotN
	end

	local okNow, curRar = matched(shown, mode, wantStyle, wantRarity)
	rec.last = shown
	rec.lastRarity = curRar
	if okNow then
		rec.status = "ช่องนี้ได้ตามที่ตั้งแล้ว (" .. shown .. ") หยุดหมุน"
		continue
	end

	local cost = spinCost(shop)
	if not cost then
		note("หาปุ่มหมุนในร้านไม่เจอ")
		continue
	end
	if rec.spins >= maxSpins then
		rec.status = "หมุนครบ " .. maxSpins .. " ครั้งแล้วไม่ได้ของ (ปิดแล้วเปิดใหม่เพื่อเริ่มนับใหม่)"
		continue
	end
	if cost.free <= 0 and cost.cost > maxCash then
		note(string.format(
			"สปินฟรีหมดแล้ว ครั้งต่อไปคิด %d เงิน แต่ตั้งเพดานไว้ %d = หยุด",
			cost.cost,
			maxCash
		))
		continue
	end

	local beforeStyle = (function()
		local pd = workspace.States:FindFirstChild(pl.Name)
		pd = pd and pd:FindFirstChild("PlayerData")
		local s = pd and pd:FindFirstChild("Style")
		return s and s.Value
	end)()

	rec.spins += 1
	note(string.format(
		"หมุนครั้งที่ %d ช่อง %s ของเดิม %s (สปินฟรีเหลือ %d)",
		rec.spins,
		tostring(slotN),
		shown,
		cost.free
	))

	local fired, ferr = fireSpin(shop, slotN, shown)
	if not fired then
		note("ส่งคำสั่งหมุนไม่ได้ " .. tostring(ferr):sub(1, 70))
		rec.spins -= 1
		continue
	end

	if not waitResult(shop, slotN, shown, beforeStyle, SPIN_TIMEOUT) then
		note("หมุนไปแล้วแต่ไม่เห็นอะไรเปลี่ยนใน " .. SPIN_TIMEOUT .. " วิ (ช่องเดิม " .. shown .. ")")
		continue
	end

	task.wait(SETTLE)
	local got = slotText(shop, slotN) or shown
	local hit, rar = matched(got, mode, wantStyle, wantRarity)
	rec.last = got
	rec.lastRarity = rar
	if hit then
		rec.hits += 1
		note("ได้ " .. got .. " (" .. rar .. ") ตรงตามที่ตั้ง" .. (if equip then " กำลังใส่ให้" else ""))
		if equip then
			tryEquip(slotN)
		end
	else
		note("ได้ " .. got .. " (" .. rar .. ") ไม่ตรงที่ตั้ง")
	end
end

rec.status = "หยุดแล้ว"
