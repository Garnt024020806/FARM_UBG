-- ตัวปลุกฟาร์ม: ใช้ได้ 2 ทาง จากไฟล์เดียวกัน
--   1) autoexec ของ Real (เข้าเกมแล้วรันเอง)  2) วางเป็น line loadstring ให้คนอื่น
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Garnt024020806/FARM_UBG/main/farm_boot.luau"))()
-- ปัญหาเดิม: script ทั้ง 4 ตายตอนที่ถูกเตะออกจากเกม (Roblox สร้าง DataModel ใหม่ทั้งก้อน)
-- ทำให้ฟาร์มหยุดเงียบๆ และ anti-AFK ก็ไม่ทำงานแล้ว ต้องกลับมาคลิกเปิดใหม่ทุกครั้ง
--
-- วิธีหาโค้ดของแต่ละไฟล์: มีไฟล์ใน workspace/garnfarm อยู่ ใช้ไฟล์นั้น (แก้แล้วทดสอบได้เลยไม่ต้อง push)
-- ถ้าไม่มี (เครื่องคนอื่นที่ใส่แค่ line เดียว) ดึงจาก GitHub มาแทน
--
-- ต้องแก้ค่า 3 จุดนี้ถ้าย้ายไฟล์หรือย้ายเกม:
--   PLACE = id ของแมพที่ชก (13621938427)
--   DIR = โฟลเดอร์ใน workspace ของ Real ที่เก็บไฟล์ script
--   REPO = ชื่อ repo บน GitHub ของคนรับ link
local BOOT_VER = "v1.1"
local PLACE = 13621938427
local DIR = "garnfarm/"
local REPO = "Garnt024020806/FARM_UBG"
local WEB = "https://raw.githubusercontent.com/" .. REPO .. "/main/"
local FILES = { "anti_afk.luau", "quest_autoclaim.luau", "farm_ui.luau", "boxer_auto.luau", "style_spin.luau" }

local G = getgenv()

if game.PlaceId ~= PLACE then
	warn("[farm boot] ยังไม่ได้อยู่ในเกม Ultimate Boxing (PlaceId " .. PLACE .. ") ต้องเข้าเกม Ultimate Boxing ก่อนแล้วค่อยวางลิงก์นี้")
	return
end

-- script ทั้ง 5 ใช้ STATE.connect / STATE.onCleanup / STATE.alive() (ตัวจัดการที่ Real ใส่ให้ตอน live-reload)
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

-- อย่าใช้ live-reload กับไฟล์นี้เพื่ออัปเดต script: reload หยุด copy ที่รันอยู่แล้วรัน boot ใหม่
-- แต่บรรทัดล่าง return ทิ้งเพราะ JobId เดิม => ฟาร์มไม่ขึ้นมา (เคยเจอ boxerVer=nil)
-- ตัวอัปเดต script ให้ reload แยกทีละไฟล์ด้วย label garnfarm/<ชื่อ>.luau ไม่ใช่ label ของ boot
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

local function getSource(name)
	local okDisk, txt = pcall(readfile, DIR .. name)
	if okDisk and type(txt) == "string" and #txt > 0 then
		return txt, "disk"
	end
	local okWeb, web = pcall(function()
		return game:HttpGet(WEB .. name)
	end)
	if okWeb and type(web) == "string" and #web > 0 then
		return web, "web"
	end
	return nil
end

local done = {}
for _, name in ipairs(FILES) do
	local source, from = getSource(name)
	if source then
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
			table.insert(done, name .. "=" .. from)
		else
			table.insert(done, name .. "=compile-fail")
		end
	else
		table.insert(done, name .. "=missing")
	end
end

-- บรรทัดนี้บอก 2 อย่าง: เวอร์ชันที่โหลดได้ และแต่ละไฟล์มาจาก disk หรือ web
print(string.format("[farm boot] %s job=%s %s", BOOT_VER, game.JobId, table.concat(done, " ")))
