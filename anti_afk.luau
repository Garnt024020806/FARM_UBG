-- Anti-AFK: Roblox marks a client idle after a stretch without input and then drops it, which is what
-- ends an unattended boxing run. This nudges the mouse 1 pixel every POKE_EVERY seconds so the engine
-- keeps seeing activity. Nudging is movement only, never a click and never a key: the mouse buttons are
-- the gloves (MouseButton1 = light, MouseButton2 = heavy) and keys switch modes (1 enters punch mode in
-- the lobby), so any real press would throw punches or change state that nobody asked for.
--
-- What was measured on this setup before picking the mechanism:
--   game:GetService("VirtualUser") exists and has Button1/Button2Down-Up, but its calls deliver nothing
--   to the game, even at identity 8, so the usual VirtualUser idle-reset script is dead weight here.
--   The executor's own mouse move does land: 18 nudges produced 18 input arrivals, camera unmoved.
--   It only lands while the Roblox window is the active window: with isrbxactive() false, 6 nudges
--   produced zero input events. There is no window-focus function in this executor, so a backgrounded
--   Roblox cannot be woken; rec.status says which of the two states you are in.
--   With the window active and a nudge every 5s, Player.Idled stopped firing entirely (it had been
--   firing every ~30s), which is the evidence that nudging resets the idle counter at all.
--
-- Every pass re-checks that the nudge actually arrived, because a silent no-op is the failure mode here.
-- rec.status: armed = landing, idle-window / lost-window = Roblox is not the front window so nothing
-- can be sent, poked-but-no-input = front window but the nudge is not reaching the game.
-- Pause without unloading: เมนู Farm tab สวิตช์ "ขยับเมาส์กันหลุด" (เขียนลง _G.__farm.afkOn)
-- หรือตั้งตรงๆ ที่ _G.__antiafk[account].pause = true
local POKE_EVERY = 30
local RETRY = 5
local STEP = 1

local farm = _G.__farm or {}
_G.__farm = farm

local pl = game:GetService("Players").LocalPlayer
local uis = game:GetService("UserInputService")
local env = getgenv()
local moverel = env.mousemoverel
local isactive = env.isrbxactive

local store = _G.__antiafk or {}
_G.__antiafk = store
local rec = store[pl.Name] or {}
store[pl.Name] = rec
rec.ver = "v1.4"
rec.log = {}
-- ตัวเลข stats เป็นของสะสมตั้งแต่เข้าเซิร์ฟ ถ้าเซ็ต 0 ใหม่ทุกครั้งที่ live-reload
-- จะอ่านไม่ได้เลยว่าเคยขยับกี่ครั้ง (เคยเห็น pokes=3 ทั้งที่อยู่ในเซิร์ฟมา 13 นาที)
rec.pokes = rec.pokes or 0
rec.arrivals = rec.arrivals or 0
rec.skips = rec.skips or 0
rec.idled = rec.idled or 0
rec.landed = rec.landed or false
rec.active = false
rec.lastPoke = rec.lastPoke or 0
rec.status = "boot"
rec.phase = "boot"
rec.pause = false
-- STATE.alive() only knows about the newest run under this label, and an older copy can outlive it and
-- keep poking and counting, so the shared record carries a generation number instead.
rec.gen = (rec.gen or 0) + 1
local myGen = rec.gen

local function alive()
	return rec.gen == myGen
end

local function note(msg)
	table.insert(rec.log, string.format("[%.0f] %s", os.clock(), msg))
	if #rec.log > 30 then
		table.remove(rec.log, 1)
	end
end

-- ไฟล์ heartbeat: บันทึกติดดิสก์ทุกรอบว่าอยู่บนเซิร์ฟนี้มากี่วินาทีแล้ว หน้าต่างอยู่หน้าสุดไหม
-- ใช้หาสาเหตุตอนหลุดรอบถัดไป ถ้ายืน idle นานก่อนหลุด = เป็นงานของ script กันหลุด
-- แต่ถ้า 2 บัญชีหลุดพร้อมกันทั้งที่ยังชกอยู่ = เซิร์ฟเวอร์ปิดเอง script ห้ามไม่ได้
local HB = "garnfarm/heartbeat_" .. pl.Name .. ".txt"
local HB_EVERY = 30
local enteredAt = tick()
local lastBeatAt = 0
-- ค่าของรอบที่เขียนล่าสุด = เฉพาะสนามที่เป็นข้อมูลจริง (front/idled/pokes)
local lastBeatKey = ""
local okPrev, prev = pcall(readfile, HB)
if okPrev and type(prev) == "string" and #prev > 0 then
	note("last life: " .. prev)
