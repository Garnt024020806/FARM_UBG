-- เฟส 2: เทส "ทีละตัว" ของ mixOn กับ pdM1On เทียบกับฐานเดียวกัน (สวิตช์อื่นปิดหมด)
-- ไม่ deploy จนกว่าจอนั้นจะได้ 30 แถวของเฟส 1 ครบ (เฟส 1 = สลับ 6 สวิตช์ A/B)
--
-- วน 3 เซลล์ตามลำดับแมท (done = จำนวนแมทที่จบแล้ว):
--   done % 3 == 0 -> cell base  : mx=0 p1=0  (พฤติกรรมพื้นฐาน)
--   done % 3 == 1 -> cell mix   : mx=1 p1=0  (เปิดเฉพาะเลิกซ้ำท่าเดิม)
--   done % 3 == 2 -> cell pdM1  : mx=0 p1=1  (เปิดเฉพาะหลบเนียนแล้วสอย m1)
-- สวิตช์ที่เหลือ (dashPunish, guard/pd/stam meter) เป็น false ทุกเซลล์
-- เซลล์ตัดสินจากคอลัมน์ cfg= ในบรรทัด MATCH (mx0/mx1, p10/p11) ไม่ได้อ่านจากไฟล์ log
local LP = game.Players.LocalPlayer
local me = LP.Name
local OFF = { "dashPunishOn", "guardMeterOn", "pdMeterOn", "stamMeterOn" }
local LOG = "garnfarm/ab2_" .. me .. ".txt"
local path = "ab2_supervisor " .. me

local CELLS = {
	{ name = "base", mix = false, pdm1 = false },
	{ name = "mix", mix = true, pdm1 = false },
	{ name = "pdM1", mix = false, pdm1 = true },
}

local function setCell(c)
	local f = _G.__farm
	if not f then
		return false
	end
	for _, k in ipairs(OFF) do
		f[k] = false
	end
	f.mixOn = c.mix
	f.pdM1On = c.pdm1
	return true
end

local function note(line)
	if not pcall(appendfile, LOG, line .. "\n") then
		pcall(writefile, LOG, line .. "\n")
	end
	job.log(path .. " " .. line)
end

if not _G.__farm then
	return "ABORT: no _G.__farm on this client"
end

local box = _G.__boxer and _G.__boxer[me]
if not box then
	return "ABORT: no _G.__boxer[" .. me .. "]"
end

local lastDone = -1
while not job.cancelled() do
	box = _G.__boxer and _G.__boxer[me]
	if not box then
		note("WARN boxer gone")
		return "ABORT: injection lost, re-boot needed"
	end
	local done = box.done or 0
	if done ~= lastDone then
		lastDone = done
		local c = CELLS[(done % 3) + 1]
		setCell(c)
		note(string.format("match %d done -> next cell=%s", done, c.name))
	end
	task.wait(1)
end

return "stopped by cancel"
