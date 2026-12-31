-- เฟส 3: ทดสอบเกตเช็คระยะ (reachGateOn) ของ v1.49 แบบเปิด/ปิดสลับกันทุกแมท
-- ใช้หลัง deploy v1.49 แล้วเท่านั้น (v1.48 ไม่รู้จักคีย์นี้ = เปิดแล้วไม่มีผลอะไร)
-- ดูว่า deploy สำเร็จจริงจาก ver=v1.49 และ bit rch ในแถว MATCH ของ garnfarm/stats_<name>.txt
local LP = game.Players.LocalPlayer
local me = LP.Name
local LOG = "garnfarm/ab3_" .. me .. ".txt"
local LIFE = 5400

local J = job
if type(J) ~= "table" or type(J.cancelled) ~= "function" then
	J = {
		cancelled = function()
			return _G.__p3b_stop == true
		end,
		progress = function() end,
		log = function() end,
	}
end

-- ตัวอื่นปิดหมด ให้เกตระยะเป็นตัวเดียวที่ต่างระหว่างสองเซลล์
local OFF = { "dashPunishOn", "guardMeterOn", "pdMeterOn", "stamMeterOn", "mixOn", "pdM1On" }
local CELLS = { { name = "gate0", on = false }, { name = "gate1", on = true } }

local function setCell(c)
	local f = _G.__farm
	if not f then
		return false
	end
	f.punchRange = 5.0
	for _, k in ipairs(OFF) do
		f[k] = false
	end
	f.reachGateOn = c.on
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
note("p3b up done=" .. tostring(box.done or 0) .. " ver=" .. tostring(box.ver) .. " rng=" .. tostring(_G.__farm.punchRange))
if tostring(box.ver) ~= "v1.49" then
	note("WARN ver is not v1.49 - reachGateOn จะไม่มีผล")
end

local lastDone = -1
while not J.cancelled() do
	box = _G.__boxer and _G.__boxer[me]
	if not box then
		note("WARN boxer gone")
		return "ABORT: injection lost, re-boot needed"
	end
	local done = box.done or 0
	local c = CELLS[(done % 2) + 1]
	setCell(c)
	if done ~= lastDone then
		lastDone = done
		note(string.format("match %d done -> next cell=%s", done, c.name))
	end
	J.progress(string.format("P3b %s done=%d cell=%s rng=%s ver=%s", me, done, c.name, tostring(_G.__farm.punchRange), tostring(box.ver)))
	if os.clock() - t0 > LIFE then
		note("p3b life expired done=" .. done)
		return "stopped after life"
	end
	task.wait(1)
end

_G.__p3b_stop = nil
return "stopped by cancel"
