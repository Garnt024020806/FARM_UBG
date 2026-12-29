-- Auto-claim: walks every tab of the Quests menu and clicks the gloves the game itself marks as
-- claimable, so finished quests pay out without anyone opening the menu. Runs as a repeating pass.
-- Claims go through the real UI handlers, so the server sees exactly what a player click would send.
-- Three Winter quests are on the skip list (SKIP_QUESTS below) because their rewards are the Gilgamesh
-- items to be claimed by hand. Leaving those cards alone is not enough on its own: the bottom Claim All
-- button takes the whole tab in one go (QuestController.RequestClaimAllRewards fires with {tab =
-- activeTab}), so Claim All is suppressed on any tab that currently holds a protected quest.

local pl = game.Players.LocalPlayer

local farm = _G.__farm or {}
_G.__farm = farm

-- ค่าพวกนี้ใช้ได้ตอนที่ไม่ได้เปิดเมนู farm_ui (เมนูจะเขียนค่าใหม่ลง _G.__farm ทุกครั้งที่ขยับ)
local SCAN = 15
local TAB_SETTLE = 0.5
local CLICK_GAP = 0.4
local MAX_PER_TAB = 40

-- ห้ามกดclaim 3 quest นี้ (ชื่อต้องตรงกับที่แสดงบนการ์ด) ของที่เหลือใน tab เดิมยังclaimได้ตามปกติ
-- อยากรวม "Lost & Found" (200 knockdowns ได้ Gilgamesh อีกใบ) ก็เพิ่มชื่อลงในตารางนี้บรรทัดเดียว
local SKIP_QUESTS = {
	"Jollysome's Gift",
	"Festive Re-Roll",
	"Christmas Unusual",
}

local gui = pl.PlayerGui:WaitForChild("QuestsGui")
local quest = gui:WaitForChild("Quest")
local topButtons = quest:WaitForChild("TopButtons")
local frame = quest:WaitForChild("ScrollCanvas"):WaitForChild("ScrollingFrame")
local claimAll = quest:FindFirstChild("Bottom") and quest.Bottom:FindFirstChild("ClaimButton")
local playerData = workspace.States:WaitForChild(pl.Name):WaitForChild("PlayerData")

local store = _G.__quest or {}
_G.__quest = store
local rec = store[pl.Name] or {}
store[pl.Name] = rec
rec.log = {}
rec.ver = "v2.5"
rec.stop = false
rec.gen = (rec.gen or 0) + 1
local myGen = rec.gen
rec.claims = 0
rec.held = {}
rec.cash = playerData.Cash.Value
rec.phase = "boot"
rec.status = "boot"

-- STATE.alive() is shared through the global STATE table, so a reloaded copy cannot tell that it is
-- the retired one and keeps clicking. The generation counter in the shared record does that instead.
local function alive()
	return rec.gen == myGen and not rec.stop
end

local function note(msg)
	table.insert(rec.log, string.format("[%.1f %s] %s", os.clock(), rec.ver, msg))
	if #rec.log > 40 then
		table.remove(rec.log, 1)
	end
end

-- หาจากลูกชั้นตรงก่อน (FindFirstChild แบบไม่ recur) ถ้าไม่มีค่อย recur เหมือนเดิม
-- ปกติได้ instance เดิม เพราะชื่อลูกใต้ parent เดียวกันซ้ำกันไม่ได้ ถ้ามีชื่อซ้ำคนละชั้น
-- ลำดับที่ recursion เจอไม่รับประกัน จึงบอกไม่ได้ว่าตัวไหน "ถูกต้อง" — แต่ลูกชั้นตรงคือตัวที่ UI ใช้จริง
-- ประโยคหลักคือทาง recur ต้องเดิน descendants ทั้งใต้การ์ด ซึ่งคืองานหนักที่สุดของ claimable()
local function textOf(inst, name)
	local label = inst:FindFirstChild(name) or inst:FindFirstChild(name, true)
	local ok, value = pcall(function()
		return label and label.Text
	end)
	if ok and type(value) == "string" then
		return value
	end
	return "?"
end

