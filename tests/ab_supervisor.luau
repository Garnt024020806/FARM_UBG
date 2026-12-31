-- ตัวสลับชุดทดสอบ A/B ของ boxer (ไม่ได้เป็นส่วนหนึ่งของ repo; รันแยกด้วย start-job ต่อ client)
-- เป้าหมาย: วัดว่า v1.47+v1.48 ต่อยเก่งขึ้นแค่ไหน โดยเทียบ "ปิดสวิตช์กลยุทธ์" กับ "เปิดสวิตช์กลยุทธ์"
-- บนบัญชีและคู่ชกชุดเดียวกัน สลับ_arm_ทีละแมท (แมทคี่ = A, แมทคู่ = B) เพื่อกันตัวแปรตามเวลา
--
-- arm A = สวิตช์ทั้ง 6 ปิด (พฤติกรรมพื้นฐานที่รันอยู่ตอนนี้)
-- arm B = สวิตช์ทั้ง 6 เปิด (guard/pd/stam meter + mix/pdM1/dashPunish)
-- boxer เรียก settings() ตอนเริ่มแต่ละแมท และ rec.done เพิ่มตอนจบแต่ละแมท = จุดสลับที่ปลอดภัย
-- กล่อง MATCH ใน garnfarm/stats_<name>.txt มี cfg=... บอกว่าแมทนั้นใช้ arm ไหนอยู่แล้ว (อิสระจากไฟล์นี้)

local LP = game.Players.LocalPlayer
local me = LP.Name
local SWITCHES = { "mixOn", "pdM1On", "dashPunishOn", "guardMeterOn", "pdMeterOn", "stamMeterOn" }
local LOG = "garnfarm/ab_" .. me .. ".txt"
local path = "ab_supervisor " .. me

local function setArm(on)
	local f = _G.__farm
	if not f then
		return false
	end
	for _, k in ipairs(SWITCHES) do
		f[k] = on
	end
	return true
end

local function stamp()
	local ok, t = pcall(os.date, "!%m-%d %H:%M:%S")
	return ok and t or "?"
end

local function note(line)
	local ok = pcall(appendfile, LOG, line .. "\n")
	if not ok then
		pcall(writefile, LOG, line .. "\n")
	end
	job.log(path .. " " .. line)
end

if not _G.__farm then
	return "ABORT: _G.__farm ไม่มีอยู่ (ยังไม่ inject farm_ui/boxer บนจอนี้)"
end

-- แมทแรกให้เริ่มที่ arm A เสมอ
setArm(false)
note("start arm=A done=" .. tostring((_G.__boxer and _G.__boxer[me] and _G.__boxer[me].done) or 0))

local lastDone = -1
while not job.cancelled() do
	local box = _G.__boxer and _G.__boxer[me]
	if not box then
		note("WARN no _G.__boxer[" .. me .. "] ( injections หายไป = จอนี้ rejoin? )")
		return "ABORT: injection หายกลางคัน จอนี้ต้อง re-boot แล้วเริ่มนับแมทใหม่"
	end
	local done = box.done or 0
	if done ~= lastDone then
		lastDone = done
		-- จบแมท #done แล้ว = แมทถัดไปคือ #(done+1) คี่ = A, คู่ = B
		local wantB = (done % 2 == 1)
		setArm(wantB)
		note(string.format("match %d done -> next arm=%s", done, wantB and "B" or "A"))
	end
	task.wait(1)
end

return "stopped by cancel"
