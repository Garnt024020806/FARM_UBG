-- เฟส 2b: เซลล์ base/mix/pdM1 เหมือน ab_supervisor2 + เขียน punchRange = 5.0 ทับทุก tick
-- (ค่าในเมนูเด้งกลับได้ทุกครั้งที่มาโหลด cfg.txt ก่อน farm_ui ตั้งค่า)
-- เริ่มใช้กับจอนั้นเมื่อเฟส 1 ของจอนั้นครบ 30 แมทแล้ว ต้อง cancel p1b ของจอนั้นก่อน
local LP = game.Players.LocalPlayer
local me = LP.Name
local OFF = { "dashPunishOn", "guardMeterOn", "pdMeterOn", "stamMeterOn" }
local LOG = "garnfarm/ab2_" .. me .. ".txt"
local LIFE = 5400

local J = job
if type(J) ~= "table" or type(J.cancelled) ~= "function" then
	J = {
		cancelled = function()
			return _G.__p2b_stop == true
		end,
		progress = function() end,
		log = function() end,
	}
end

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
	f.punchRange = 5.0
	for _, k in ipairs(OFF) do
		f[k] = false
	end
	f.mixOn = c.mix
	f.pdM1On = c.pdm1
	return true
end

local function note(l)
	if not pcall(appendfile, LOG, os.date("!%m-%d %H:%M:%S ") .. l .. "\n") then
		pcall(writefile, LOG, l .. "\n")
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
note("p2b up done=" .. tostring(box.done or 0) .. " rng=" .. tostring(_G.__farm.punchRange))

local lastDone = -1
while not J.cancelled() do
	box = _G.__boxer and _G.__boxer[me]
	if not box then
		note("WARN boxer gone")
		return "ABORT: injection lost, re-boot needed"
	end
	local done = box.done or 0
	local c = CELLS[(done % 3) + 1]
	setCell(c)
	if done ~= lastDone then
		lastDone = done
		note(string.format("match %d done -> next cell=%s", done, c.name))
	end
	J.progress(string.format("P2b %s done=%d cell=%s rng=%s ver=%s", me, done, c.name, tostring(_G.__farm.punchRange), tostring(box.ver)))
	if os.clock() - t0 > LIFE then
		note("p2b life expired done=" .. done)
		return "stopped after life"
	end
	task.wait(1)
end

_G.__p2b_stop = nil
return "stopped by cancel"