end

-- คำว่า "ทุกรอบ" ข้างบนตอนนี้ไม่ใช่ทุก iteration แล้ว กลายเป็นทุกรอบที่เข้าเงื่อนไข 2 ทางนี้
-- เดิมเขียนทุก 5 วิ (ลูปวิ่งตาม RETRY) ทั้งที่ค่าในไฟล์ไม่เปลี่ยน: ตอนจอไม่โฟกัส rec.pokes คงที่
-- rec.active คงเดิม = 12 ครั้ง/นาที ตอนจอโฟกัสลูปวิ่งตาม POKE_EVERY = เขียนแค่ ~2 ครั้ง/นาที
-- คัด alive ออกจากตัวเทียบเพราะมันเพิ่มทุกวินาที ถ้านับด้วยจะลดความถี่ไม่ได้เลย
-- แตะเฉพาะจำนวนครั้ง writefile: จังหวะกัน idle (POKE_EVERY, RETRY, task.wait(0.6), เส้นทาง moverel)
-- ไม่ถูกแก้เลย เพราะถ้าลดความถี่ไปพร้อมดิสก์ด้วย จะเปิดช่องให้โดน kick กลับมา
local function beat()
	local key = string.format("%s|%d|%d", tostring(rec.active), rec.idled, rec.pokes)
	if key ~= lastBeatKey or os.clock() - lastBeatAt >= HB_EVERY then
		lastBeatKey = key
		lastBeatAt = os.clock()
		pcall(writefile, HB, string.format("alive=%.0fs job=%s front=%s idled=%d pokes=%d",
			tick() - enteredAt, game.JobId, tostring(rec.active), rec.idled, rec.pokes))
	end
end

if not moverel then
	rec.status = "unsupported: no mousemoverel"
	note(rec.status)
	return
end

-- Counting what the game receives is the only readable proof: the idle countdown itself is nowhere in
-- Luau, and pl.Idled only tells you after the fact.
STATE.connect(uis.InputChanged, function(input)
	if alive() and input.UserInputType == Enum.UserInputType.MouseMovement then
		rec.arrivals += 1
	end
end)
STATE.connect(pl.Idled, function()
	if not alive() then
		return
	end
	rec.idled += 1
	note("engine went idle anyway, the nudge is not landing")
end)

STATE.onCleanup(function()
	if alive() then
		rec.status = "cleanup"
		rec.phase = "cleanup"
	end
end)

local dir = STEP
rec.phase = "running"
note("start gen " .. myGen)
while alive() do
	local wait_for = tonumber(farm.afkEvery) or POKE_EVERY
	local okA, act = pcall(isactive)
	rec.active = (not okA) or act ~= false
	if rec.pause or farm.afkOn == false then
		wait_for = RETRY
		rec.status = "paused"
	elseif rec.active then
		local moved, err = pcall(function()
			moverel(dir, 0)
		end)
		if moved then
			dir = -dir
			rec.pokes += 1
			rec.lastPoke = os.clock()
		end
		local a0 = rec.arrivals
		task.wait(0.6)
		if rec.arrivals > a0 then
			rec.landed = true
			rec.status = "armed"
		else
			rec.status = moved and "poked-but-no-input" or ("moverel failed: " .. tostring(err))
			note("poke reached no input event")
		end
	else
		rec.skips += 1
		wait_for = RETRY
		rec.status = if rec.landed then "lost-window" else "idle-window"
		if rec.skips % 60 == 1 then
			note(string.format("Roblox is not the active window, nothing can be sent (skips=%d)", rec.skips))
		end
	end
	beat()
	local until_ = os.clock() + wait_for
	while os.clock() < until_ and alive() do
		task.wait(0.5)
	end
end
-- ตัวที่โดน copy ใหม่แทนที่แล้วยกเลิก loop แล้ว ปล่อยให้ copy ใหม่เขียนสถานะเอง
-- ไม่งั้นค่า phase ที่เขียนตอนจบจะทับของรอบใหม่ (เคยเป็น "done" ทั้งที่ยังขยับอยู่)
if alive() then
	rec.phase = "done"
end
