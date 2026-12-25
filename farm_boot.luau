-- ตัวปลุกฟาร์ม: วางในโฟลเดอร์ autoexec ของ Real ให้เกมรันอัตโนมัติทุกครั้งที่เข้าเซิร์ฟเวอร์
-- ปัญหาเดิม: script ทั้ง 4 ตายตอนที่ถูกเตะออกจากเกม (Roblox สร้าง:new DataModel ใหม่ทั้งก้อน)
-- ทำให้ฟาร์มหยุดเงียบๆ และ anti-AFK ก็ไม่ทำงานแล้ว ต้องกลับมาคลิกเปิดใหม่ทุกครั้ง
-- ไฟล์นี้อ่าน script 4 ตัวจาก workspace/garnfarm แล้วรันให้ (copy ไฟล์ไปไว้ที่นั่นทุกครั้งที่แก้)
--
-- ต้องแก้ค่า 2 จุดนี้ถ้าย้ายไฟล์หรือย้ายเกม:
--   PLACE = id ของแมพที่ชก (13621938427)
--   DIR = โฟลเดอร์ใน workspace ของ Real ที่เก็บไฟล์ script
local PLACE = 13621938427
local DIR = "garnfarm/"
local FILES = { "anti_afk.luau", "quest_autoclaim.luau", "farm_ui.luau", "boxer_auto.luau" }

local G = getgenv()

if game.PlaceId ~= PLACE then
	return
end

-- script ทั้ง 4 ใช้ STATE.connect / STATE.onCleanup / STATE.alive() (ตัวจัดการที่ Real ใส่ให้ตอน live-reload)
-- ตอนบูตจาก autoexec อาจไม่มีตัวนั้น เลยใส่ตัวสำรองไว้ ไม่มีการ reload ทับในโหมดนี้ cleanup เลยไม่จำเป็น
if type(G.STATE) ~= "table" then
	G.STATE = {
		alive = function()
			return true
		end,
		connect = function(sig, fn)
			return sig:Connect(fn)
		end,
		onCleanup = function()
			return nil
		end,
	}
end

-- รันรอบใหม่ต่อ 1 เซิร์ฟเวอร์เท่านั้น (JobId เปลี่ยนทุกครั้งที่เข้าเซิร์ฟเวอร์ใหม่)
if G.__farmBootJob == game.JobId then
	return
end
G.__farmBootJob = game.JobId

-- รอ PlayerGui ก่อน ไม่งั้น WaitForChild ของ script ลูกจะค้างตอนที่ยังโหลดไม่เสร็จ
local pl = game:GetService("Players").LocalPlayer
if pl then
	pl:WaitForChild("PlayerGui")
end

local done = {}
for _, name in ipairs(FILES) do
	local path = DIR .. name
	local okLoad, source = pcall(readfile, path)
	if okLoad and type(source) == "string" then
		local fn
		local okCompile = pcall(function()
			fn = loadstring(source)
		end)
		if okCompile and fn then
			-- แต่ละไฟล์วนลูปไม่จบ ต้องแยกเธรด ไม่งั้นไฟล์แรกบล็อกไฟล์ที่เหลือ (เคยเป็น: ติดแค่ anti_afk)
			task.spawn(function()
				local okRun, err = pcall(fn)
				if not okRun then
					print("[farm boot] " .. name .. " error: " .. tostring(err):sub(1, 120))
				end
			end)
			table.insert(done, name .. "=started")
		else
			table.insert(done, name .. "=compile-fail")
		end
	else
		table.insert(done, name .. "=missing")
	end
end

print("[farm boot] " .. table.concat(done, " "))