local function click(btn)
	local ok, err = pcall(firesignal, btn.Activated)
	if not ok then
		note("click failed " .. tostring(err))
	end
	return ok
end

local function tabs()
	local out = {}
	for _, btn in topButtons:GetChildren() do
		if btn:IsA("GuiButton") and btn.Visible then
			table.insert(out, btn)
		end
	end
	return out
end

-- ชื่อการ์ดในเกมสร้างจาก title ของ quest (Christmas Unusual -> Quest_winter_christmas_unusual_Holder)
-- เลยเทียบแบบลบตัวพิมพ์ใหญ่และเครื่องหมายออก แล้วเช็คทั้ง title และชื่อ instance เผื่อเกมเปลี่ยนข้อความ
local function norm(s)
	local plain = (tostring(s or ""):gsub("<.->", ""))
	return (plain:lower():gsub("[^a-z0-9]", ""))
end

-- สร้างรายการที่ข้ามใหม่ทุกรอบที่สแกน เพราะในเมนูมีสวิตช์ "ข้าม <เควสต์>" ให้เปิด/ปิดได้
-- ถ้าไม่ได้เปิดเมนู เลยใช้รายชื่อใน SKIP_QUESTS ทั้งหมด
local function buildSkip()
	local out = {}
	for _, name in ipairs(SKIP_QUESTS) do
		local keep = true
		if type(farm.questSkip) == "table" then
			keep = farm.questSkip[name] ~= false
		end
		if keep then
			out[norm(name)] = true
		end
	end
	return out
end

local skipSet = buildSkip()

-- memo ของ norm() ที่มีอายุแค่ 1 รอบของ claimTab (สร้างใหม่ทุกครั้งที่เรียก claimTab)
-- norm() เป็น pure function = ค่าเดิมต้องได้ผลเดิมเสมอ เลยจำไว้ได้ปลอดภัย
-- และไม่ค้างข้าม pass เพราะ skipSet ถูก buildSkip() ใหม่ทุก pass ที่โต๊ะ/สวิตช์ในเมนูอาจเปลี่ยน
local function normCached(s, memo)
	local raw = tostring(s or "")
	local hit = memo[raw]
	if hit == nil then
		hit = norm(raw)
		memo[raw] = hit
	end
	return hit
end

local function isProtected(key, title, memo)
	if skipSet[normCached(title, memo)] then
		return true
	end
	local slug = normCached(key, memo)
	for name in pairs(skipSet) do
		if #name > 3 and slug:find(name, 1, true) then
			return true
		end
	end
	return false
end

local function claimable(memo)
	local out = {}
	for _, holder in frame:GetChildren() do
		local card = holder:FindFirstChildOfClass("ImageLabel") or holder
		local btn = card:FindFirstChild("ClaimButton")
		if btn and btn.Active then
			local title = textOf(card, "Title")
			table.insert(out, {
				key = holder.Name,
				title = title,
				progress = textOf(card, "ProgressText"),
				btn = btn,
				prot = isProtected(holder.Name, title, memo),
			})
		end
	end
	return out
end

-- ตรวจแค่ใบที่เพิ่งกดว่ายังกดได้อยู่ไหม แทนที่จะสแกนทั้ง frame เพื่อหาคำตอบคำเดียว
-- เงื่อนไขเดียวกับที่ claimable() ใช้ตัดสินใบหนึ่งใบเป๊ะ ๆ (ชื่อลูกใน parent เดียวกันไม่ซ้ำ จึงชี้เป้าได้)
local function stillClaimable(key)
	local holder = frame:FindFirstChild(key)
	if not holder then
		return false
	end
	local card = holder:FindFirstChildOfClass("ImageLabel") or holder
	local btn = card:FindFirstChild("ClaimButton")
	return (btn ~= nil) and btn.Active
end

local function bulkCount()
	if not (claimAll and claimAll.Visible and claimAll.Active) then
		return 0
	end
	local badge = claimAll:FindFirstChild("Count") or claimAll:FindFirstChild("Count", true)
	if not badge then
		return 1
	end
	local ok, value = pcall(function()
		return badge.Text
	end)
	return (ok and tonumber(value)) or 0
