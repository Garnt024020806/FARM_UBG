-- เฟส 1b: สลับ arm A/B เหมือน ab_supervisor แต่เขียน punchRange = 5.0 ทับทุก tick
-- (farm_ui luau เขียน cfg.txt อย่างเดียว ไม่เคยอ่านกลับ = ค่าในเมนูเด้งกลับ 6.5 ทุกครั้งที่ re-boot)
-- runs without a `job` table too: ถ้าถูก load ผ่าน loadstring แล้ว job หาย ให้ใช้ deadline + flag
local LP = game.Players.LocalPlayer
local me = LP.Name
local SW = { "mixOn", "pdM1On", "dashPunishOn", "guardMeterOn", "pdMeterOn", "stamMeterOn" }
local LOG = "garnfarm/ab_" .. me .. ".txt"
local LIFE = 5400

local J = job
if type(J) ~= "table" or type(J.cancelled) ~= "function" then
	J = {
		cancelled = function()
			return _G.__p1b_stop == true
		end,
		progress = function() end,
		log = function() end,
	}
end

local function note(l)
	if not pcall(appendfile, LOG, os.date("!%m-%d %H:%M:%S ") .. l .. "\n") then
		pcall(writefile, LOG, l .. "\n")
	end
end

local function apply(on)
	local f = _G.__farm
	if not f then
		return
	end
	f.punchRange = 5.0
	for _, k in ipairs(SW) do
		f[k] = on
	end
end

local t0 = os.clock()
local box
while not J.cancelled() do
	box = _G.__boxer and _G.__boxer[me]
	if box and _G.__farm then
		break
	end
	if os.clock() - t0 > 90 then
		return "ABORT: no _G.__farm or _G.__boxer within 90s"
	end
	task.wait(1)
end
note("p1b up done=" .. tostring(box.done or 0) .. " rng=" .. tostring(_G.__farm.punchRange))

local lastDone = -1
while not J.cancelled() do
	box = _G.__boxer and _G.__boxer[me]
	if not box then
		note("WARN boxer gone")
		return "ABORT: injection lost, re-boot needed"
	end
	local done = box.done or 0
	apply(done % 2 == 1)
	if done ~= lastDone then
		lastDone = done
		note(string.format("match %d done -> next arm=%s", done, (done % 2 == 1) and "B" or "A"))
	end
	J.progress(string.format("P1b %s done=%d nextArm=%s rng=%s ver=%s", me, done, (lastDone % 2 == 1) and "B" or "A", tostring(_G.__farm.punchRange), tostring(box.ver)))
	if os.clock() - t0 > LIFE then
		note("p1b life expired done=" .. done)
		return "stopped after life"
	end
	task.wait(1)
end

_G.__p1b_stop = nil
return "stopped by cancel"