end

local function claimTab(label)
	local got = 0
	local skipped = {}
	local names = {}
	-- memo + รายการที่สแกนไว้ ใช้เฉพาะใน claimTab ครั้งนี้ครั้งเดียว (อายุสั้นเท่าฟังก์ชัน)
	local memo = {}
	local scan = claimable(memo)
	for _, entry in scan do
		if entry.prot then
			table.insert(names, entry.title)
		end
	end
	table.sort(names)
	-- แจ้งเฉพาะตอนที่รายการเปลี่ยน ไม่งั้น log จะเต็มไปด้วยบรรทัดเดิมทุก 15 วินาที
	local mark = table.concat(names, "+")
	rec.held = rec.held or {}
	if rec.held[label] ~= mark then
		rec.held[label] = mark
		if #names == 0 then
			note("skip-list: nothing ready on " .. label)
		else
			note(string.format("%s: leaving [%s] for you, claim-all held too", label, mark))
		end
	end
	local bulk = bulkCount()
	-- ระหว่าง scan ข้างบนกับบรรทัดนี้ไม่มีการ yield ใด ๆ (bulkCount อ่าน property อย่างเดียว)
	-- ถ้าไม่ได้กด claim-all จึงใช้รายการเดิมต่อได้เป๊ะ ๆ พอมีคลิก (หรือลองคลิก) ค่อยทิ้งแล้วสแกนใหม่
	local pending = scan
	if bulk > 0 and #names == 0 then
		pending = nil
		if click(claimAll) then
			note(string.format("claim-all %d on %s", bulk, label))
			task.wait(CLICK_GAP)
		end
	end
	while got < MAX_PER_TAB and alive() do
		local list = pending or claimable(memo)
		pending = nil
		local target
		for _, entry in list do
			-- เช็ค entry.prot ทุกรอบที่ดูรายการ เพราะ quest อาจเพิ่งกดได้ระหว่างวน
			if (not entry.prot) and (not skipped[entry.key]) then
				target = entry
				break
			end
		end
		if not target then
			break
		end
		click(target.btn)
		task.wait(CLICK_GAP)
		-- เดิมสแกนทั้ง frame เพื่อหา key เดียว = full scan ใบที่ 2 ต่อ 1 คลิก
		local still = stillClaimable(target.key)
		if still then
			skipped[target.key] = true
			note(string.format("stuck %s/%s, skipped", label, target.title))
		else
			got += 1
			rec.claims += 1
			note(string.format("claimed %s/%s (%s)", label, target.title, target.progress))
		end
	end
	return got
end

local homeCard = (frame:FindFirstChildOfClass("Frame") or frame:GetChildren()[1])
homeCard = homeCard and homeCard.Name
note("home tab card " .. tostring(homeCard))

local function goHome()
	if not homeCard then
		return
	end
	for _, btn in tabs() do
		if click(btn) then
			task.wait(TAB_SETTLE)
			if frame:FindFirstChild(homeCard) then
				return
			end
		end
	end
end

STATE.onCleanup(function()
	goHome()
	if rec.gen == myGen then
		rec.status = "cleanup"
		rec.phase = "done"
		rec.stop = true
	end
end)

rec.phase = "scanning"
while alive() do
	if farm.questOn == false then
		rec.phase = "off"
		task.wait(0.5)
	else
		skipSet = buildSkip()
		local total = 0
		for _, btn in tabs() do
			if not alive() or farm.questOn == false then
				break
			end
			if click(btn) then
				task.wait(TAB_SETTLE)
				total += claimTab(btn.Name)
			end
		end
		goHome()
		rec.cash = playerData.Cash.Value
		if total > 0 then
			note(string.format("pass done, %d claims, cash=%d", total, rec.cash))
		end
		rec.phase = "waiting"
		local until_ = os.clock() + (tonumber(farm.questScan) or SCAN)
		while os.clock() < until_ and alive() and farm.questOn ~= false do
			task.wait(0.2)
		end
		rec.phase = "scanning"
	end
end
