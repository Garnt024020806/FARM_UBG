-- Auto-boxer: walks onto its ring pad, waits for the match, then punches until it ends, and (while the
-- menu says Start Farm = ON) queues the next match. Winner / knockdown cap / range / punch gap / ring id
-- are read from _G.__farm, the table the farm_ui menu writes, once per match at the moment the match
-- starts, so changing a slider mid-round cannot mix two rule sets inside one scoreline. The constants
-- below are the fallbacks used when the menu is not loaded, so this file still runs on its own.
-- NOTE Ring.Stats.PlayerX.Knockdowns counts knockdowns that player INFLICTED, first to 3 wins.
-- Counters are still wired up and ON by default (menu toggle "counter สวนหมัด"), but they are not worth
-- planning around: the game only scores a hit as a counter when it lands inside the victim's own swing
-- window (Modules.Combat.CounterWindow), and timed throws from a script land either too early or too late
-- (3 matches: 1 counter per ~50 landed gloves). Hitman multiplies a counter by only 1.2, so it barely
-- changes the damage. Throwing into the window costs nothing extra, so the script keeps doing it, but it
-- never waits for that window: what shortens a round is landing more gloves, so both fighters swing on
-- their own clock instead of taking turns.
-- rec.counters only counts punches thrown while that window was open, not hits the game confirmed as
-- counters, and it shows on the Status tab only (it is not written to the MATCH line in the stats file).
--
-- v1.46 makes the stats file usable for comparison and stops the script pairing our own accounts:
--   1) Every MATCH line now starts with "v<build> cfg=<switches>" taken once at the moment the match
--      starts. Before this the file recorded only the result, so 30 matches could not answer "did
--      v1.44/v1.45 actually help" - the reason strategy tuning was unverifiable.
--   2) Pad selection ignored SELF_NAMES: in "fight real people" mode findFreePad walked to a ring
--      because our own account stood on the opposite pad, then waitMatch's someoneWaiting saw the same
--      own name and abandoned that ring - so the account re-picked every 5s, and when it did settle it
--      boxed a sibling and burned a crate instead of farming a stranger. Both checks now skip own
--      names, and the fallback pass prefers rings with no own account (second pass still allows them,
--      otherwise an empty server would produce no fight at all).
--   3) KAT_498765320 and lion007991 added to SELF_LIST - they run in the same servers today
--      (dog+BURNING on one job, DARK_TOILET+KAT on another) and were treated as strangers.
--   4) Per-tick cleanup: the v1.43 Adrenaline lookup ran on every punch tick even with the default
--      switches off; it now happens only when pdFree is already true. Same behaviour, less work.
--
-- v1.47 อ่านหลอดของคู่ชกเพิ่ม 3 อย่าง (ปิดเป็นค่าเริ่มต้นทั้งหมด = พฤติกรรมเหมือน v1.46 ทุกจุด):
--   1) หลอดการ์ดอีกฝ่าย (BlockEnergy/MaxBlockEnergy) = เหลือ <= 30% เร่งชก/สอยหนัก
--   2) หลอด PD สองฝ่าย (PerfectDodgeMeter) = อีกฝ่ายต่ำกว่า 30 รัวใส่, เราต่ำกว่า 30 ไม่เสีย dash
--   3) หลอดพลังอีกฝ่าย (Stamina/MaxStamina) = ต่ำกว่า 25 เขา dash หนีไม่ได้ เร่งหมัดหนัก
--   ผลลงบรรทัด MATCH เป็น og / opd / ost รูปแบบ ต่ำสุด%/ยิงในหน้าต่าง/ลง
--
-- v1.48 เพิ่ม 3 สวิตช์เลิกซ้ำท่าเดิม (ปิดเป็นค่าเริ่มต้นทั้งหมด = พฤติกรรมเหมือน v1.47 ทุกจุด):
--   1) mixOn = สลับชนิดหมัดตามหน้าต่าง 8 ลูก ลด m2/feint ที่อีกฝ่ายเดาออกง่าย
--   2) pdM1On = หลบเนียนแล้วสอยด้วย m1 (เร็วกว่า แลกแล้วเจ็บน้อยกว่า) แทนหมัดหนักฟรี
--   3) dashPunishOn = สอย m1 ตอนอีกฝ่าย dash จบ หน้าต่างมาจาก DashClearTime ที่เกมเขียนไว้ล่วงหน้า + เวลาเซิร์ฟเวอร์
--   ผลลงบรรทัด MATCH เป็น m1 / m2 / fn / pm / dp รูปแบบ ยิง/ลง (dp = เห็น/ยิง/ลง)

local pl = game.Players.LocalPlayer

local farm = _G.__farm or {}
_G.__farm = farm

-- โดนเปลี่ยนเซิร์ฟเวอร์ = Roblox สร้างโลกใหม่ทั้งก้อน ค่าที่ตั้งไว้ในเมนูหายหมด ฟาร์มกลับไปชกกับบัญชีตัวเองเงียบๆ
-- ถ้ายังไม่มีเมนูรันอยู่ (headless) ให้อ่านค่าที่เคยเซฟไว้จากไฟล์ garnfarm/cfg.txt แทน
-- รูปแบบบรรทัดละ key=value (เขียน true/false ตัวเลข หรือชื่อ) ไฟล์นี้สร้างได้จากเมนู farm_ui หรือเขียนเอง
local function loadFarmFile()
	if type(readfile) ~= "function" then
		return false
	end
	local ok, txt = pcall(readfile, "garnfarm/cfg.txt")
	if not (ok and type(txt) == "string") then
		return false
	end
	local n = 0
	for line in txt:gmatch("[^\r\n]+") do
		-- v1.40 ขยายรับ _ และ . ในชื่อคีย์ ของเดิม (%w+) เงียบหายไปทั้งบรรทัด
		-- ถ้ามีคนเขียน cfg.txt เอง (คีย์ที่มี _ เช่น fps_on) = ค่าตกหล่นโดยไม่มี warning
		-- ตรวจแล้วคีย์ที่เมนูเขียนจริง (cfgText ใน farm_ui.luau) เป็น %w+ หมดทุกตัว
		-- จึงไม่ใช่การแก้บั๊กที่เจอสด เป็นแค่การกันไฟล์ที่คนแต่งมือเอง
		local k, v = line:match("^%s*([%w_.]+)%s*=%s*(.-)%s*$")
		if k then
			if v == "true" then
				farm[k] = true
			elseif v == "false" then
				farm[k] = false
			elseif tonumber(v) then
				farm[k] = tonumber(v)
			else
				farm[k] = v
			end
			n = n + 1
		end
	end
	return n > 0
end

if next(farm) == nil then
	farm.__fromFile = loadFarmFile()
end

-- ค่าเริ่มต้นที่จำเป็นต่อการได้กล่อง: ไปชกกับคนอื่นในเซิร์ฟ + เลือกเวทีที่ใกล้ตัวที่สุด
-- ใส่ไว้ตรงนี้แทนที่จะใส่ในเมนู เพราะไฟล์ cfg.txt เก่าอาจยังไม่มี 2 คีย์นี้ script จะตกไปโหมดจับคู่ชกกันเอง
if farm.solo == nil then
	farm.solo = true
end
if farm.ringNearest == nil then
	farm.ringNearest = true
end

-- ค่าพวกนี้เป็นค่าตั้งต้น ใช้ตอนที่ไม่ได้เปิดเมนู farm_ui เท่านั้น
-- ตั้งเป็น "none" เพราะค่าอื่นที่ทำให้เกมจ่ายกล่องคือสองฝ่ายชกกันจริง ไม่ได้จัดฉากให้ใครชนะ
-- ถ้าจะจับคู่ชกกับบัญชีตัวเอง 2 เครื่อง ให้เลือกชื่อผู้ชนะในเมนู (สวิตช์ "หาแมทในเซิร์ฟ" ต้องปิดด้วย)
local WINNER_NAME = "none"
local RING_ID = 1
-- 5.0 = ค่าเดียวกับ DEFAULTS ของเมนู (histogram: 3.5-4.5 หมัดลง 62%, เกิน 5.0 ลง 0-25%)
-- ค่าเดิม 6.5 ทำให้จอนอกเมนูต่อยอากาศ แล้วติด endlag
local PUNCH_RANGE = 5.0
local WALK_RANGE = 6.0
local WALK_MARGIN = 0.4 -- v1.49: จุดหยุดเดินต้องล้ำขอบที่หมัดลงจริง ไม่งั้นช่วงกลาง = ไม่เดินก็ไม่ชก
local LOSER_KD = 1
-- ตัวคูณจังหวะช้าตอนผู้ชนะประคองสกอร์ (12 = ลาก 6.5 นาที, 6 = วัดจริง 478 วิและผู้ชนะที่ตั้งไว้แพ้ 1-3)
local EASE_GAP = 2
local EASE_DONE = 14
local FIRE_GAP = 0.30
-- ตัวที่ชนะตามที่ตั้งไว้ ชกไวกว่า 0.15 วิ/หมัดเสมอ ไม่ต้องรอจังหวะประคองสกอร์ (คนขอแมทให้จบไวกว่านี้)
local WIN_GAP = 0.12
-- วัดความไวหมัดของแต่ละสไตล์: นับ Thrown ของสองฝ่ายทุก RATE_WIN วิ
local RATE_WIN = 8
-- ถ้าอีกฝ่ายชกได้ไม่ถึง 40% ของเรา = สไตล์เราไวเกินจนล็อกเขาไว้ (เพื่อนที่ใช้สคริปต์โดนแล้วไม่ได้กล่องตอนจบแมท)
local GIVE_FRAC = 0.4
local GIVE = 1.5 -- ปล่อยว่างให้เขาได้เหวี่ยงจริงเท่านี้ วินาที (ไม่กัน ไม่สวน ไม่ชก)
-- โอกาส dash หลบหมัดที่เขาส่งมา (เบา 75% หนัก 50%) และอันติห้ามหลบ
local DODGE_LIGHT = 0.75
local DODGE_HEAVY = 0.5
local ULT_BLOCK_DASH = 2.0 -- หลังอีกฝ่ายใช้พลังอันติหายฮวบ ห้าม dash หลบเท่านี้ วินาที
-- หมัดเราเพิ่งลง = ยังไล่ต่อยต่อ (chain) ไม่ต้องพัก ไม่ต้องรอจังหวะ
local CHAIN_KEEP = 1.1
-- เราเพิ่งโดนลดเลือด = เป็นฝ่ายโดนรัว ให้นั่งยกการ์ดค้างจนกว่าเขาจะหมดพลัง
local HIT_KEEP = 1.2 -- คนโดนหมัดค้างยกการ์ดไม่ชกกลับนานแค่นี้
local STAM_EMPTY = 12 -- พลังอีกฝ่ายต่ำกว่านี้ถือว่าหมดสภาพ เป็นจังหวะสวนของเรา
-- วัดจริงบนเซิร์ฟ public: หมัด 1 ลูกทำให้พลังตก 8-16, dashกินพลังราว 19 และเกมขอพลังขั้นต่ำ 25
-- เกณฑ์หยุดชก = 25 (ที่ dash ต้องใช้) + 10 (หมัดอีก 1 ลูกที่เพิ่งออกไป) = 35
-- ถ้าตั้งต่กว่านี้ ชกจบชุดแล้วพลังจะหลุดต่ำกว่า 25 = หลบไม่ได้และโดนหมัดสวย (เป็นเรื่องที่ผู้ใช้ทัก)
local STAM_BACK = 35 -- พลังเราเหลือเท่านี้ = หยุดชกและพัก ให้พลังยังมากพอกด dash หลบเสมอ
local STAM_READY = 85 -- ฟื้นถึงเท่านี้ค่อยกลับเข้าไปชกต่อ
local BACK_DIST = 9 -- ถอยให้ห่างขนาดนี้ (เกินระยะหมัดอยู่แล้ว เบาะห่างกัน 25 เวทีกว้าง 30 ไม่หลุดขอบ)
local WEARY_MIN = 2.5 -- พักอย่างน้อยแค่นี้ ไม่งั้นจะหายไปแวบเดียวไม่เป็นการถอยจริง
local WEARY_MAX = 8 -- พักนานสุดแค่นี้ กันยืนเฉยทั้งแมทถ้าพลังไม่ฟื้นจริง
-- v1.52 สวิตช์ wearyNearOn: ย่อทั้งระยะที่ถอยไปหยุดพักและเวลาพักขั้นต่ำ (ปิด = ค่าคงที่ 3 บรรทัดข้างบนเหมือนเดิม)
-- เพราะคอลัมน์ stl วัดไม่ได้ว่า `far` คือก้อนไหน: `dist > s.range` ถูกเช็คก่อน weary/rest
-- (boxer_auto.luau:2099) การถอยพักตามเจตนาจึงถูกนับเป็น far ทั้งก้อน
local WEARY_NEAR_MIN = 1.2 -- พักอย่างน้อยแค่นี้เมื่อเปิด wearyNearOn
local WEARY_NEAR_STOP = 1.0 -- หยุดถอยที่ s.range + แค่นี้ (แทน BACK_DIST = 9)
-- วัดจริงจากเซิร์ฟ public (จอ GARNT_IOS ตอนแมทกำลังชก, สุ่มอ่านทุก 0.05 วิ):
-- หมัด 1 ลูกทำให้พลังตก 8-16, พลังฟื้นกลับเต็ม 100 ภายในราว 1 วิหลังหยุดชก
local PUNCH_STAM = 10 -- ใช้กะว่าหมัด 1 ลูกกินพลังแค่นี้ เพื่อคำนวณว่าชุดนี้ควรชกกี่หมัด
local HUMAN_RATE = 0.7 -- ค่าเริ่มต้นของสไลเดอร์ "หมัด/วินาทีเฉลี่ย" (คนจริงวัดได้ 0.67-0.69)
local PACE_MIN = 0.2 -- ตัวคูณเวลาพักต่ำสุด (พักสั้นสุด = 0.24 วิ) ตั้งเผื่อไว้เพราะในเกมจริงมีอย่างอื่นกินเวลา
local PACE_MAX = 3 -- ตัวคูณเวลาพักสูงสุด กันชกช้าจน stats ไม่ดูเป็นคน
local M2_CHANCE = 0.25 -- โอกาสสลับหมัดหนักแบบสุ่ม (รวมถึงตอน chain m1 ก็ได้ด้วย)
-- เลือดเราต่ำกว่านี้ถึงกลับไปยั้งหมัดตอนเขาเหวี่ยง (โดนหนักตอนเลือดน้อย = เราถูกน็อคเอง เสียเวลาทั้งรอบ)
local TRADE_HP = 30
-- โหมดนัววัดจริง: เกมรับหมัดได้สูงสุดราว 1.7 ลูก/วินาที เราทำได้เฉลี่ยราว 1.2 ลูก/วินาที
-- ส่วนที่เสียเวลาจริงคือคนโดนหมัดแล้วยกการ์ดค้าง 1.2 วินาทีไม่ชกกลับ โหมดนัวจึงลดเหลือ 0.5
local TURTLE_RUSH = 0.5 -- คนที่โดนต่อยจะค้างการ์ดแค่เท่านี้ตอนโหมดนัว (โหมดปกติใช้ HIT_KEEP)
-- โหมดนัวจบไว: ไม่ตั้งฝ่ายประคอง/ฝ่ายปิด ไล่ชกกันจริง แต่ช่วงแรกยังชกเบาๆ กันแมทจบก่อนกำหนด
local MIN_MATCH = 90 -- ต่ำสุดที่ยอมให้จบ (วิ) เร็วกว่านี้ไม่ดูเป็นคน
-- 150 -> 90 (v1.31): วัดจริง ease กิน 149 วิจากแมท 201-278 วิ = 2 ใน 3 ของเวลาไม่ชกเต็ม
-- เพดาน 150 เป็นเลขที่ตั้งมือ ไม่มีข้อมูลรองรับ และเกมไม่ได้ผูกกล่องกับความยาวแมท
-- (แมท 00:00:36 จบ 57 วิ สกอร์ 0-0 ยังได้ BetterGameReward เต็ม)
-- ล็อกผู้ชนะ 100%: ฝ่ายที่ตั้งให้แพ้ เลิกชกเลิกกันทันทีที่ทำ knockdown เกือบครบ 3 เกมจะได้ปิดที่ 3-2
local ROUNDS_TO_WIN = 3
-- จังหวะแบบคน (ปิดได้ผ่านเมนู "ทำจังหวะแบบคน") ค่าเดิม 0.08 = ~10 หมัด/วินาที กับ dash ทุกลูกที่สงสัย
-- คนจริงชก 2-3 หมัด/วินาที จังหวะไม่เสมอ มีพัก มีรับหมัดไม่ทัน ถ้าไม่ใส่ตัวนี้ stats ในเกมฟ้องว่าเป็น bot
local REACT_MIN = 0.10
local REACT_MAX = 0.24
local MISS_CHANCE = 0.22
local REST_MIN = 1.2
local REST_MAX = 2.6
local VOLLEY_MIN = 4
local VOLLEY_MAX = 9
local DASH_HUMAN_CD = 2.5
local LOOP_WAIT = 0.02
local POLL_WAIT = 0.5
local BETWEEN_MATCH = 3
local BACKOFF = 5
-- เพดานเวลาเดินไปเบาะ (วินาทีนาฬิกาจริง) ดูเหตุผลที่ walkToPad
local WALK_TIMEOUT = 150

-- ค่าตั้งต้นของของใหม่ที่เพิ่มตอนชก (M1 รัว, ยกการ์ด, dash หลบ, counter, อันติ) ใช้ตอนไม่ได้เปิดเมนู farm_ui
local ULT_EN = 100 -- พลังอันติต้องเต็ม 100 เกมถึงยอมให้กด (อ่านจาก CharacterData.UltimateEnergy)
local ULT_CD = 8 -- กันกดอันติรัว ๆ ระหว่างรอพลังหมุนกลับ
local ULT_HP = 45 -- เลือดอีกฝ่ายต่ำกว่า % นี้ค่อยกดอันติ
local GUARD_EN = 18 -- พลังงานการ์ดขั้นต่ำที่จะยก ต่ำกว่านี้เสี่ยงการ์ดแตกแล้วโดนหนัก
local REBLOCK = 0.6 -- ปล่อยการ์ดแล้วต้องรอเท่านี้ถึงยกใหม่ได้ (เกมมี debounce ของมันเอง)
local GUARD_HOLD = 0.5 -- พอยกการ์ดให้ค้างไว้เท่านี้ ไม่งั้นการ์ดหลุดทันทีที่อีกฝ่ายหยุดเหวี่ยง กันหมัดไม่ทัน
local HIT_LEAD = 0.35 -- นับว่าหมัดเขากำลังจะถึงเฉพาะตอนเหลือเวลาถึงโดนไม่เกินนี้ (ค่าเก่าค้างได้นาน 0.6 วิ = หยุดชกฟรี 1 ใน 3)
local SWING_SETTLE = 0.12 -- ปล่อยการ์ดแล้วรอแค่นี้ถึงชกได้
local DASH_STAM = 25 -- dash กินพลังราว 19 จาก 100 อย่ากดตอนพลังเหลือน้อย
local DASH_CD = 1.2 -- เว้นระยะระหว่าง dash
local DASH_HOLD = 0.25 -- ป้อน stick ค้างตอน dash เพราะเกมเลือกทิศ dash จาก stick
local DASH_LEAD = 0.1 -- เริ่ม dash ก่อนหน้าต่างหลบเปิดแค่นี้ (เกมมีช่วง dash เริ่มตัวเอง)
local HEAVY_HOLD = 0.12 -- กดหมัดหนักแล้วต้องส่งคืนปุ่ม (StopHoldingDownHeavy) ไม่งั้นเกมค้างโหมดกดคั่ง
local FEINT_AFTER = 0.07 -- หลังปล่อยหมัดเบาแค่นี้ค่อยตามด้วยหมัดหนัก (จังหวะที่คนเล่นกด m1 แล้ว m2)
local FEINT_BY = 0.2 -- เกินนี้ถือว่าหมัดเบาจบแล้ว ไม่ใช่หมัดหลอก
local FEINT_CD = 1.5 -- เว้นระยะระหว่างหมัดหลอก
local DASH_RANGE = 9 -- ไกลกว่านี้ถือว่าเขาชกไม่ถึงเรา ไม่ต้องเสียพลังหลบ
-- v1.37 วัดสด 40 วิตอนชกจริง (จอ GARNT: หมัดเขาเข้า 21 ลูก, หน้าต่างหลบ 7 ครั้ง)
-- หน้าต่างหลบ = IncomingDodgeOpens/Closes ฐานเวลา os.clock กว้าง 0.121-0.143 วิ ค่ากลาง 0.131
-- และเกมเขียนค่านี้ไว้ล่วงหน้า ~0.2-0.5 วิก่อนหมัดถึง = มีเวลาพอให้กด dash นำ (ใช้ DASH_LEAD ตัวเดิม)
local PD_STRIKE = 0.6 -- หลบเนียนแล้วสวนภายในเวลานี้ (ข้ามเฉพาะหางการ์ด/การพักที่เราตั้งเอง)
local PD_JUDGE = 0.4 -- เลยเวลาที่เกม predicted ว่าหมัดจะถึงไปแค่นี้ = ลูกนั้นพ้นไปแล้ว ใช้ตัดสินว่าหลบรอดไหม
-- v1.43 tip: เกมชาร์จหลอด adrenaline (Adrenaline 0-1 บน CharacterData) หลังหมัดลง เบา 0.15/หนัก 0.2
-- ตอนหลอดเต็มหมัดหนักที่ลงคือ damage จริงรักษาคืนไม่ได้เต็ม (ADR_AntiHealMult = 0) ถ้าหลอดไม่เต็มเกมลดให้ตามหลอด
local ADR_MIN = 0.5 -- หลอด adrenaline ต่ำกว่านี้ = ยิงหมัดเบารอชาร์จแทนหมัดหนักฟรี (สวิตช์ adrGateOn)
-- เขาถอย/แดชถอยระหว่างที่เราเหวี่ยง = หมัดจะไม่ถึงทั้งที่ตอนกดระยะพอ
local FLY_TIME = 0.15 -- เวลาหมัดเดินทาง (วินาที) ใช้บวกระยะตอนที่เขาถอยออก
local REACH_LAG = 0.45 -- v1.49: เวลาจริงจากสั่งชกจนหมัดลง (probe KAT ที่ rng5: เฉลี่ย 0.42 n=40 max 0.93)
-- v1.47 เกณฑ์จากตัวเลขที่วัดสดตอนชกจริง: หมัดเบาที่อีกฝ่ายบล็อกได้ลดหลอดการ์ด ~4 ต่อลูก
-- หมัดหนักลด ~12-16 ต่อลูก (หลอดเต็มเห็นค่า 43) และหลอดลดเฉพาะตอน Blocking=true เท่านั้น
-- หมัดที่ลงตอนเขาไม่ยกการ์ดไม่ลดหลอด = เกณฑ์นี้ใช้ตัดสิน "อีกไม่กี่หมัดการ์ดพัง" ไม่ใช่ "หมัดเดียวพัง"
local GUARD_LOW = 0.30 -- หลอดการ์ดอีกฝ่ายเหลือ <= 30% = ราว 3 หมัดเบาจะพัง (สวิตช์ guardMeterOn)
local GUARD_MIN_FRAC = 0.42 -- เกณฑ์ยกการ์ดของเรา = ความหมายเดิมของ GUARD_EN บนหลอดเต็ม 43 (18/43)
local PD_MIN = 30 -- PerfectDodgeMeter ต้อง >= 30 ถึงหลบเนียนได้ (เกมเขียนไว้ที่ Tendonitis.MinPDMeter)
-- v1.48 ค่าสำหรับ anti-spam กับหน้าต่างลงโทษ dash (ใช้เฉพาะตอนเปิดสวิตช์)
-- ตัวเลข dash วัดสด 2026-12-31 จาก client อื่นตอนคนอื่นชกจริง 40+ ครั้ง
local MIX_WINDOW = 8        -- นับชนิดหมัดย้อนหลังแค่ 8 ลูก
local MIX_MAX_HEAVY = 2     -- m2 + feint รวมกันไม่เกิน 2 จาก 8
local MIX_MAX_FEINT = 1     -- feint ไม่เกิน 1 จาก 8
local MIX_HEAVY_CD = 1.2    -- เว้นระหว่างหมัดหนักติดต่อกัน (วินาที)
local MIX_FEINT_CD = 2.5    -- เว้นระหว่าง feint ติดต่อกัน เพิ่มจาก FEINT_CD ตอน mixOn
local MIX_HEAVY_CHANCE = 0.12 -- โอกาสสุ่มหนักตอน mixOn (ของเดิม M2_CHANCE = 0.25)
local DASH_SEEN_ARM = 0.6   -- ถือว่าเขายัง dash อยู่แค่ภายใน 0.6 วิที่เห็น Dashing=true (กัน DashClearTime ค้างเก่า)
local DASH_FIRE_LEAD = 0.16 -- ยิงก่อน DashClearTime เท่านี้ หมัด (FLY_TIME 0.15) จะไปถึงตอนเขาจบ dash พอดี
local DASH_FIRE_TAIL = 0.30 -- ยังสวนได้ถึงเท่านั้นหลัง DashClearTime
local REWARD_WAIT = 10 -- รอดูกล่องหลังจบแมทแค่นี้ (กล่องจริงมักมาช้ากว่านี้ collectReward นับต่อให้)
local SOLO_WAIT = 180 -- โหมดชกกับคนอื่น: รอให้มีคนขึ้นเวทีเดียวกันนานแค่นี้
-- เซิร์ฟที่ไม่มีคนชกเลย = นั่งรอครบ 180 วิแล้วไม่ได้อะไร ตั้งไว้ว่าพลาดติดต่อกันเท่านี้ครั้งให้ข้ามไปเซิร์ฟใหม่
-- (Roblox จะสุ่มเซิร์ฟอื่นให้ script ทั้งชุดรีสตาร์ตเองจาก autoexec + ค่าจากไฟล์ cfg.txt)
local HOP_AFTER = 2
-- บัญชีเดียวกับ rig นี้: มีไว้บอกว่าตอนนี้อยู่เซิร์ฟเดียวกับจอนอื่น (แถวที่ชกกันเอง arms.awk ตัดทิ้งอยู่แล้ว)
-- เปิดจอเพิ่มก็ใส่ชื่อต่อท้ายรายการนี้ (โหมด 2 บัญชีที่ตั้งใจชกกันเองไม่โดนกระทบ เพราะเช็คเฉพาะ solo)
-- v1.40 เปลี่ยนจาก table แบบ key=ชื่อ เป็นรายการเรียงลำดับ เพราะต้องใช้ลำดับตัดสินเบาะ (ดู PAD_NAME ด้านล่าง)
-- และเพื่อไม่ให้ต้องพิมพ์ชื่อซ้ำสองที่แล้วลืมแก้ที่หนึ่ง
local SELF_LIST = {
	"dog498765320", "GARNT_IOS498765320", "BURNING_498765320", "FROZEN_498765320", "DARK_TOILET498765320",
	-- v1.46 เพิ่ม 2 บัญชีที่เปิดพร้อมกันจริงวันนี้ (เห็นจาก list clients: job เดียวกัน 2 คู่)
	-- ของเดิมไม่อยู่ในรายการ = ตกไป Pad2 ตามค่าเริ่มต้น และสคริปต์ไม่รู้ว่าเป็นบัญชีเราเอง
	-- จึงเดินไปชวนกันชกเองในโหมด "ชกกับคนอื่นในเซิฟ" (เสียกล่องฟรี)
	"KAT_498765320", "lion007991",
}
local SELF_NAMES = {}
for _, nm in ipairs(SELF_LIST) do
	SELF_NAMES[nm] = true
end
local SELF_HOP_CD = 30 -- ถ้า teleport ไม่สำเร็จ จะได้ไม่ลองซ้ำทุก loop
local SELF_HOP_BACKOFF = 900 -- hop จาก job เดิมซ้ำภายใน 15 นาที = โดนส่งกลับเซิร์ฟเดิม ให้อยู่เฉย ๆ
-- วัดจริง 2026-12-29 03:16-03:22: hop แล้ว BOOT ยังลง job eb0249fa เดิมทั้ง 4 จอ = Roblox ส่งกลับเซิร์ฟเดิม
-- และ TeleportOptions ของ client เวอร์ชันนี้ไม่มี ShouldServersNotReuse, API รายชื่อเซิร์ฟ
-- (games.roblox.com/v1/games/../servers, presence.roblox.com) ตอบ 404 = ไม่มีทางเล็ง job อื่น
-- แถวที่ชกกันเองก็ได้ crate ปกติ (12/12 บรรทัด PAID +0/+1s) การอยู่รวมกันจึงแค่ทำให้แถวเทสเสีย ไม่ได้เสีย crate
-- สรุป: เปิด=true จะเสีย rejoin (30-60 วิ + เสี่ยง bot ตายถ้า autoexec ไม่ทัน) แลกกับศูนย์ จึงปิดไว้
local SELF_ESCAPE = false

-- ของเดิม hardcode ว่ามีแค่ "dog498765320" ที่ได้ Pad1 ทั้งที่ SELF_LIST มี 5 บัญชี
-- = ทุกจอนอกจากจอนั้นมุ่ง Pad2 พร้อมกันชนเบาะกันเอง (ตามเจตนาที่เขียนไว้ที่ comment findFreePad)
-- v1.40 ใช้ลำดับใน SELF_LIST ตัดสิน: index คี่ = Pad1 คู่ = Pad2 ไม่ต้องคุยข้ามจอ/ข้าม process
-- ชื่อที่ไม่อยู่ในรายการ (เพื่อนเอาไปใช้) คงพฤติกรรมเดิม = Pad2
-- หมายเหตุ: ยังไม่ใช่หลีกเบาะแบบไดนามิก ถ้าเบาะที่เราจองไว้มีคนอื่นยืน findFreePad เดินไปหาเบาะว่างอยู่ดี
local isP1 = (pl.Name == "dog498765320")
for i, nm in ipairs(SELF_LIST) do
	if nm == pl.Name then
		isP1 = (i % 2 == 1)
		break
	end
end
local PAD_NAME = if isP1 then "Pad1" else "Pad2"

local PathfindingService = game:GetService("PathfindingService")

-- autoexec ยิงไฟล์นี้ตอน place ยังโหลดไม่เสร็จได้ (ตอนวางลิงก์เองไม่เจอ เพราะเกมโหลดเสร็จไปแล้ว)
-- ของเดิมรอแบบไม่จำกัดแล้ว require ทันที: ถ้า PlayerModule ยังไม่มี controls จะ index nil แล้วตาย
-- ก่อนถึงบรรทัด BOOT = มองจากไฟล์ stats ไม่เห็นว่าเกิดอะไรขึ้น (boot เก็บ error ไว้ใน console อย่างเดียว)
-- v1.50 จึงรอแบบมีกรอบเวลา และเขียน BOOT-FAIL ลงไฟล์เดียวกับแถว MATCH ให้เห็นจากดิสก์
local function failLine(msg)
	if type(appendfile) ~= "function" then
		return
	end
	pcall(appendfile, "garnfarm/stats_" .. pl.Name .. ".txt",
		string.format("%s %-9s %s\n", os.date("%m-%d %H:%M:%S"), "BOOT-FAIL", msg))
end

local function waitChild(parent, name, limit)
	local t0 = os.clock()
	while true do
		local child = parent and parent:FindFirstChild(name)
		if child then
			return child
		end
		if os.clock() - t0 > limit then
			return nil
		end
		task.wait(0.5)
	end
end

local function retry(times, every, fn)
	for i = 1, times do
		local ok, val = pcall(fn)
		if ok and val ~= nil then
			return val
		end
		if i < times then
			task.wait(every)
		end
	end
	return nil
end

pcall(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
end)

local rs = game:GetService("ReplicatedStorage")
local mobile = waitChild(rs, "MobileEvents", 120)
if not mobile then
	failLine("no ReplicatedStorage.MobileEvents job=" .. tostring(game.JobId):sub(1, 8))
	return
end
local tryPunch = waitChild(mobile, "TryPunch", 60)
-- ของ 3 ตัวที่เพิ่มตอนชก (ชื่อ remote อ่านจากโค้ดเกมเอง ไม่ใช่ชื่อที่เดา)
local tryDash = waitChild(mobile, "TryDash", 60)
local setBlockEv = waitChild(mobile, "SetBlock", 60)
if not (tryPunch and tryDash and setBlockEv) then
	failLine("MobileEvents has no TryPunch/TryDash/SetBlock")
	return
end
local CounterWindow = retry(20, 2, function()
	return require(rs.Modules.Combat.CounterWindow)
end)
if not CounterWindow then
	failLine("require Modules.Combat.CounterWindow failed")
	return
end

local MOVE = Vector3.zero
local patched = false
local pm = retry(60, 1, function()
	return require(pl:WaitForChild("PlayerScripts", 5):WaitForChild("PlayerModule", 5))
end)
if not pm then
	failLine("require PlayerScripts.PlayerModule failed")
	return
end
-- GetControls() คืน nil ตอนเกมยังไม่ได้สร้าง controls เจอประจำหลัง rejoin เพราะ autoexec เร็วกว่าโหลด
local controls = retry(60, 1, function()
	return pm:GetControls()
end)
if not controls then
	failLine("PlayerModule:GetControls() still nil after 60s")
	return
end

local store = _G.__boxer or {}
_G.__boxer = store
local rec = store[pl.Name] or {}
store[pl.Name] = rec
rec.origGMV = rec.origGMV or controls.GetMoveVector
rec.ver = "v1.52"
rec.log = {}
rec.punches = 0
rec.matches = 0
-- ตัวนับที่ต้องนับต่อข้าม reload: done = แมทที่จบจริง, rewards = แมทที่ได้กล่อง, missed = แมทที่จบแล้วไม่ได้กล่อง
rec.missed = rec.missed or 0
rec.hops = rec.hops or 0
rec.history = rec.history or {} -- เวลาแต่ละแมท (mm:ss) เก็บต่อข้าม reload
rec.dashes = 0
rec.pdodges = 0
rec.blocks = 0
rec.counters = 0
rec.feints = 0
rec.ults = 0
rec.phase = "boot"
rec.status = "boot"

-- STATE.alive() only retires the copy that the runtime still tracks under this label. On this executor a
-- copy whose live-reload call timed out keeps running, and three of them punched the same match at once
-- (every log line appeared 3 times). The shared record carries a generation number, so the newest copy is
-- the only one that can pass this check; the older ones stop walking and stop punching on their own.
rec.gen = (rec.gen or 0) + 1
local myGen = rec.gen
local function alive()
	return rec.gen == myGen and STATE.alive()
end

local function note(msg)
	table.insert(rec.log, string.format("[%.1f] %s", os.clock(), msg))
	if #rec.log > 60 then
		table.remove(rec.log, 1)
	end
end

-- สถิติในหน่วยความจำหายหมดทุกครั้งที่เปลี่ยนเซิร์ฟหรือปิดเกม (ซึ่งตอนนี้อัตราข้ามเซิร์ฟบ่อยพอตัว)
-- จึงเขียนเก็บลงไฟล์ใน workspace ของ executor ด้วย แยกไฟล์ต่อบัญชี กันหลายจอเขียนทับบรรทัดของกันและกัน
-- อ่านย้อนหลัง: นับบรรทัด PAID เทียบ NO-CRATE ใน garnfarm/stats_<ชื่อ>.txt
local function logLine(tag, msg)
	if type(appendfile) ~= "function" then
		return
	end
	pcall(appendfile, "garnfarm/stats_" .. pl.Name .. ".txt",
		string.format("%s %-5s %s\n", os.date("%m-%d %H:%M:%S"), tag, msg))
end

-- phase == "boot" มีเฉพาะตอน DataModel ใหม่ (เซิร์ฟใหม่/รีสตาร์ต) = จุดที่ค่าในหน่วยความจำเริ่มใหม่
if rec.phase == "boot" then
	logLine("BOOT", string.format("ver=%s job=%s players=%d cfgFile=%s solo=%s hop=%s",
		tostring(rec.ver), tostring(game.JobId):sub(1, 8), #game.Players:GetPlayers(),
		tostring(farm.__fromFile == true), tostring(farm.solo == true), tostring(farm.hopOn ~= false)))
end

-- The game drives locomotion from Controls:GetMoveVector() every frame, so Humanoid:MoveTo is
-- useless while the gloves are equipped; feeding the stick is the only way to walk on demand.
local function fakeMove(self)
	return MOVE
end

-- A retiring previous copy of this script restores the original GetMoveVector in its cleanup, which can
-- land after this copy already patched (live-reload order is not fixed), leaving the new copy unable to
-- walk. Re-installing at the start of every match makes that race heal on the next attempt.
local function installPatch()
	if controls.GetMoveVector ~= fakeMove then
		controls.GetMoveVector = fakeMove
	end
	patched = true
end

-- สถานะการ์ดที่loop ใช้ร่วมกัน: ส่ง SetBlock เฉพาะตอนที่ค่าเปลี่ยนจริง เพราะ loop วนทุก 0.02 วินาที
-- ตอนยการ์ดเกมไม่รับหมัดของเรา (เทสต์แล้วตัวเลข Thrown ไม่เพิ่ม) เลยต้องปล่อยก่อนชกทุกครั้ง
local blocking = false
local lastUnblock = 0
local function sendBlock(on)
	if on == blocking then
		return
	end
	blocking = on
	local ok = pcall(function()
		setBlockEv:Fire(on)
	end)
	if ok and not on then
		lastUnblock = os.clock()
	end
end

installPatch()
math.randomseed(math.floor(tick() * 1000) % 2147483647)

STATE.onCleanup(function()
	-- Only the copy that is still current may touch the shared controls; a retired copy restoring them
	-- would switch off the patch the running copy just installed.
	if rec.gen ~= myGen then
		return
	end
	sendBlock(false)
	MOVE = Vector3.zero
	controls.GetMoveVector = rec.origGMV
	patched = false
	rec.status = "cleanup"
end)

-- ชุดหมัด + เวลาพัก คำนวณจากพลังที่เหลือจริง ไม่ใช่ตัวเลขตาย
-- ชกต่อเมื่อพลังเหลือพอ: พลัง 100 กับ reserve 30 และหมัดละ 10 = ชกได้ 7 หมัดแล้วต้องพัก
local function volleySize(stam)
	local room = math.floor((stam - STAM_BACK) / PUNCH_STAM)
	if room < VOLLEY_MIN then
		return VOLLEY_MIN
	end
	if room > VOLLEY_MAX then
		return VOLLEY_MAX
	end
	return room
end

-- ปรับเวลาพักให้ความถี่หมัดเข้าใกล้ค่าที่ตั้งไว้
-- วัดได้เร็วกว่าเป้า = ยืดเวลาพักออก, ช้ากว่าเป้า = หั่นเวลาพัก (คูณด้วย measured/target ไม่ใช่ target/measured)
local function paceStep(pace, target, measured)
	if target <= 0 or measured <= 0 then
		return pace
	end
	local p = pace * math.pow(measured / target, 0.7)
	if p < PACE_MIN then
		return PACE_MIN
	end
	if p > PACE_MAX then
		return PACE_MAX
	end
	return p
end

-- ของที่กินการ์ดตอนมีหลายจอ: ฝนสะเก็ด, รอยเดิน, แสง (เกมสร้างทิ้งไว้จนค้างในฉาก 800+ ตัว)
-- v1.37 ตามที่ผู้ใช้ขอ "ลบ effect ลบ light ลบ cloud ลบ texture": ใช้วิธีปิด/ตั้งค่า property ไม่ใช่ Destroy
-- เพราะโค้ดเกมอาจถือ reference หรือ WaitForChild ของพวกนี้ไว้ = เสี่ยงทำลายแมทกับกล่องรางวัลแลกกับภาพ
-- light/cloud/texture แทบไม่มีให้ปิดบน client นี้ (วัดจริงระหว่างชก: Light 0, Cloud 0, Decal 0, FX 132 ตัว)
-- จึงเหลือ effect กับเงา/หมอกที่เป็นของจริง ส่วน class อื่นในตารางนี้แค่กันไว้ถ้าเกมสร้างขึ้นมาทีหลัง
local FX = {
	ParticleEmitter = true, Trail = true, Beam = true, Fire = true, Smoke = true, Sparkles = true,
	PostEffect = true, Highlight = true, PointLight = true, SpotLight = true, DirectionalLight = true,
}
-- trk = รายการ effect ที่เราปิดไว้จริง (instance -> ชื่อ property ที่ต้องตั้งซ้ำ)
-- ของเดิมต้อง workspace:GetDescendants() ทั้งฉากทุก 20 วิเพื่อกันเกมคืนค่า = สร้าง array ก้อนโต
-- (scene นี้มี effect ~1,096 ตัว + คน 16 คน) x 5 จอ = GC ซ้ำ ๆ ทับตัวเลข FPS ที่ไฟล์นี้พยายามวัด
-- ของใหม่: วน set เฉพาะตัวที่อยู่ใน trk ส่วนรอบ scan เต็มยังเก็บไว้แต่ถ่างเป็น 300 วิเป็น safety net
-- weak table (__mode="k") = instance ที่เกม Destroy แล้วจะไม่ค้างในตารางให้รั่ว memory
local trk = setmetatable({}, { __mode = "k" })
local trkN, TRK_MAX = 0, 4096
-- รอบเต็ม of scan ทั้งฉาก (วินาที) ของเดิมเต็มทุก 20 วิ = ถ่างขึ้น 15 เท่า v1.40
local SCAN_EVERY = 300
-- class ที่สืบทอด BaseDecal มีแค่ Decal กับ WallMountedDecal เท่าที่ Roblox มีตอนนี้ จึงเทียบClassNameเอา
-- shortcut: ถ้าวันหน้ามี class ลูก BaseDecal ตัวอื่น ของใหม่จะหลุดไม่ถูกปิด
-- (วัดจริงบน client นี้ตอนกำลังชก Decal = 0 ตัว ดูบรรทัด 330)
local DECAL = { Decal = true, WallMountedDecal = true }
-- fxOff = จำนวนที่ปิดใหม่ตั้งแต่บรรทัด FPS ล่าสุด (เทียบได้กับ now=/base= ที่วัดราย 60 วิ)
-- fxTot = ปิดรวมทั้ง session = ความหมายเดิมของ off= ในแถว FPS ก่อน v1.40 (ของเดิมสะสมอย่างเดียว
-- เทียบรายนาทีไม่ได้: เห็น off=995 แล้วไม่รู้ว่าเพิ่งปิดรอบนี้หรือย้อนหลังทั้งคืน)
-- fxRel = รอบ re-apply ที่เจอว่าเกมตั้งกลับแล้วเราต้องปิดซ้ำ = หลักฐานว่าวนซ้ำจำเป็นจริงไหม
local fxOff, fxTot, fxRel = 0, 0, 0
local function killFx(inst)
	local cls = inst.ClassName
	if FX[cls] then
		if inst.Enabled then
			inst.Enabled = false
			fxOff, fxTot = fxOff + 1, fxTot + 1
			if not trk[inst] and trkN < TRK_MAX then
				trkN, trk[inst] = trkN + 1, "Enabled"
			end
		end
	elseif DECAL[cls] then
		-- ใส่ pcall ไว้เหมือนของเดิม: property write บน instance ที่กำลังถูกรื้อ error ได้
		-- และถ้ามัน error กลาง loop scan จะทำให้เธรัด FPS ตายเงียบ ๆ ทั้งเธรด
		pcall(function()
			if inst.Transparency < 1 then
				inst.Transparency = 1
				fxOff, fxTot = fxOff + 1, fxTot + 1
				if not trk[inst] and trkN < TRK_MAX then
					trkN, trk[inst] = trkN + 1, "Transparency"
				end
			end
		end)
	end
end

-- วนซ้ำเฉพาะรายการที่เรามี ไม่ใช่ scan ทั้งฉาก (สาเหตุที่ของเดิม scan ทั้งฉาก: เกม restore
-- Lighting/effect คืนระหว่างแมท ผ่าน attribute CachedLighting)
-- trk เป็น weak table = key ที่-instance ตายไปแล้วอาจจะยังค้างอยู่ในรอบที่ iterates อยู่
-- จึงอ่าน property ใน pcall ถ้าอ่านไม่ได้ (ถูกลบไปแล้ว) ให้คัดออกจากตาราง
local function reapplyFx()
	local live = 0
	for inst, prop in pairs(trk) do
		local ok = pcall(function()
			if prop == "Enabled" then
				if inst.Enabled then
					inst.Enabled = false
					fxRel = fxRel + 1
				end
			elseif inst.Transparency < 1 then
				inst.Transparency = 1
				fxRel = fxRel + 1
			end
		end)
		if ok then
			live = live + 1
		else
			trk[inst] = nil
		end
	end
	-- trkN ต้องนับใหม่ทุกรอบ เพราะตารางเป็น weak = key หายไปเองตอนที่ GC เก็บ instance
	-- ถ้าใช้ตัวนับที่บวกอย่างเดียว มันจะไม่มีวันลด แล้วชน TRK_MAX หยุด track ถาวรเงียบ ๆ
	trkN = live
end

-- ตั้งค่าภาพทีละ property ผ่าน set1 เพราะ client ของ Roblox build นี้ (วัดสด 29 ธ.ค.) ไม่มี
-- CloudsEnabled / CloudDensity / EnvironmentSpecularContribution / Terrain.DecorativeModelList /
-- settings().Rendering.TextureCompressionMode / SurfaceAppearance.DetailTexture อยู่แล้ว
-- ถ้ารวมไว้ใน pcall เดียว บรรทัดแรกที่พังจะทำให้บรรทัดหลังไม่ทำงาน (เคยเป็นแบบนั้น)
local function set1(obj, prop, val)
	pcall(function()
		obj[prop] = val
	end)
end

-- v1.40 แยก boostScene เป็น 2 ส่วน เพราะของเดิมรวม "ตั้งค่าคงที่" (ถูกวนซ้ำ) กับ "scan ทั้งฉาก"
-- (แพงมาก) ไว้ฟังก์ชันเดียว ทำให้ทุก 20 วิโดน full scan ไปด้วยทั้งที่ไม่จำเป็น
-- boostProps = ค่าที่เกม restore คืนได้จริง (Lighting ผ่าน CachedLighting) + effect ใน Lighting
-- เด็กของ Lighting มีหลักสิบตัววนซ้ำถูก reapplyFx() ที่ใช้ตัวเลขจาก trk เท่านั้น
local function boostProps()
	local li = game:GetService("Lighting")
	set1(li, "GlobalShadows", false)
	-- ใน scene มี Cloud เป็น child ของ Lighting = 0 ตัว และ Light = 0 ตัวตอนกำลังชก (วัดจริง)
	-- เลยไม่มีอะไรให้ลบเรื่องเมฆ/แสงบนเครื่องนี้ เหลือแค่ปิดเงา + หมอก ที่เหลือคือ effect (ดู FX ด้านบน)
	for _, c in ipairs(li:GetChildren()) do
		if c:IsA("Atmosphere") then -- หมอกเติมเต็มจอทุกเฟรม = กิน GPU หนักที่สุดอย่างหนึ่ง
			set1(c, "Density", 0)
			set1(c, "Haze", 0)
			set1(c, "Glare", 0)
		end
		killFx(c)
	end
	local t = workspace.Terrain
	set1(t, "WaterWaveSize", 0)
	set1(t, "WaterWaveSpeed", 0)
	set1(t, "WaterTransparency", 1)
end

-- scan ทั้งฉาก: ofเดิมเรียกทุก 20 วิ v1.40 เหลือครั้งเดียวตอนเปิด + เป็น safety net ทุก SCAN_EVERY วิ
-- trk พลาดได้ 2 ทาง = เกิน TRK_MAX แล้วหยุดรับเพิ่ม กับ instance ที่เกมสร้างตอน fpsBoost ยังไม่ติด
-- ตัวเลขนัด 300 วิยังถี่พอจะตามทันของที่เกมตั้งกลับ (ของเดิม 20 วิ) แต่ไม่สร้าง array ทุก 20 วิ
local function scanScene()
	for _, inst in ipairs(workspace:GetDescendants()) do
		killFx(inst)
	end
end

-- boostScene = full pass ใช้ตอนเปิดสคริปต์เท่านั้น (ของเดิม fpsBoost เรียก loop เองที่ตรงนี้)
local function boostScene()
	boostProps()
	scanScene()
end

-- วัดจริงบนเครื่อง 4 จอ (i5-12400F + GTX 1060, VRAM ใช้ 4888/6144 MB) ตอนแมทกำลังชกบนจอนี้
-- เปิดเอฟเฟกต์: เฉลี่ย 32-37 FPS + มีเฟรมช้าเกิน 0.3 วินาที 7-12 ครั้งต่อ 240 เฟรม
-- ปิดเอฟเฟกต์: เฉลี่ย 44-50 FPS + เหลือ 0-6 ครั้ง (ค่ามัธยฐานเท่ากัน 62 เพราะชนเพดาน 60 ของเกม)
-- ที่ลองเปลี่ยนวิธีเรนเดอร์ (ShadowMap -> Compatibility) ด้วย ไม่ได้อะไรเพิ่ม จึงไม่ใส่
-- ที่ลองแล้วไม่ช่วย: ลดคุณภาพภาพเป็น Level01 (29 -> 23 FPS), ตั้งเพดานเฟรมเป็น 240 (เท่าเดิม 41)
-- ปิดแค่ภาพ ไม่แตะตัวเลขที่เกมใช้อ่านผล ยังชกและนับกล่องเหมือนเดิม
local function fpsBoost()
	-- FRM = ตัวที่เกมลดความละเอียดภาพให้อัตโนมัติเพื่อให้ตัวเลขเฟรมดูดี
	-- ปิดแล้วภาพนิ่งขึ้นจริง วัดเทียบตอนเปิด/ปิดบนเครื่องเดียวกัน: dog 25.6 -> 28.4 FPS, lion 35.6 -> 41.1 FPS
	-- ใช้ pcall เพราะ executor บางตัว/มือถือไม่มีค่านี้ ตั้งตรง ๆ แล้ว script หยุดรัน
	pcall(function()
		settings().Rendering.EnableFRM = false
	end)
	boostScene()
	-- เกมสร้างสะเก็ดใหม่ทุกลูกที่โดน = ต้องปิดต่อเนื่อง ไม่งั้นสะสมจนกระตุกเท่าเดิม
	STATE.connect(workspace.DescendantAdded, killFx)
	-- นับเฟรมจริง + วนซ้ำเป็นระยะ + เขียนลง stats ให้เทียบเลขได้ (v1.37)
	-- ของเดิมวัดครั้งเดียวตอนโหลด แล้วไม่รู้ว่าผลยังอยู่ไหม (เกม restore Lighting ผ่าน attribute CachedLighting)
	local RunService = game:GetService("RunService")
	local frames, fpsAt = 0, os.clock()
	local fpsNow, fpsBase, tick = 0, 0, 0
	STATE.connect(RunService.RenderStepped, function()
		frames = frames + 1
	end)
	task.spawn(function()
		while alive() do
			task.wait(1)
			local now = os.clock()
			if now - fpsAt >= 1 then
				fpsNow = math.floor(frames / (now - fpsAt) + 0.5)
				frames, fpsAt = 0, now
				tick = tick + 1
				if tick == 2 then
					fpsBase = fpsNow -- วินาทีแรกยังไม่ได้แตะ scene = ค่าฐานของจอนี้
				end
				-- สวิตช์ fpsOn ในเมนู = ปิดได้เฉพาะการวนตั้งค่าใหม่ (ค่าที่ตั้งไปแล้วคืนไม่ได้ ต้อง rejoin)
				-- v1.40 รอบ 20 วิแตะแค่ Lighting + รายการ trk (ของเดิม scan ทั้งฉากทุก 20 วิ
				-- = สร้าง array จาก instance หลายหมื่นตัว every 20s x 5 จอ) full scan เหลือทุก SCAN_EVERY วิ
				if farm.fpsOn ~= false then
					if tick == 2 or tick % SCAN_EVERY == 0 then
						boostScene()
					elseif tick % 20 == 0 then
						boostProps()
						reapplyFx()
					end
				end
				if tick % 60 == 0 then
					-- off = ปิดใหม่ใน 60 วิล่าสุด (ความหมายเดิมคือสะสมทั้ง session ย้ายไป tot)
					-- rel > 0 = หลักฐานว่าเกมตั้ง effect กลับจริงจึงต้องมีรอบ re-apply
					logLine("FPS", string.format("now=%d base=%d off=%d tot=%d rel=%d trk=%d boostOn=%s",
						fpsNow, fpsBase, fxOff, fxTot, fxRel, trkN, tostring(farm.fpsOn ~= false)))
					fxOff, fxRel = 0, 0
				end
			end
		end
	end)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function stickAlong(dir)
	local cf = workspace.CurrentCamera.CFrame
	local look = flat(cf.LookVector)
	local right = flat(cf.RightVector)
	if look.Magnitude < 0.01 or right.Magnitude < 0.01 then
		return Vector3.zero
	end
	return Vector3.new(dir:Dot(right.Unit), 0, -dir:Dot(look.Unit))
end

local function stickToward(fromPos, toPos)
	local d = flat(toPos - fromPos)
	if d.Magnitude < 0.05 then
		return Vector3.zero
	end
	return stickAlong(d.Unit)
end

-- v1.40 cache instance ที่ resolve แล้วไว้ใช้ซ้ำ แทนการ FindFirstChild ใหม่ทุกรอบ
-- ลูปชกวนทุก LOOP_WAIT = 0.02 วิ = 50 ครั้ง/วินาที ของเดิม 1 รอบเรียก FindFirstChild ~6 ครั้ง
-- (States/ชื่อเรา, CharacterData, Occupied, Humanoid, HumanoidRootPart) ทั้งที่ระหว่างแมทแทบไม่มีอะไรย้าย
-- เกณฑ์ล้าง cache = ต้นทางเปลี่ยน (pl.Character) หรือ instance ที่จำไว้หลุดจาก tree (Parent = nil)
-- ไม่ใช่การเดาเวลา จึงยังเห็น CharacterData ที่เกมรื้อแล้วสร้างใหม่ทันรอบถัดไป
local stateCache = { char = nil, st = nil, cd = nil, occ = nil, hum = nil, hrp = nil }
local function getState()
	local char = pl.Character
	local c = stateCache
	if c.char == char and c.st and c.st.Parent and c.cd and c.cd.Parent and c.occ and c.occ.Parent
		and c.hum and c.hum.Parent and c.hrp and c.hrp.Parent then
		return c.cd, c.occ, c.hum, c.hrp
	end
	c.char = char
	local st = workspace.States:FindFirstChild(pl.Name)
	c.st = st
	c.cd = st and st:FindFirstChild("CharacterData")
	c.occ = st and st:FindFirstChild("Occupied")
	c.hum = char and char:FindFirstChildOfClass("Humanoid")
	c.hrp = char and char:FindFirstChild("HumanoidRootPart")
	return c.cd, c.occ, c.hum, c.hrp
end

-- คืน (ตัวละครอีกฝ่าย, HumanoidRootPart, โฟลเดอร์พลังเลือดของเขา, โฟลเดอร์สถานะการชกของเขา)
-- โฟลเดอร์สถานะอยู่ใน workspace.States เหมือนของเรา ใช้ดูเลือด + พลัง + ว่าเขายกการ์ดอยู่ไหม
-- สำคัญ: อ่านจาก CharacterData เท่านั้น Occupied ของผู้เล่นอื่นไม่ replicate มา client (วัดสด 113 ตัวอย่าง = false ทั้งหมด)
-- v1.40 cache HumanoidRootPart + CharacterData ของอีกฝ่ายไว้เทียบ reference ที่ใช้ตัดสินทุก tick
-- ยังอ่าน cd.Opponent.Value + opp.Character ทุกรอบ (2 property read) เพราะอีกฝ่าย respawn กลางแมทได้
-- ถ้า cache ตัวละครไว้ลูปจะปล่อยหมัดใส่ model ที่ตายไปแล้วทั้งแมท (อาการ = punch ไม่ออกเงียบ ๆ)
-- เกณฑ์ล้าง cache = ochar เปลี่ยน หรือ instance ที่จำไว้หลุดจาก tree (Parent = nil)
local oppCache = { ochar = nil, ohrp = nil, ocd = nil }
local function getOpponent(cd)
	local opp = cd and cd.Opponent and cd.Opponent.Value
	if not opp then
		oppCache.ochar, oppCache.ohrp, oppCache.ocd = nil, nil, nil
		return nil, nil, nil
	end
	local ochar = opp
	if not opp:IsA("Model") then
		ochar = opp.Character
	end
	local c = oppCache
	if ochar ~= c.ochar or not c.ohrp or not c.ohrp.Parent then
		c.ochar = ochar
		c.ohrp = ochar and ochar:FindFirstChild("HumanoidRootPart")
		local st = ochar and workspace.States:FindFirstChild(ochar.Name)
		c.ocd = st and st:FindFirstChild("CharacterData")
	elseif not c.ocd or not c.ocd.Parent then
		-- CharacterData ของเขาถูกรื้อ/สร้างใหม่ = หาดใหม่เฉพาะตัวนี้ ohrp ยังใช้ได้
		local st = workspace.States:FindFirstChild(ochar.Name)
		c.ocd = st and st:FindFirstChild("CharacterData")
	end
	return c.ochar, c.ohrp, c.ocd
end

-- v1.47 cache Value ของ CharacterData ต่อโฟลเดอร์ (weak key) กัน FindFirstChild ทุก tick
-- คืน field เป็น nil ได้ถ้าเกมไม่มีค่านั้น; สร้างใหม่เมื่อโฟลเดอร์เปลี่ยนหรือค่าที่จำไว้หลุดจาก tree
-- v1.47 fix (D2): เก็บตารางว่างด้วยพร้อม TTL 1 วิ ของเดิมถ้าโฟลเดอร์ยังไม่มี field เลย
-- จะไม่ถูก cache = 6 FindFirstChild + สร้าง table ใหม่ทุกรอบ (0.02 วิ) ตลอดช่วงนั้น
-- ตัด blk ออกเพราะไม่มีใครอ่านค่านี้จาก cache (Blocking ยังอ่านตรงที่อื่น) = เสีย 1 หา+1 เช็คParent
local cdValsCache = setmetatable({}, { __mode = "k" })
local cdValsAt = setmetatable({}, { __mode = "k" })
local function cdVals(cd)
	if not cd then
		return nil
	end
	local v = cdValsCache[cd]
	local at = cdValsAt[cd]
	if v and (not at or os.clock() - at < 1) then
		local dead = false
		for _, x in pairs(v) do
			if x.Parent == nil then
				dead = true
				break
			end
		end
		if not dead then
			return v
		end
	end
	local nv = {
		sta = cd:FindFirstChild("Stamina"),
		msta = cd:FindFirstChild("MaxStamina"),
		be = cd:FindFirstChild("BlockEnergy"),
		mbe = cd:FindFirstChild("MaxBlockEnergy"),
		pd = cd:FindFirstChild("PerfectDodgeMeter"),
		dash = cd:FindFirstChild("Dashing"),
	}
	cdValsCache[cd] = nv
	cdValsAt[cd] = os.clock()
	return nv
end

local function findRing(wantId)
	local id = wantId or RING_ID
	for _, r in workspace.Rings:GetChildren() do
		if r:GetAttribute("RingId") == id then
			return r
		end
	end
	return workspace.Rings:GetChildren()[1]
end

local function padFree(pad)
	local ia = pad and pad:FindFirstChild("IsActive")
	return ia ~= nil and (not ia.Value)
end

-- เบาะบอกว่าใครยืนอยู่ผ่าน TextLabel ใน Part ชื่อ Name (ขึ้น EMPTY = ยังไม่มีใคร) ใช้หาเวทีที่มีคนรอชก
-- v1.40 cache ผลต่อ pad เพราะ FindFirstChildWhichIsA("TextLabel", true) เป็น recursive ลงทั้ง subtree
-- ของป้ายชื่อ และถูกเรียกจาก someoneWaiting (ทุกเวที) + findFreePad (ทุกเวที x 2 เบาะ)
-- TTL 1.5 วิ = ของเดิมตรวจซ้ำทุก 5 วิตอนรอแมท จึงยังไม่พลาดคนที่ขึ้นมาใหม่เกิน 1.5 วิ
-- เก็บผล "ไม่มีใครยืน" ด้วย (negative cache) ไม่งั้นจุดที่เวทีว่างทั้งเซิร์ฟจะสแกนถี่ที่สุด
-- weak table (__mode="k") = เบาะที่ถูกสร้างใหม่จะไม่อ่านค่าเก่าผิดตัว
local padCache = setmetatable({}, { __mode = "k" })
local PAD_TTL = 1.5
local function padUser(pad)
	if not pad then
		return nil
	end
	local c = padCache[pad]
	local now = os.clock()
	if c and now - c.at < PAD_TTL then
		return c.who
	end
	local nm = pad:FindFirstChild("Name")
	local lbl = nm and nm:FindFirstChildWhichIsA("TextLabel", true)
	local t = (lbl and lbl.Text) or ""
	-- ใช้ if-then-else ไม่ใช่ `and nil or t` เพราะแบบหลังจะตกไป or เสมอ = คืน "" ทั้งที่เบาะว่าง
	local who = if (t == "" or t == "EMPTY") then nil else t
	padCache[pad] = { at = now, who = who }
	return who
end

-- ช่อง Player1/Player2 ใน RingStats ไม่ได้ผูกกับชื่อบัญชีหรือเบาะ (เดิมเดาจากชื่อ dog/IOS อย่างเดียว)
-- CurrentRingStats ของเราคือช่องของเรา อีกช่องที่เหลือคือของอีกฝ่าย ใช้ได้กับทุกคนในเซิฟ
-- v1.40 cache คู่ (crs -> stats อีกช่อง) เพราะลูปชกเรียกทุก 0.02 วิ = สร้าง array จาก GetChildren()
-- 50 ครั้ง/วินาทีทั้งที่ค่าเดิมทั้งแมท ไม่ cache ผล "ไม่เจอ" เพื่อว่าถ้าเกมสร้างช่องใหม่จะเห็นทันที
local oppStatsCache = { from = nil, to = nil }
local function oppStatsOf(crs)
	local parent = crs and crs.Parent
	if not parent then
		return nil
	end
	local c = oppStatsCache
	if c.from == crs and c.to and c.to.Parent then
		return c.to
	end
	for _, s in ipairs(parent:GetChildren()) do
		if s ~= crs and s:FindFirstChild("Knockdowns") then
			c.from, c.to = crs, s
			return s
		end
	end
	c.from, c.to = crs, nil
	return nil
end

-- เวทีนี้มีบัญชีเราเองยืนอยู่ไหม (โหมด solo ต้องเลี่ยง ไม่งั้นได้ชกกับตัวเอง)
-- ใช้ padUser ซึ่ง cache 1.5 วิต่อเบาะ = 2 อ่าน/เวที ไม่เพิ่มงานต่อ tick ตอนชก
local function ringHasSelf(ring)
	for _, name in ipairs({ "Pad1", "Pad2" }) do
		local who = padUser(ring:FindFirstChild(name))
		if who and SELF_NAMES[who] then
			return true
		end
	end
	return false
end

-- มีเวทีอื่นที่คนยืนรออยู่ (เบาะหนึ่งว่าง อีกเบาะมีชื่อคนอื่น) = ควรย้ายไปหาเขาแทนที่จะยืนรอฟรี
-- ข้ามเวทีที่ตัวเองยืนอยู่ ไม่งั้นจะออกมาเลือกซ้ำที่เดิมทุก 5 วิตอนกำลังรอเกมจับคู่
local function someoneWaiting(exceptRing)
	for _, ring in ipairs(workspace.Rings:GetChildren()) do
		if ring ~= exceptRing then
			local a, b = ring:FindFirstChild("Pad1"), ring:FindFirstChild("Pad2")
			if a and b then
				for _, pair in ipairs({ { a, b }, { b, a } }) do
					local who = padUser(pair[2])
					-- v1.46 ข้ามบัญชีเราเองด้วย: ของเดิมเห็นชื่อบัญชีเรา = "มีคนรอ" แล้วทิ้งเวทีที่เราเพิ่งเดินไปถึง
					-- แต่ findFreePad โหมด solo ก็เลือกเวทีนั้นมาเพราะเห็นชื่อนั้นเหมือนกัน = วนเลือก/ทิ้งซ้ำทุก 5 วิ
					-- (ตรวจทุก 5 วิใน waitMatch เฉพาะโหมด solo เท่านั้น บัญชีเราจึงไม่ควรถัดสินอะไรเลย)
					if padFree(pair[1]) and who and who ~= pl.Name and not SELF_NAMES[who] then
						return true
					end
				end
			end
		end
	end
	return false
end

-- คนอื่นในเซิฟจะไม่ถูกจับคู่ถ้าเมนูเกมปิด PvP ไว้ สลับให้เฉพาะตอนโหมดชกกับคนอื่น
local function ensurePvP()
	local cd = getState()
	local off = cd and cd:FindFirstChild("PvPOff")
	if off and off.Value then
		pcall(function()
			game.ReplicatedStorage.RemoteEvents.SwitchPvP:Fire()
		end)
		note("PvP was off, switched it on")
	end
end

-- คืน (ring, pad, base) ของเบาะที่ยังว่าง คำนวณตอนเดิน ไม่ใช่ตอนโหลดสคริปต์
-- ของเดิมตายตัวว่าคนชื่อ dog498765320 ใช้ Pad1 เท่านั้น: ถ้าอีกเครื่องใช้ชื่อบัญชีอื่น (ตอนแจกเพื่อน)
-- หรือมีคนอื่นมายืนก่อน ทั้งสองตัวจะมุ่งไปเบาะเดียวกัน แล้วตัวที่มาทีหลังยืนนิ่งรอทั้งแมท
-- ลำดับ: เบาะของเรา -> อีกเบาะของเวทีนี้ -> ไล่เวทีอื่น (เบาะของตัวเองก่อนเหมือนกัน)
-- nearest = เดินไปเวทีที่ใกล้ตัวละครที่สุด แทนที่จะยึดเวทีเลขที่ตั้งไว้ (เซิร์ฟ global มีหลายเวที
-- และแต่ละตัวเกิดคนละจุด ของเดิมเดินไปเวที 1 อย่างเดียว บางทีไกลกัน 250 studs ใช้เวลาเดินเป็นนาที)
-- สลับลำดับเฉพาะเวทีที่จะมองก่อน กติกาเลือกเบาะยังเหมือนเดิมทุกข้อ
local function findFreePad(wantId, solo, nearest)
	local first = findRing(wantId)
	local order = {}
	local _, _, _, hrp = getState()
	if nearest and hrp then
		-- วัดจาก PrimaryPart ชื่อ "Centre" ซึ่งเวทีทั้ง 13 ตัวมีครบ (ยืนยันจากในเซิร์ฟจริง)
		local listed = {}
		for _, r in workspace.Rings:GetChildren() do
			local ok, pv = pcall(function()
				return r:GetPivot().Position
			end)
			table.insert(listed, { r = r, d = if ok then (pv - hrp.Position).Magnitude else 1 / 0 })
		end
		table.sort(listed, function(a, b)
			return a.d < b.d
		end)
		for _, e in ipairs(listed) do
			table.insert(order, e.r)
		end
	else
		if first then
			table.insert(order, first)
		end
		for _, r in workspace.Rings:GetChildren() do
			if r ~= first then
				table.insert(order, r)
			end
		end
	end
	if solo then
		-- ไปเวทีที่มีคนยืนอยู่เบาะตรงข้ามก่อน (เกมจับคู่คนที่อยู่ในเวทีเดียวกัน)
		for _, ring in ipairs(order) do
			for _, name in ipairs({ "Pad1", "Pad2" }) do
				local pad = ring:FindFirstChild(name)
				local other = ring:FindFirstChild(if name == "Pad1" then "Pad2" else "Pad1")
				local who = padUser(other)
				local base = pad and pad:FindFirstChild("Base")
				if base and padFree(pad) and who and who ~= pl.Name and not SELF_NAMES[who] then
					return ring, pad, base
				end
			end
		end
	end
	-- เบาะว่างที่ไหนก็ได้: โหมด solo ให้ข้ามเวทีที่มีบัญชีเราเองยืนอยู่ก่อน
	-- เพราะเกมจับคู่คนที่อยู่ในเวทีเดียวกัน = เราได้ชกกับตัวเอง เสียกล่องฟรี 1 แมท
	-- ผ่านที่ 2 ยังยอมใช้เวทีเหล่านั้น (เซิร์ฟว่างทั้งเซิร์ฟ) ไม่งั้นจะกลายเป็นไม่ได้ชกเลย
	local passes = if solo then 2 else 1
	for pass = 1, passes do
		for _, ring in ipairs(order) do
			if not (pass == 1 and solo and ringHasSelf(ring)) then
				for _, name in ipairs({ PAD_NAME, if PAD_NAME == "Pad1" then "Pad2" else "Pad1" }) do
					local pad = ring:FindFirstChild(name)
					local base = pad and pad:FindFirstChild("Base")
					if base and padFree(pad) then
						return ring, pad, base
					end
				end
			end
		end
	end
	-- ไม่มีเบาะว่างเลย (แมทคนอื่นยังชกอยู่) คืนเบาะของเราที่เวทีแรกของคิว ให้นั่งรอเกมดึงเข้าคิว
	local head = order[1]
	local pad = head and head:FindFirstChild(PAD_NAME)
	return head, pad, pad and pad:FindFirstChild("Base")
end

local function walkToPad(ring, pad, base)
	if not (ring and pad and base and pad.IsActive) then
		note("no free pad on any ring")
		return false
	end
	-- 150 วินาทีนับเฉพาะตอนที่ไม่โดนเกมล็อกตัว (นับแบบเดดไลน์ = คัตซีนยาวกินเวลาหมดก่อน เป็น no-pad ทั้งที่เดินได้)
	-- v1.40 เปลี่ยน budget เป็น deadline จากนาฬิกาจริง: ของเดิมหัก 0.05 ต่อรอบ loop ทั้งที่ task.wait(0.05)
	-- บนจอ FPS ต่ำใช้เวลาต่อรอบมากกว่า 0.05 วิ = 150 "วิ" ในโค้ดบานปลายกว่าของจริง (จำนวนที่บานยังไม่วัด)
	local deadline = os.clock() + WALK_TIMEOUT
	local lockNote = 0
	local wps, wi
	-- หลังจบแมทเกมเคยล็อกตัวให้นิ่งสนิท (ป้อน stick แล้วความเร็วเป็น 0) เครื่องที่ติดอยู่จะเดินไป Pad ไม่ถึง
	-- ถ้า 8 วิที่แล้วไม่ขยับเลย ให้วางตัวลงเหนือเบสของเวทีใหม่ เกมจะดึงเข้าคิวชกต่อเอง
	local anchor, anchorAt
	while os.clock() < deadline and alive() and farm.farmOn ~= false do
		installPatch()
		if pad.IsActive.Value then
			return true
		end
		-- v1.40 เรียก getState รอบเดียว ของเดิมเรียก 2 รอบต่อบน loop เดียว (cd รอบหนึ่ง hum/hrp อีกรอบ)
		local cd, _, hum, hrp = getState()
		if cd and cd.Opponent.Value and cd.CurrentRingStats.Value then
			return true
		end
		if hum and hrp and cd and cd.CanWalk.Value and not cd.Cutscene.Value then
			if not anchor or (hrp.Position - anchor).Magnitude > 1 then
				anchor = hrp.Position
				anchorAt = os.clock()
			elseif os.clock() - anchorAt > 8 then
				local ok, err = pcall(function()
					hrp.CFrame = base.CFrame + Vector3.new(0, 4, 0)
				end)
				note(if ok then "stuck, placed above pad" else "place failed " .. tostring(err))
				anchorAt = os.clock()
			end
			if not wps or wi > #wps then
				local path = PathfindingService:CreatePath({
					AgentRadius = 3,
					AgentHeight = 5,
					AgentCanJump = false,
					WaypointSpacing = 4,
				})
				path:ComputeAsync(hrp.Position, base.Position)
				if path.Status == Enum.PathStatus.Success then
					wps = path:GetWaypoints()
				else
					note("pad path failed " .. tostring(path.Status))
					wps = { { Position = base.Position } }
				end
				-- v1.40: CreatePath คืน Instance จริง ของเดิมไม่เคย Destroy
				-- (ลูปนี้วางทางใหม่ทุกครั้งที่หมด waypoint = หลายรอบต่อการเดินหนึ่งเบาะ x 5 จอ)
				-- GetWaypoints() ให้ table ออกมาแล้ว ลบทิ้งได้ทันทีไม่กระทบการเดิน
				pcall(function()
					path:Destroy()
				end)
				wi = 1
				while wi <= #wps and flat(wps[wi].Position - hrp.Position).Magnitude < 3 do
					wi += 1
				end
			end
			if wi <= #wps then
				local wp = wps[wi]
				MOVE = stickToward(hrp.Position, wp.Position)
				if flat(wp.Position - hrp.Position).Magnitude < 3 then
					wi += 1
				end
			end
		else
			-- เกมล็อกตัว (คัตซีน/ลุกจากน็อค) ป้อน stick ไปก็ไม่ขยับ ใส่ log ไว้ว่าทำไมยังไม่เดิน
			if os.clock() - lockNote > 5 then
				lockNote = os.clock()
				note(string.format("pad wait: game holds the body (cutscene=%s canwalk=%s)",
					tostring(cd and cd.Cutscene.Value), tostring(cd and cd.CanWalk.Value)))
			end
			MOVE = Vector3.zero
		end
		task.wait(0.05)
	end
	return pad.IsActive.Value
end

local function waitMatch(solo, myRing)
	local deadline = os.clock() + (if solo then SOLO_WAIT else 60)
	local recheck = 0
	while os.clock() < deadline and alive() and farm.farmOn ~= false do
		local cd = getState()
		if cd and cd.Opponent.Value and cd.CurrentRingStats.Value then
			return cd.CurrentRingStats.Value -- คืนช่อง stats ของเรา (อีกช่องคือของอีกฝ่าย)
		end
		-- คนอื่นอาจขึ้นมาเบาะตรงข้ามตอนเราเพิ่งเดินถึง: ตรวจเป็นระยะแล้วไปเลือกเวทีใหม่
		if solo and os.clock() >= recheck then
			recheck = os.clock() + 5
			if someoneWaiting(myRing) then
				return nil
			end
		end
		task.wait(0.2)
	end
	return nil
end

-- คืนการเดิน + การควบคุมให้ตัวละคร เหมือนตอนที่ยังไม่ได้รันสคริปต์
local function handsOff()
	sendBlock(false)
	MOVE = Vector3.zero
	if patched then
		controls.GetMoveVector = rec.origGMV
		patched = false
	end
end

-- อ่านค่าจากเมนูหนึ่งครั้งต่อหนึ่งแมท
local function settings()
	return {
		winner = farm.winner or WINNER_NAME,
		loserKd = math.min(2, tonumber(farm.loserKd) or LOSER_KD),
		ease = math.max(1, tonumber(farm.easeMul) or EASE_GAP),
		loserHeavy = farm.loserHeavy ~= false,
		human = farm.humanOn ~= false,
		fast = farm.fastOn == true,
		lock = farm.lockOn == true,
		solo = farm.solo == true,
		ringNearest = farm.ringNearest == true,
		hop = farm.hopOn ~= false,
		hopAfter = math.max(1, math.floor(tonumber(farm.hopAfter) or HOP_AFTER)),
		retreat = farm.retreatOn ~= false,
		rate = tonumber(farm.punchRate) or HUMAN_RATE,
		range = tonumber(farm.punchRange) or PUNCH_RANGE,
		gap = tonumber(farm.fireGap) or FIRE_GAP,
		ring = tonumber(farm.ringId) or RING_ID,
		m1 = farm.m1 ~= false,
		guard = farm.guardOn ~= false,
		dash = farm.dashOn ~= false,
		counter = farm.counterOn ~= false,
		feint = farm.feintOn ~= false,
		ult = farm.ultOn ~= false,
		ultHp = tonumber(farm.ultHp) or ULT_HP,
		-- v1.41 3 ตัวเลือกใหม่: ค่าเริ่มต้นปิดหมด เปิดเมื่อเมนูสั่งเท่านั้น
		pdHeavyOn = farm.pdHeavyOn == true,
		noTurtleOn = farm.noTurtleOn == true,
		guardBreakOn = farm.guardBreakOn == true,
		guardLights = math.max(1, math.min(6, tonumber(farm.guardLights) or 6)),
		-- v1.43 2 ตัวเลือกใหม่จาก tip research: ปิดเป็นค่าเริ่มต้นทั้งคู่
		ultBreakOn = farm.ultBreakOn == true,
		adrGateOn = farm.adrGateOn == true,
		-- v1.47 3 ตัวเลือกอ่านหลอดคู่ชก: ปิดเป็นค่าเริ่มต้นทั้งหมด
		guardMeterOn = farm.guardMeterOn == true,
		pdMeterOn = farm.pdMeterOn == true,
		stamMeterOn = farm.stamMeterOn == true,
		-- v1.48 3 ตัวเลือกเลิกซ้ำท่าเดิม/สอย m1: ปิดเป็นค่าเริ่มต้นทั้งหมด
		mixOn = farm.mixOn == true,
		pdM1On = farm.pdM1On == true,
		dashPunishOn = farm.dashPunishOn == true,
		-- v1.49: เกตเช็คระยะก่อนต่อย ใช้ lag ที่วัดจริงแทน 0.15 (ปิดเป็นค่าเริ่มต้น)
		reachGateOn = farm.reachGateOn == true,
		-- v1.51: หมัดก่อนลงปุ๊บ ส่งลูกถัดไปทันที ไม่ต้องรอจังหวะที่ตั้งไว้ตอนยิงลูกก่อน (ปิดเป็นค่าเริ่มต้น)
		chainOn = farm.chainOn == true,
		-- v1.52: ถอยพักสั้นลง + ยืนใกล้ขึ้นตอนพัก (ปิดเป็นค่าเริ่มต้น)
		wearyNear = farm.wearyNearOn == true,
	}
end

-- v1.46: บรรทัด MATCH ต้องบอกได้ว่าแมทนั้นใช้ build ไหน + กติกาชุดไหน
-- ของเดิมมีแต่ผล (score/T/L/P) = เอา 30 แมทมาเทียบไม่ได้ว่าเวอร์ชันไหนดีกว่าเวอร์ชันไหน
-- และเป็นเหตุผลที่ v1.44/v1.45 เปลี่ยนกลยุทธ์จากข้อมูลแล้วพิสูจน์ไม่ได้ว่าข้อมูลนั้นเปลี่ยนเพราะอะไร
-- ใช้ k1/k0 สั้น ๆ เพราะคอลัมน์เยอะขึ้นทุกเวอร์ชัน (ตอนนี้ 34) และคนอ่านคือ grep ไม่ใช่ตา
local function cfgText(s)
	local function bit(k, on)
		return k .. (on and 1 or 0)
	end
	return table.concat({
		"kd" .. tostring(s.loserKd), "ez" .. tostring(s.ease), "rate" .. tostring(s.rate),
		"rng" .. tostring(s.range), "gap" .. tostring(s.gap), "win" .. tostring(s.winner),
		bit("fst", s.fast), bit("hum", s.human), bit("lck", s.lock), bit("m1", s.m1),
		bit("grd", s.guard), bit("dsh", s.dash), bit("ctr", s.counter), bit("fnt", s.feint),
		bit("ult", s.ult), "uhp" .. tostring(s.ultHp),
		bit("lhv", s.loserHeavy), bit("rtt", s.retreat),
		bit("pdH", s.pdHeavyOn), bit("nt", s.noTurtleOn), bit("gb", s.guardBreakOn),
		"gl" .. tostring(s.guardLights), bit("ub", s.ultBreakOn), bit("adr", s.adrGateOn),
		bit("gm", s.guardMeterOn), bit("pm", s.pdMeterOn), bit("sm", s.stamMeterOn),
		bit("mx", s.mixOn), bit("p1", s.pdM1On), bit("dp", s.dashPunishOn), bit("rch", s.reachGateOn), bit("chn", s.chainOn),
		bit("wnr", s.wearyNear),
		bit("solo", s.solo), bit("near", s.ringNearest), bit("hop", s.hop), "ring" .. tostring(s.ring),
	}, "/")
end

-- กล่องรางวัลหลังจบแมท: วัดจริงแล้วว่าเกมไม่เคยตั้ง Common.Crate.Visible = true เลย
-- CreateCrateEffect จะ clone ทั้งเฟรมไปเป็น ScreenGui ชื่อ MatchResultsCrate/QuestMenuCrate แทน
-- script เดิมนับได้ 0 เสมอ ทั้งที่เกมจ่ายของจริง (เห็นใน traffic: CreateCrateEffect, Emotes, Seahorse, 1)
-- จึงนับจากตอนที่เกมเรียก CreateCrateEffect จริง (hook ครั้งเดียว อยู่ต่อข้าม reload ไม่ hook ซ้ำ)
-- payload ที่เห็นจริง = [1]ชื่อ effect [2]กล่อง [3]ของที่ได้ [4]จำนวน [5]รายชื่อที่สุ่มได้
-- HOOK_V = รูปร่างของ hook; ขยับเมื่อบังคับให้เครื่องที่ hook รูปเก่าค้างอยู่ติดใหม่ (ชั้นเก่าแค่นับในตารางที่ไม่มีใครอ่านแล้ว)
-- v3 = เพิ่มตาราง src นับกล่องแยกที่มา (hook เก่าไม่มี src ปิด wrapper แล้ว error)
-- v4 = เพิ่ม nGame นับเฉพาะกล่องรางวัลแมท (เดิม settleLate เทียบ n ที่รวมกล่องเควสต์/อีเวนต์
--      ทำให้ PAID-LATE สูงกว่าจริง) ตัวนับเดิมความหมายเปลี่ยนจึงต้องบังคับให้เครื่องเก่าติด hook ใหม่
local HOOK_V = 4
local function crateHook()
	local ok, eh = pcall(function()
		return require(game.ReplicatedStorage:WaitForChild("Modules"):WaitForChild("EffectHelper"))
	end)
	if (not ok) or type(eh) ~= "table" or type(eh.CreateCrateEffect) ~= "function" then
		return nil
	end
	local h = store.crate
	if h and h.v == HOOK_V and h.fn == eh.CreateCrateEffect then
		return h -- ยังติดอยู่ (ไม่ hook ซ้ำทับตัวเอง)
	end
	h = {v = HOOK_V, n = 0, nGame = 0, prize = "-", log = {}, src = {}}
	local orig = eh.CreateCrateEffect
	h.fn = function(a1, ...)
		h.n = h.n + 1
		local box, item = a1 and a1[2], a1 and a1[3]
		if type(item) == "table" then
			item = item.DisplayName or "หลายชิ้น"
		end
		h.prize = tostring(box or "?") .. ": " .. tostring(item)
		-- นับแยกที่มาของกล่อง (BetterGameReward = กล่องจากแมทชก, อย่างอื่น = เควสต์/กิจกรรม)
		-- ใช้เทียบจำนวนกับ rec.done เพื่อตอบว่า "จบแมทได้กล่องทุกครั้งจริงไหม"
		local src = tostring(box or "?")
		h.src[src] = (h.src[src] or 0) + 1
		-- วัดจริง: กล่องมาตอนหน้า MatchResults เปิด (ราว +59 วิหลังกดจบแมท) ไม่ใช่ตอนแมทจบ
		-- จึงจับเวลาไว้ด้วยว่าช้ากี่วินาที จะได้ไม่ต้องนั่งรอทั้งที่ไม่มีอะไรเกิด
		local after = math.floor(os.clock() - (store.endAt or os.clock()))
		-- nGame = นับเฉพาะกล่องที่เกมจ่ายเพราะแมทจบ (ชื่อ crate ลงท้าย GameReward)
		-- ชื่อที่เกมมีจริงและตั้ง IsGameRewardFormat = BetterGameReward, GameReward (รางวัลแมท)
		-- ส่วน BertoRewards, OPRewards, RankedReward = อีเวนต์/แรงค์ ต้องไม่ถูกนับเป็น PAID ของแมท
		if src:match("GameReward$") then
			h.nGame = h.nGame + 1
			h.after = after
		end
		table.insert(h.log, h.n .. " +" .. after .. "s " .. h.prize)
		if #h.log > 8 then
			table.remove(h.log, 1)
		end
		return orig(a1, ...)
	end
	eh.CreateCrateEffect = h.fn
	store.crate = h
	store.credited = 0 -- hook เริ่มนับใหม่ ตัวนับที่บันทึกไว้ก็ต้องเริ่มใหม่ด้วย
	-- แมทที่ค้างในคิวเทียบกับอัตรานับเก่าไม่ได้แล้ว เขียนเป็น UNMEASURED ให้เห็น อย่าหายเงียบ
	for _, p in ipairs(rec.unjudged or {}) do
		logLine("MATCH", string.format("#%d UNMEASURED crate hook reinstalled %s", p.n, p.snap or "-"))
	end
	rec.unjudged = {}
	return h
end

local function collectReward()
	local hook = crateHook()
	local pg = pl:FindFirstChildOfClass("PlayerGui")
	local common = pg and pg:FindFirstChild("Common")
	local crate = common and common:FindFirstChild("Crate")
	if (not hook) and not crate then
		note("no crate frame in this client")
		return false
	end
	local start = os.clock()
	store.endAt = start -- จุดอ้างอิงของ h.after = วินาทีที่แมทจบ
	-- shortcut: กล่องที่มาหลังหน้าต่างรอปิดจะถูกนับใน collectReward ครั้งถัดไป
	-- ของที่นับได้จึงอาจไปโผล่ในประวัติของแมทถัดไป 1 แมท (เวลาจริงดูใน store.crate.log)
	-- เทียบกับตัวนับสด (ไม่ใช่ค่าที่ snap ไว้ตอนเข้าฟังก์ชัน) เพราะ settleLate อาจแจกกล่องนั้นให้แมทก่อนหน้าไปแล้ว
	local got = false
	while os.clock() - start < REWARD_WAIT and alive() do
		-- สัญญาณหลัก = hook (นับเฉพาะกล่องรางวัลแมท), เผื่อกรณี hook เดิมไม่ติดก็ดู Visible ของเฟรม template ต่อ
		if (not got) and ((hook and (hook.nGame > (store.credited or 0))) or (crate and crate.Visible)) then
			got = true
			rec.prize = (hook and hook.prize) or "?"
			if hook and hook.nGame > (store.credited or 0) then
				store.credited = (store.credited or 0) + 1 -- แจกให้แมทนี้ใบเดียว ห้ามกระโดดข้ามตัวเลข
			end
			note("reward crate rolled: " .. tostring(rec.prize) .. " (+" .. tostring(hook and hook.after) .. "s)")
			-- ปุ่มข้ามอยู่บนเฟรมที่ clone ไป ไม่ใช่เฟรม template (ยิงตัวเดิมแล้วเงียบมาตลอด)
			pcall(function()
				local c = common and common:FindFirstChild("CrateRemove") or crate
				local skip = c and c:FindFirstChild("Skip")
				local ev = skip and skip:FindFirstChild("SkipCrate")
				if ev then
					ev:Fire(true)
				end
			end)
			break
		end
		task.wait(0.2)
	end
	if not got then
		rec.prize = "none"
	end
	return got
end

-- วัดจริง: กล่องมาตอนหน้า MatchResults เปิด (ราว +59 วิหลังกดจบแมท) แต่หน้าต่างรอมันมีแค่ 10 วิ
-- จึงตัดสินแมทที่ค้างไว้ทีหลัง ในรอบถัดไปของ loop หลัก (ท้ายไฟล์) = ได้นับกล่องที่มาช้า
-- โดยไม่ต้องยืนรอให้เสียเวลาชกแมทต่อไป
local CRATE_GRACE = 240 -- วินาทีที่ยังนับว่ากล่องของแมทก่อนหน้าอาจโผล่มาทัน
-- วัดจริง: กล่องมาช้าสุดที่ +205 วิ (lion) และ 150 เคยตัดสิน dog เป็น NO-CRATE ที่ +151 วิ
-- เพดานนี้เทียบเฉพาะหัวคิว จึงไม่ต้องกว้างกว่าเวลาแมทแล้ว (เมื่อก่อนตั้ง 240 เพราะคิดว่ารอบตัดสิน = หนึ่งแมท)
-- คิว ไม่ใช่ตัวแปรตัวเดียว: วัดจริง 13 แมทติดไม่มีบรรทัด MATCH เลย เพราะแมทใหม่เขียนทับแมทที่ยังไม่ถึงคิวตัดสิน
local function settleLate()
	local q = rec.unjudged
	if not q or #q == 0 then
		return
	end
	local hook = store.crate
	-- เกมจ่ายกล่องตามลำดับที่แมทจบ จึงตัดสินหัวคิวก่อน
	-- store.credited = จำนวนกล่องที่แจกให้แมทจบแล้วไป (ตัวเดียวกับ collectReward) = กล่องหนึ่งใบนับได้แมทเดียว
	while #q > 0 do
		local p = q[1]
		local waited = math.floor(os.clock() - p.at)
		table.remove(q, 1)
		if not hook then
			-- ไม่มี hook = วัดไม่ได้ ไม่ไปโทษเกมว่าไม่จ่ายกล่อง
			note("crate hook unavailable, match " .. tostring(p.n) .. " not judged")
			logLine("MATCH", string.format("#%d UNMEASURED no crate hook %s", p.n, p.snap or "-"))
		elseif hook.nGame > (store.credited or 0) then
			store.credited = (store.credited or 0) + 1
			rec.rewards = (rec.rewards or 0) + 1
			rec.prizes = (rec.prizes or 0) + 1
			note(string.format("late crate for match %d (+%ds) -> paid %d/%d", p.n, waited, (rec.rewards or 0), rec.done))
			logLine("MATCH", string.format("#%d PAID-LATE +%ds %s prize %s", p.n, waited, p.snap or "-", tostring(hook.prize)))
		elseif waited >= CRATE_GRACE then
			rec.missed = rec.missed + 1
			note(string.format(
				"NO crate %ds after match %d (total %d/%d paid) | we T%s L%s rate %s, opp %s | ดูเวลาจริงที่ _G.__boxer.crate.log",
				waited, p.n, (rec.rewards or 0), rec.done,
				tostring(rec.thrown), tostring(rec.landed), tostring(rec.myRate), tostring(rec.opp)
			))
			logLine("MATCH", string.format("#%d NO-CRATE +%ds %s", p.n, waited, p.snap or "-"))
		else
			table.insert(q, 1, p) -- ยังไม่หมดเวลา รอตัดสินรอบหน้า
			break
		end
	end
end

-- ชื่อสไตล์หมัดของแต่ละคน (เกมเก็บไว้ที่ States/<ชื่อ>/PlayerData/Style) ใช้เขียน log ว่าสไตล์ไหนไวเกิน
-- 289 -> 4:49 ใช้ทั้งตอนแสดงสดและในประวัติแมท
local function mmss(sec)
	return string.format("%d:%02d", math.floor(sec) // 60, math.floor(sec) % 60)
end

local function styleName(name)
	local pd = workspace.States:FindFirstChild(tostring(name))
	local st = pd and pd:FindFirstChild("PlayerData")
	local v = st and st:FindFirstChild("Style")
	return tostring(v and v.Value or "?")
end

-- ชกหนึ่งแมท คืน true เมื่อจบแมทจริง (false = ไปไม่ถึงเวที หรือถูกกดหยุดกลางทาง)
local function runMatch(s)
	-- "none" = ไม่กำหนดผู้ชนะ สองฝ่ายชกกันจริงจนเกมจบ (ไม่มีฝ่ายประคอง ไม่มีฝ่ายปิด)
	-- โหมดชกกับคนอื่นในเซิฟ: ไม่มีฝ่ายประคอง ฝ่ายปิด (อีกคนไม่ใช่คู่ซ้อมของเรา) ชกจริงจนเกมจบ
	local pick = (s.winner ~= "none") and (s.winner ~= "") and (not s.solo)
	local iWin = pick and (pl.Name == s.winner)
	installPatch()
	if s.solo then
		ensurePvP()
	end
	rec.phase = "walk-to-pad"
	-- เปิดแล้วช่อง "เลขเวที" ถูกข้าม (วัดระยะจริงจากตัวละคร ณ ตอนจะเดิน ไม่ใช่ค่าที่จำไว้)
	local near = s.ringNearest == true
	local ring, pad, base = findFreePad(s.ring, s.solo, near)
	note(string.format(
		"walking to %s of ring %s winner=%s kd=%s range=%s gap=%s solo=%s near=%s",
		tostring(pad and pad.Name),
		tostring(ring and ring:GetAttribute("RingId")),
		tostring(s.winner),
		tostring(s.loserKd),
		tostring(s.range),
		tostring(s.gap),
		tostring(s.solo),
		tostring(near)
	))
	if not walkToPad(ring, pad, base) then
		handsOff()
		if farm.farmOn == false then
			rec.status = "farm-off"
		else
			rec.status = "no-pad"
			note("never reached pad")
		end
		return false
	end
	rec.phase = "waiting-match"
	MOVE = Vector3.zero
	local crs = waitMatch(s.solo, ring)
	if not crs then
		handsOff()
		if farm.farmOn == false then
			rec.status = "farm-off"
		else
			rec.status = "no-match"
			note("match never started")
		end
		return false
	end
	rec.phase = "fight"
	rec.status = "boxing" -- เดิมช่องนี้ค้างค่าจากเฟสก่อน (เห็น status=farm-off ทั้งที่กำลังชก)
	local myKD0 = crs.Knockdowns.Value
	local oppStats0 = oppStatsOf(crs)
	local oppKD0 = (oppStats0 and oppStats0.Knockdowns.Value) or 0
	note(string.format("match on, kd base me=%d opp=%d", myKD0, oppKD0))
	local matchAt = os.clock()
	-- กติกาของแมทนี้ snapshots ไว้ตอนเริ่ม (ค่าในเมนูเปลี่ยนกลางแมทก็ไม่ปนกัน) แล้วเขียนลงบรรทัด MATCH
	local cfgTag = cfgText(s)
	rec.runSec, rec.elapsed = 0, mmss(0)

	-- เก็บว่าจบแมทจริงไว้ในตัวแปรของรอบนี้ เพราะ rec.status ลากค่าค้างมาจากแมทก่อนได้
	local ended = false
	-- แยกเวลาเป็น 2 เฟสไว้ดูว่าแมทไปหนักตรงไหน: ตอนรออีกฝ่ายทำ knockdown ครบ (ease) กับตอนปิดแมท (close)
	local phaseTime = { ease = 0, close = 0 }
	-- นับหมัดที่ยิงตอนอีกฝ่ายน็อค (v1.33) ไว้ตรวจว่ากลไกที่แก้ทำงานจริง ไม่ใช่แค่ดวง
	local stunFire = 0
	-- นับหมัดที่ยิงตอนที่อีกฝ่ายกำลังเหวี่ยงอยู่ (v1.35) = กลไก "แลกหมัด" ทำงานจริงแค่ไหน
	local tradeFire = 0
	-- v1.36 นับรอบที่เขาเหวี่ยง vs รอบที่เกมบอกว่าลูกนั้นหนัก ไว้ proving ว่า gate reads ค่าจริง ไม่ใช่ 0 เงียบ
	local threatSeen, threatHvy = 0, 0
	-- v1.37 ลงสนามใหม่ 3 กลไก ต้องนับแยกกันว่าทำงานจริงแค่ไหน (ต่อแมท ดูในบรรทัด MATCH)
	-- pdTry = dash ในหน้าต่างหลบที่เกมเขียนเอง / pdOk = ผ่าน PD_JUDGE แล้วเลือด+พลังการ์ดไม่ลด
	-- pdFire = หมัดที่ยิงตอนเพิ่งหลบเนียน (สวนทันที) / cut = ครั้งที่ถูกเกต "ตีไม่ถึง" กันไว้
	-- fop = หมัดหลอกที่ลูกเปิดชุด / fWin = ในจำนวนนั้นที่เกมยังมี TimeForFeint เปิดอยู่
	local pdTry, pdOk, pdFire, cutN, fopN, fWinN = 0, 0, 0, 0, 0, 0
	-- v1.41 ตัวนับของ 3 ฟีเจอร์ใหม่ ต้องอยู่นอก pcall เพื่อให้ snapshot ท้ายแมทอ่านค่าได้
	local pdHvyN = 0
	local guardLightsN, wasGuarding, lastShotHeavy, gbN = 0, false, false, 0
	-- v1.51 ตัววัดใหม่: nrN = กดชกแล้วเกมไม่รับ, nrF = กดทั้งหมด, STALLM = เวลาไม่ได้ชกแยกสาเหตุสะสมทั้งแมท (ไม่รีเซ็ตทุก 8 วิเหมือน STALL)
	local nrN, nrF = 0, 0
	local STALLM = { far = 0, short = 0, rest = 0, stam = 0, turtle = 0, threat = 0, guard = 0, busy = 0, gap = 0, punch = 0 }
	-- v1.52 FARS = แยกก้อน far ออกเป็น 4 สาเหตุ (นับด้วย STALLM ตัวเดียวกัน จึงรวมได้ == far เสมอ)
	-- back = เรากำลังถอยพักตามเจตนา, lock = เกมห้ามเดิน (CanWalk/Cutscene), swing = เรายิงค้างอยู่, walk = เดินเข้าแต่ยังไม่ถึง
	local FARS = { back = 0, lock = 0, swing = 0, walk = 0 }
	-- v1.43 ตัวนับ tip ใหม่: ult ตอนการ์ดเขาพัง / ค่า adrenaline+หลอด PD ตอนหน้าต่างหลบเปิด (เฉลี่ยท้ายแมท)
	local ultBreakN = 0
	local adrSum, adrN = 0, 0
	local pdmSum, pdmN, pdmLastAt = 0, 0, 0
	-- v1.45 นับหมัดหนักที่เราเองยิงออก (ของเดิมช่อง hvy = หมัดหนักที่เขาเหวี่ยงมา หาสาเหตุแพ้แลกหมัดไม่ได้ถ้าไม่มีเลขนี้)
	local myHvyN = 0
	-- pdb = สิทธิ์สวนหลังหลบเกิดแล้วแต่ยิงไม่ออก นับว่าเกตไหนกิน (นับหน้าต่างละครั้ง)
	-- สาเหตุที่ต้องมี: จอ GARNT วัดสด pd=1/1 แต่ fire=0 = หลบรอดแล้วหมัดไม่ได้ออกจากมือ
	local pdBlock, pdLogged = {}, false
	-- สถานะรอตัดสินว่า dash ลูกเมื่อกี้หลบพ้นไหม (จำค่าตอนยิงไว้เทียบกับตอนหมัดเขาคลี่คลาย)
	local pdPend
	-- v1.47 ตัวนับ 3 หลอดต่อแมท (ไม่เก็บลง rec): ต่ำสุด% / ยิงตอนหลอดอีกฝ่ายต่ำ / หมัดนั้นลง
	local ogMin, ogF, ogL = -1, 0, 0
	local opdMin, opdF, opdL = -1, 0, 0
	local ostMin, ostF, ostL = -1, 0, 0
	local lastShotG, lastShotP, lastShotS = false, false, false
	-- v1.48 ตัวนับแยกชนิดหมัด + หน้าต่างลงโทษ dash (ตัวเลขพวกนี้อยู่ใน MATCH เท่านั้น ไม่เขียนลง rec)
	local m1T, m2T, fnT, m1L, m2L, fnL = 0, 0, 0, 0, 0, 0
	local pmT, pmL = 0, 0
	local dpSeen, dpF, dpL = 0, 0, 0
	local lastShotKind, lastShotPM, lastShotDP = nil, false, false
	local mixRing, mixHead, mixHeavyN, mixFeintN = {}, 0, 0, 0
	local lastHeavyAt = -99
	local function mixPush(kind)
		mixHead = mixHead % MIX_WINDOW + 1
		local old = mixRing[mixHead]
		if old == "m2" then
			mixHeavyN = mixHeavyN - 1
		elseif old == "fn" then
			mixHeavyN = mixHeavyN - 1
			mixFeintN = mixFeintN - 1
		end
		mixRing[mixHead] = kind
		if kind == "m2" then
			mixHeavyN = mixHeavyN + 1
		elseif kind == "fn" then
			mixHeavyN = mixHeavyN + 1
			mixFeintN = mixFeintN + 1
		end
	end
	local ok, err = pcall(function()
		-- v1.40 ตัวแปรสำหรับลดงานต่อ tick (ลูปล่างวนทุก LOOP_WAIT = 0.02 วิ = 50 รอบ/วินาที)
		-- now ถูกดันออกมาอยู่นอก loop เพราะ srvNow memo กับค่านี้ (ใน loop เป็น assignment ไม่ใช่ local ใหม่)
		local now = 0
		-- memo เวลาเซิร์ฟเวอร์: ของเดิมเรียก workspace:GetServerTimeNow() สูงสุด 2 ครั้งต่อรอบ
		local srvFor, srvVal = -1, 0
		local function srvNow()
			if srvFor ~= now then
				srvFor = now
				srvVal = workspace:GetServerTimeNow()
			end
			return srvVal
		end
		-- จำค่าล่าสุดไว้เขียนเฉพาะตอนที่เปลี่ยน (ของเดิมทำของเดิมทุก tick ดู comment ที่จุดใช้)
		local lastMyKd, lastOppKd = -1, -1
		local lastSnapT, lastSnapL, lastSnapP = -1, -1, -1
		local lastFire = 0
		local lastDash = 0
		local lastUlt = 0
		local ultRetryAt = 0
		local lastFeint = 0
		local oppDashPrev, oppDashArmed = false, -99
		local releaseAt = 0
		local dodgeVec
		local dodgeUntil = 0
		local side = 1
		local pending
		local guardUntil = 0
		-- จังหวะแบบคน: ระยะห่างหมัดลูกถัดไป (ไม่เสมอ) + นับชุดหมัดแล้วพัก + สถานะ \"หมัดเขากำลังจะมา\"
		local nextGap = s.gap
		local volley, volleyMax = 0, volleySize(100)
		local restUntil = 0
		local pace = 1 -- ตัวคูณเวลาพัก ปรับเองทุก RATE_WIN วิให้ความถี่เข้าค่าที่ตั้ง
		-- จับเวลาว่าแต่ละช่วงหายไปกับการหยุดอะไร (far = ยังไม่เข้าระยะ, short = เขาถอยจนหมัดจะไม่ถึง,
		-- rest = พักเป็นชุด/ถอยพัก, stam = พลังต่ำกว่าเกณฑ์, threat/turtle/guard = กำลังกันหรือเพิ่งโดน,
		-- busy = animation หมัดยังไม่จบ, gap = รอจังหวะลูกถัดไป, punch = ชกอยู่) ดูค่าได้ที่ _G.__boxer[ชื่อเรา].stall
		local STALL = { far = 0, short = 0, rest = 0, stam = 0, turtle = 0, threat = 0, guard = 0, busy = 0, gap = 0, punch = 0 }
		local stallWhy = "punch"
		local weary, wearyAt = false, 0
		-- ตรวจจับความไวสไตล์หมัด (Thrown/วินาที) + ช่วงที่ปล่อยให้อีกฝ่ายได้ชก
		local rateAt, rateMy, rateOpp = nil, nil, nil
		local giveUntil, giveLogged = 0, false
		local lastNow
		-- จังหวะที่วัดจาก stats: หมัดเราลงล่าสุด / เราโดนลดเลือดล่าสุด / พลังอันติอีกฝ่ายรอบก่อน
		local landedAt, lastLanded, hurtAt, lastHp, lastOppEn, oppUltAt = 0, nil, 0, nil, nil, 0
		local dodgeRoll = true
		local threatLive, threatMiss, reactAt = false, false, 0
		local threatHeavy = false
		-- ความเร็วที่ระยะระหว่างสองคนเปลี่ยน (บวก = เขาถอยออก) คำนวณจาก position ล้วน
		-- เพราะ attribute ที่น่าจะใช้ได้ค้างค่าเดิมทั้งแมท (CachedDashVelocity = ค่าเดียวใน 21/21 หมัดที่วัด)
		local pDist, pClock = nil, 0
		local vSmooth = nil -- ค่าเฉลี่ยของ vRad ใช้เฉพาะ reachGateOn (lag ยาวขึ้น เลยต้องอ่านแนวโน้มไม่ใช่ tick เดี่ยว)
		-- จำหน้าต่างหลบที่เกมเปิดให้ (openAt เป็น ID ของรอบ) กัน dash ซ้ำรอบเดียวกัน + กันนับ pd สองครั้ง
		local pdKey, pdAt = 0, 0
		while alive() and farm.farmOn ~= false do
			installPatch()
			local cd, occ, _, hrp = getState()
			if cd and occ and hrp then
				local ochar, ohrp, ocd = getOpponent(cd)
				local crs = cd.CurrentRingStats.Value
				if (not ohrp) or (not crs) then
					ended = true
					rec.status = "match-ended"
					note("match ended")
					break
				end
				local myStats, oppStats = crs, oppStatsOf(crs)
				if myStats and oppStats then
					local myT = myStats.Thrown.Value
					if pending then
						if myT > pending.t or occ.Punching.Value then
							pending = nil
						elseif os.clock() - pending.at > 1.5 then
							nrN = nrN + 1
							note("throw not registered")
							pending = nil
						end
					end
					local toOpp = flat(ohrp.Position - hrp.Position)
					local dist = toOpp.Magnitude
					local myKd = myStats.Knockdowns.Value - myKD0
					local oppKd = oppStats.Knockdowns.Value - oppKD0
					-- Knockdowns counts knockdowns inflicted. Nobody stands still and nobody retreats: both
					-- sides keep throwing gloves until the game ends the match. "easing" changes the gloves
					-- and the rhythm only, never the fighting:
					--   designated loser  -> light + slow once it has inflicted loserKd (stops scoring)
					--   designated winner -> light + slow only while the loser has not reached loserKd yet,
					--     so it never leads the scoreline before the quota is met. After that it swings heavy
					--     again to close the match out at 3-loserKd.
					-- Match 1 ended 3-1 and match 3 ended 2-3 (loser won) because the winner was still easing
					-- at a level score; both sides going light at 2-2 stalled the finish and the loser's light
					-- gloves kept landing. Only the loser holds back once the quota is met.
					-- โหมดนัว: 150 วิแรกทั้งคู่วิ่งเบา (ไม่มีใครปิดแมท) พอเกินแล้วใส่หมด
					local holdBack = s.fast and (os.clock() - matchAt < MIN_MATCH)
					local easeMul = 0
					if s.fast then
						easeMul = if holdBack then s.ease else 0
					elseif iWin then
						if oppKd < s.loserKd then
							easeMul = s.ease
						end
					elseif pick and myKd >= s.loserKd then
						easeMul = EASE_DONE
					end
					local easing = easeMul > 0
					-- v1.40: ของเดิม string.format ทุกรอบ (50 ครั้ง/วินาที) ทั้งที่สกอร์เปลี่ยนหลักครั้งต่อนาที
					if myKd ~= lastMyKd or oppKd ~= lastOppKd then
						lastMyKd, lastOppKd = myKd, oppKd
						rec.score = string.format("%d-%d", myKd, oppKd)
					end
					rec.mode = if easing then "light" else "heavy"
					now = os.clock()
					local myT2, oppT2 = myStats.Thrown.Value, oppStats.Thrown.Value
					if (not rateAt) or now - rateAt >= RATE_WIN then
						if rateAt then
							local dt = math.max(0.5, now - rateAt)
							local myRate = (myT2 - rateMy) / dt
							local oppRate = (oppT2 - rateOpp) / dt
							rec.myRate = string.format("%.1f", myRate)
							rec.oppRate = string.format("%.1f", oppRate)
							-- ปิดจังหวพที่ความถี่เฉลี่ยที่ตั้งไว้ (โหมดนัวกับตอนปิดแมทไม่ใช้ เพราะอยากจบไว)
							if s.human and (not s.fast) then
								pace = paceStep(pace, s.rate, myRate)
								rec.pace = string.format("%.2f", pace)
							end
							-- รายงานว่า 8 วิที่ผ่านมาเวลาหายไปกับการหยุดอะไร (เรียงจากมากไปน้อย)
							local tot = 0.5
							for _, v in pairs(STALL) do
								tot = tot + v
							end
							local why = {}
							for k, v in pairs(STALL) do
								if v > 0.3 then
									why[#why + 1] = { k = k, v = v }
								end
							end
							table.sort(why, function(a, b)
								return a.v > b.v
							end)
							local parts = {}
							for _, it in ipairs(why) do
								parts[#parts + 1] = string.format("%s %.0f%%", it.k, it.v / tot * 100)
							end
							rec.stall = table.concat(parts, " ")
							-- v1.52 สplit ของ far แบบสด ๆ (ไม่ต้องรอจบแมท) ใช้ยืนยันว่า FARS ถูกบวกจริง
							local fTot = FARS.back + FARS.lock + FARS.swing + FARS.walk
							rec.frs = fTot > 0 and string.format("w%.0f s%.0f l%.0f b%.0f",
								100 * FARS.walk / fTot, 100 * FARS.swing / fTot,
								100 * FARS.lock / fTot, 100 * FARS.back / fTot) or "-"
							-- ให้เมนู/Status เห็นกลไกใหม่เป็นตัวเลขสด ไม่ใช่ต้องไปอ่านไฟล์ stats
							rec.pd = string.format("%d/%d", pdTry, pdOk)
							rec.pdFire = pdFire
							rec.pdHvy = pdHvyN
							rec.cut = cutN
							rec.fop = string.format("%d/%d", fopN, fWinN)
							-- v1.43 ตัวเลข tip ใหม่ให้เมนู/Status (ค่าเฉลี่ย 0-1 เก็บเศษไว้ คูณ 100 ตอนเขียนบรรทัด MATCH)
							rec.ultBreak = ultBreakN
							rec.adr = adrN > 0 and (adrSum / adrN) or 0
							rec.pdm = pdmN > 0 and (pdmSum / pdmN) or 0
							for k in pairs(STALL) do
								STALL[k] = 0
							end
							rec.thrown, rec.landed, rec.pw = myStats.Thrown.Value, myStats.Landed.Value, myStats.PowerLanded.Value
							rec.oppThrown, rec.oppLanded = oppStats.Thrown.Value, oppStats.Landed.Value
							rec.style = styleName(pl.Name)
							rec.oppStyle = styleName(ochar.Name)
							rec.opp = ochar.Name -- ในเซิฟ public คู่ชกเปลี่ยนทุกแมท เลยเก็บชื่อไว้ด้วย
							-- ต้อง myRate >= 1.0 ก่อน: ถ้าเราเองก็ชกช้าๆ (0.5/s) ตัวเลขที่ต่างกันคือเสียงรบกวนของหน้าต่างสั้น ไม่ใช่ล็อกอีกฝ่าย
							if (not s.solo) and myRate >= 1.0 and oppRate < myRate * GIVE_FRAC then
								giveUntil = now + GIVE
								if not giveLogged then
									giveLogged = true
									note(string.format(
										"%s %s/s vs %s %s/s -> เปิดช่องให้อีกฝ่าย %ss",
										tostring(rec.style), tostring(rec.myRate),
										tostring(rec.oppStyle), tostring(rec.oppRate), tostring(GIVE)
									))
								end
							else
								giveLogged = false
							end
						end
						rateAt, rateMy, rateOpp = now, myT2, oppT2
					end
					-- ช่วงเปิดช่อง: สไตล์ไวๆ ต้องไม่ล็อกอีกตัวจนไม่ได้เหวี่ยงหมัด (จบแมทแล้วเขาไม่ได้ของรางวัล)
					local giving = now < giveUntil
					-- จับเวลาแมทนี้สดๆ ไว้โชว์ในเมนู (เขียนเฉพาะตอนที่เลขวินาทีเปลี่ยน)
					local runSec = math.floor(now - matchAt)
					if runSec ~= rec.runSec then
						rec.runSec = runSec
						rec.elapsed = mmss(runSec)
					end
					local rushAll = s.fast and (not holdBack)
					-- โหมดล็อกผู้ชนะ: ถ้าเราคือฝ่ายที่ต้องแพ้ และเราชนะเขาอยู่ (knockdown เกือบครบ 3)
					-- ให้หยุดทั้งชกทั้งกัน ยืนให้เขาปิดแมทแทน ไม่งั้นผู้ชนะที่ตั้งไว้แพ้จริง (วัดเคยได้ 2-3)
					local bail = s.lock and pick and (not iWin) and myKd >= ROUNDS_TO_WIN - 1
					-- passive = ช่วงที่สคริปต์ไม่ชก ไม่กัน ไม่หลบ (เปิดช่องให้อีกฝ่าย หรือแกล้งแพ้)
					local passive = giving or bail
					if lastNow then
						local spent = now - lastNow
						STALL[stallWhy] = (STALL[stallWhy] or 0) + spent
						STALLM[stallWhy] = (STALLM[stallWhy] or 0) + spent
						-- v1.52 แตกก้อน far (stallWhy ของ tick ก่อน = ค่าเดียวกับที่ STALLM เพิ่งบวกไป)
						if stallWhy == "far" then
							local fsub = "walk"
							if weary then
								fsub = "back"
							elseif (not cd.CanWalk.Value) or cd.Cutscene.Value then
								fsub = "lock"
							elseif occ.Punching.Value then
								fsub = "swing"
							end
							FARS[fsub] = FARS[fsub] + spent
						end
						if easing then
							phaseTime.ease += spent
						else
							-- เดิมเป็น `elseif iWin` ทำให้โหมด solo close = 0s เสมอ (pick เป็น false เมื่อ solo
							-- ดูบรรทัด 810) ทั้งที่ครึ่งหลังของแมทคือช่วงปิดจริง -> นับทุกเวลาที่ไม่ ease
							phaseTime.close += spent
						end
					end
					lastNow = now
					local lnd, pw = myStats.Landed.Value, myStats.PowerLanded.Value
					if lastLanded and lnd > lastLanded then
						landedAt = now
						-- v1.41: หมัดลงตอนเขายกการ์ด = นับลดการ์ด 1 ลูก (นับเฉพาะ tick ที่หมัดลงจริง)
						-- ตัวเลขนี้เป็นค่าประมาณ: เกมบอกแค่ยอดหมัดลงสะสม ไม่บอกว่าเป็นเบาหรือหนัก
						-- จึงดูชนิดของหมัดที่เพิ่งยิงล่าสุด (lastShotHeavy) แทน
						if s.guardBreakOn and wasGuarding and (not lastShotHeavy) then
							guardLightsN = guardLightsN + 1
						end
						-- v1.47 นับหมัดที่ยิงตอนหลอดอีกฝ่ายต่ำว่าลงจริงไหม (ประมาณเหมือน guardLightsN เพราะหมัดบิน ~0.15 วิ)
						if lastShotG then
							ogL = ogL + 1
						end
						if lastShotP then
							opdL = opdL + 1
						end
						if lastShotS then
							ostL = ostL + 1
						end
						-- v1.47 fix: ล้าง flagหลังกดนับแล้ว ไม่งั้นลูกที่ยิงก่อนหน้า (flag ยังค้าง true)
						-- นับซ้ำได้ทุกรอบที่ Landed ขยับ = ogL > ogF เทียบ A/B แล้วตัวเลขหลอก
						-- v1.48 เกมบอกแค่ยอดหมัดลงสะสม ไม่บอกชนิด ลูกที่ลงจึงนับให้ชนิดของหมัดที่เพิ่งยิงล่าสุด
						local gained = math.min(1, lnd - lastLanded)
						if lastShotKind then
							if lastShotKind == "m1" then
								m1L = m1L + gained
							elseif lastShotKind == "m2" then
								m2L = m2L + gained
							else
								fnL = fnL + gained
							end
						end
						if lastShotPM then
							pmL = pmL + gained
						end
						if lastShotDP then
							dpL = dpL + gained
						end
						lastShotG, lastShotP, lastShotS = false, false, false
						lastShotKind, lastShotPM, lastShotDP = nil, false, false
						-- v1.51 (chainOn): หมัดเพิ่งลง = ย่อเวลารอลูกถัดทันที ของเดิมรู้ช้าไปหนึ่งลูก (วัดจริง 0.42 วิ)
						-- ย่ออย่างเดียว (math.min) ไม่ยืดเวลาเดิม ไม่แตะสูตรตั้ง nextGap ตอนยิง และไม่แตะช่วง ease
						if s.chainOn and (not easing) then
							local cg = math.min(s.gap, WIN_GAP)
							-- ลูกที่เพิ่งยิงเป็นหมัดหนัก ต้องเว้นพ้นช่วงกดค้าง ไม่งั้นเกมตัดเป็นหมัดเบา (บั๊ก v1.10/v1.15)
							if lastShotHeavy then
								cg = math.max(cg, HEAVY_HOLD * 2)
							end
							if s.human then
								cg = cg * (0.7 + math.random() * 1.1)
							end
							nextGap = math.min(nextGap, cg)
						end
					end
					lastLanded = lnd
					-- v1.35: ตัวนับ T/L/P ต้องสดตอนจบแมท ของเดิมอัปเดตแค่ทุก 8 วินาที หางแมทจึงหายไป
					-- สูงสุด 8 วิ ซึ่งตรงกับช่วงปิดแมทที่ชกหนักที่สุด = P ต่ำกว่าจริงทุกแถว (KD/100หนักเพี้ยน)
					-- v1.40 คงความสดไว้แต่เขียน rec. เฉพาะตอนที่ตัวเลขขยับจริง (หมัดลงราว 1-3 ลูก/วินาที
					-- ไม่ใช่ 50 ครั้ง/วินาทีแบบของเดิม) ตัวเลขที่ลงไฟล์/ขึ้นจอจึงเหมือนเดิมทุกแถว
					if myT ~= lastSnapT or lnd ~= lastSnapL or pw ~= lastSnapP then
						lastSnapT, lastSnapL, lastSnapP = myT, lnd, pw
						rec.thrown, rec.landed, rec.pw = myT, lnd, pw
					end
					if lastHp and cd.Health.Value < lastHp then
						hurtAt = now
					end
					lastHp = cd.Health.Value
					local oppEn = ocd and ocd.UltimateEnergy.Value
					if oppEn then
						-- อันติ = พลังอีกฝ่ายหายทีละหลักสิบ ใช้แทน attribute ที่ไม่มีจริงบนตัวละคร
						if lastOppEn and oppEn < lastOppEn - 40 then
							oppUltAt = now
						end
						lastOppEn = oppEn
					end
					local ultIn = now - oppUltAt < ULT_BLOCK_DASH
					local chaining = now - landedAt <= CHAIN_KEEP
					local tired = (not ultIn) and ocd ~= nil and ocd.Stamina.Value <= STAM_EMPTY
					-- พลังต่ำกว่านี้หยุดชก: ต้องเหลือพอกด dash หลบเสมอ (dash ขอพลังขั้นต่ำ 25)
					-- วัดจริง: คนชกตอนพลังเฉลี่ย 51 แล้วหยุดเป็นช่วง ของเดิมชกตอนเฉลี่ย 75 ไม่เคยใช้พลังเลย
					local lowStam = cd.Stamina.Value < STAM_BACK
					-- เดินเข้าเดินออกแบบคนชกจริง: รัวหมัดจนพลังเราเกือบหมดแล้วถอยให้พ้นระยะ
					-- เกมเริ่มฟื้นพลังตอนหยุดชก (หมัดที่โดนบล็อกยังรีเซ็ตการฟื้น) ฟื้นพอแล้วค่อยเดินกลับ
					-- โหมดนัวข้ามไป เพราะเป้าหมายโหมดนั้นคือปิดแมทให้ไวที่สุด
					-- v1.52 wMin/backStop = เกณฑ์พักของจริงในแมทนี้ ปิดสวิตช์ = ค่าคงที่เดิมเป๊ะ
					local wMin = if s.wearyNear then WEARY_NEAR_MIN else WEARY_MIN
					local backStop = if s.wearyNear then s.range + WEARY_NEAR_STOP else BACK_DIST
					if s.retreat and (not rushAll) and (not weary) and lowStam and now - hurtAt <= HIT_KEEP then
						weary, wearyAt = true, now
						note(string.format("stamina %.0f, backing off to recover", cd.Stamina.Value))
					elseif weary and now - wearyAt >= wMin and (cd.Stamina.Value >= STAM_READY or now - wearyAt >= WEARY_MAX) then
						weary = false
					end
					-- คนโดนรัวให้ยกการ์ดค้าง (แล้วสวนตอนอีกฝ่ายหมดพลัง) ไม่ต้องสลับไปมาทุก tick
					-- solo ใช้ค่าเดียวกับโหมดนัว: วัด stall ในเซิร์ฟจริง (23:32 จอ BURNING) turtle 29-42%
					-- + threat 20-32% = ครึ่งหนึ่งของเวลาแมทหายไปกับการไม่ชก ทั้งที่คนจริงค้างการ์ด 1-3%
					-- v1.41 เปิด noTurtleOn = ไม่ค้างการ์ดหลังโดนหมัด (การกันยังทำงานผ่าน threat เหมือนเดิม)
					local turtle = (not s.noTurtleOn) and (now - hurtAt <= (if (rushAll or s.solo) then TURTLE_RUSH else HIT_KEEP)) and (not tired)
					local me = hrp.Parent
					-- อีกฝ่ายกำลังเหวี่ยงหมัด = อ่านจาก attribute ที่เกมตั้งบนตัวละครเขา (ไม่ใช่ค่าใน Occupied ของเรา)
					-- วัดสด v1.36: ค่านี้เป็น timestamp ไม่ใช่ bool และจะหายภายใน ~0.6 วิหลังหมัดออก
					-- จำนวน tick ที่มันมีอยู่ = จำนวน tick ที่ Modules.Combat.CounterWindow.IsOpen(ochar) เปิด (76/76)
					-- จึงเท่ากับ "หน้าต่างสวนที่เกมอนุญาต" ไม่ใช่ค่าที่เราแต่งเอง
					local swing = (ochar and ochar:GetAttribute("Punching")) ~= nil
					-- หมัดที่เขากำลังจะถึงเรา: เกมเขียน LocalPendingHitUntil บนตัวเรา (เวลาฐานเซิร์ฟเวอร์)
					local incoming = false
					local hitUntil = me:GetAttribute("LocalPendingHitUntil")
					if type(hitUntil) == "number" then
						local lead = hitUntil - srvNow()
						incoming = lead > 0 and lead <= HIT_LEAD
					end
					-- นับเฉพาะ \"ลูกใหม่\": คนreact ตอนเห็นหมัดออก ไม่ใช่รู้ล่วงหน้าทุก tick
					-- และสุ่มหลุด (threatMiss) ให้ Defended / perfect dodge ไม่เต็ม 100% แบบ bot
					local rawThreat = swing or incoming
					if rawThreat and not threatLive then
						threatLive = true
						reactAt = now + (if s.human then REACT_MIN + math.random() * (REACT_MAX - REACT_MIN) else 0)
						threatMiss = (s.human and math.random() < MISS_CHANCE) or false
						-- สุ่มว่าจะหลบหมัดลูกนี้ เบา 75% หนัก 50%
						-- v1.37 เปลี่ยนจาก LocalIsHeavy เป็น IsHeavy: วัดสด 369 ตัวอย่าง (v1.36) + 21 หมัด (v1.37)
						-- LocalIsHeavy ไม่โผล่เลยแม้แต่ครั้งเดียว = เกตเก่าตายสนิท ส่วน IsHeavy มีค่าจริง
						-- ค่า hvy ใน MATCH จะเริ่มไม่ใช่ 0 ตั้งแต่แถวแรกหลังเปลี่ยน = หลักฐานว่าอ่านค่าจริง
						local oppHeavy = (ochar and ochar:GetAttribute("IsHeavy")) == true
						dodgeRoll = math.random() < (if oppHeavy then DODGE_HEAVY else DODGE_LIGHT)
						-- จำไว้ว่าลูกที่เขาเหวี่ยงหนักไหม (ใช้ตัดสินใจแลก/ยั้งหมัด)
						threatHeavy = oppHeavy
						threatSeen += 1
						if threatHeavy then threatHvy += 1 end
					elseif not rawThreat then
						threatLive = false
					end
					-- อีกฝ่ายน็อค = เหวี่ยงไม่ได้ หน้าต่างนี้หมัดเราลง 85.7% (n=42) เทียบฐาน 50.3% จาก probe
					-- เกมเองก็รองรับเคสนี้ (CombatShared มี GetPunchInfo("FinishAnimationOnOpponentKnockdown"))
					-- จึงไม่ถือเป็นการหลุดกรอบ: ยังใช้ tryPunch:Fire ลูกเดียวกับที่เมาส์กด
					-- ต้องอ่านจาก CharacterData: โฟลเดอร์ Occupied ของผู้เล่นอื่นไม่ replicate มา client เลย
					-- วัดสด 7 วิ 113 ตัวอย่างตอนชกจริง = CharacterData.Stunned เป็น true 55 ครั้ง, Occupied.Stunned 0 ครั้ง
					local oppStunned = (ocd and ocd.Stunned.Value) == true
					-- v1.43 tip: เกมเขียน BlockBroken=true ไว้บนตัวคนที่การ์ดเพิ่งพัง (เห็นจาก client อื่นได้จริง
					-- TutorialHandler ของเกมรอ GetAttributeChangedSignal ของคู่ต่อสู้) ใช้เป็นจังหวะกด ult ที่คลิปแนะนำ
					local oppBlockBroken = (ochar and ochar:GetAttribute("BlockBroken")) == true
					local oppGuarding = (ocd and ocd.Blocking.Value) == true
					-- v1.47 อ่านหลอดการ์ด/PD/พลัง เฉพาะเมื่อเปิดสวิตช์ (ปิดทั้ง 3 = ไม่แตะหลอดเลย)
					local guardLow, oppNoPd, myNoPd, oppNoDash = nil, nil, nil, nil
					local dpPunish = false
					if s.guardMeterOn or s.pdMeterOn or s.stamMeterOn or s.dashPunishOn then
						local ov = ocd and cdVals(ocd)
						if s.guardMeterOn and ov and ov.be and ov.mbe and ov.mbe.Value > 0 then
							local pct = math.min(100, 100 * ov.be.Value / ov.mbe.Value)
							guardLow = pct <= GUARD_LOW * 100
							local p = math.floor(pct + 0.5)
							if ogMin < 0 or p < ogMin then
								ogMin = p
							end
						end
						if s.pdMeterOn then
							if ov and ov.pd then
								oppNoPd = ov.pd.Value < PD_MIN
								local pv = math.floor(ov.pd.Value + 0.5)
								if opdMin < 0 or pv < opdMin then
									opdMin = pv
								end
							end
							local mv = cdVals(cd)
							if mv and mv.pd then
								myNoPd = mv.pd.Value < PD_MIN
							end
						end
						-- v1.47 fix (D5): เกมวัดพลังสำหรับ dash เป็นค่าสัมบูรณ์ (วัดสด = ขอ >= 25 จากหลอด 100)
						-- ยังไม่พิสูจน์ว่าเกมคิดเป็น % ไหมตอน MaxStamina != 100 จึงใช้ค่าสัมบูรณ์ตัดสิน
						-- ostMin ยังแสดงเป็น % ของหลอดเต็มไว้เปรียบเทียบอย่างเดียว
						if s.stamMeterOn and ov and ov.sta then
							oppNoDash = ov.sta.Value < DASH_STAM
							local sv = ov.sta.Value
							if ov.msta and ov.msta.Value > 0 then
								sv = math.min(100, 100 * ov.sta.Value / ov.msta.Value)
							end
							sv = math.floor(sv + 0.5)
							if ostMin < 0 or sv < ostMin then
								ostMin = sv
							end
						end
						-- v1.48 หน้าต่างลงโทษ dash ของอีกฝ่าย: เกมเขียน DashClearTime ล่วงหน้า (วัดสด = +0.07..+0.32 วิ
						-- ก่อน dash จบ) และค่านั้นค้างอยู่หลัง dash จบแล้ว จึงต้อง arm ด้วย Dashing ที่เห็นสดเท่านั้น
						-- เวลาเทียบกับ DashClearTime ต้องเป็น GetServerTimeNow เท่านั้น (tick()/os.clock() คนละนาฬิกา)
						if s.dashPunishOn and ov and ov.dash then
							local dashing = ov.dash.Value == true
							if dashing then
								if not oppDashPrev then
									dpSeen = dpSeen + 1
								end
								oppDashArmed = now
							end
							oppDashPrev = dashing
							local dct = ochar and ochar:GetAttribute("DashClearTime")
							if type(dct) == "number" and now - oppDashArmed <= DASH_SEEN_ARM then
								local sn = workspace:GetServerTimeNow()
								dpPunish = sn >= dct - DASH_FIRE_LEAD and sn <= dct + DASH_FIRE_TAIL
							end
						end
					end
					-- ตอนอีกฝ่ายหมดพลังเขาชกไม่ได้ ไม่ต้องรอหลบ (tired รวมไว้ที่นี่ = ได้สวนทันที)
					local threat = threatLive and (not threatMiss) and now >= reactAt and (not tired)
						and (not oppStunned)
					-- v1.35: เลิกยั้งหมัดทุกครั้งที่เขาเหวี่ยง เหลือยั้งเฉพาะหมัดหนักตอนที่เราเลือดต่ำ
					-- เหตุจาก probe เก่า (417 หน้าต่าง fight, แยกชั้นตามความถี่หมัดของเขา): ยั้ง >25% ของหน้าต่าง
					-- -> หมัดเราลง 25.5% โดน 1.09 ครั้ง/วิ / ไม่ยั้ง -> ลง 38.4% โดน 0.98 ครั้ง/วิ (ฝั่งเขาเหวี่ยงน้อย
					-- 41.3/0.59 เทียบ 52.5/0.47) = การหยุดชกไม่ได้ช่วยรับหมัดจริง แต่ทำ output หายไป ~1/3
					-- การแลกหมัดอยู่ในกรอบเกม: คนเล่นกดชกสวนตอนอีกฝ่ายเหวี่ยง (มี CounterWindow รองรับ)
					local yank = threat and threatHeavy
						and (100 * cd.Health.Value / math.max(1, cd.MaxHealth.Value) < TRADE_HP)
					-- ทิศ + หน้าต่างที่เกมขอสำหรับ "หลบเนียน": เขียนไว้บนตัวเราเองตอนหมัดอีกฝ่ายกำลังจะถึง
					-- เวลาหน้าต่างนี้เป็น os.clock ล้วน (วัดสด 40 วิ 7 หน้าต่าง: กว้าง 0.121-0.143 วิ, เกมเขียนล่วงหน้า ~0.2-0.5 วิ)
					local openAt = me:GetAttribute("IncomingDodgeOpens")
					local closeAt = me:GetAttribute("IncomingDodgeCloses")
					local need = me:GetAttribute("NeededDirection")
					local dodgeWorld
					if need == "Right" then
						dodgeWorld = hrp.CFrame.RightVector
					elseif need == "Left" then
						dodgeWorld = -hrp.CFrame.RightVector
					elseif need == "Forward" then
						dodgeWorld = hrp.CFrame.LookVector
					elseif need == "Backward" then
						dodgeWorld = -hrp.CFrame.LookVector
					end
					-- ต้องเช็คหน้าต่างด้วย เพราะเกมไม่ลบ NeededDirection หลังหมัดจบ ค่าเก่าจะค้างอยู่
					local inWindow = (type(openAt) == "number") and (type(closeAt) == "number")
						and now > openAt - DASH_LEAD and now < closeAt
					-- ท่าบางสไตล์ปิด perfect dodge ของคนโดน (Modules.Combat: หลังโหลดท่าเขียน NoPerfectDodge
					-- หรือ NotDodgeable=true) หลบตอนนั้นไม่ได้โบนัส เสียพลัง 19 ฟรี
					-- วัดสด 40 วิ 21 หมัด: ไม่พบสองค่านี้เลย (0/21) = เกตนี้ยังไม่มีผลกับคู่ชกทั่วไป
					local pdImmune = (ochar and (ochar:GetAttribute("NoPerfectDodge")
						or ochar:GetAttribute("NotDodgeable"))) == true
					-- รอบที่ "ควรทุ่มหลบ" จริง = หน้าต่างเกมเปิด + ทิศพร้อม + ยังไม่เคย dash รอบนี้
					-- ใช้ openAt เป็นรหัสรอบ เพราะแต่ละหมัดได้ค่าไม่ซ้ำ กัน dash ลูกเดียวนับหลายครั้ง
					local pdOpen = inWindow and (not pdImmune) and dodgeWorld ~= nil and (openAt ~= pdKey)
					-- ความเร็วที่ระยะระหว่างสองคนเปลี่ยน: บวก = เขาถอยออก, ลบ = เขาเดิน/แดชเข้ามา
					-- วัด 21 หมัด ได้ตั้งแต่ -32.7 ถึง +1.5 studs/วิ = มี dash เข้า-ออกจริง ไม่ใช่แค่เดิน
					local vRad = 0
					local loopDt = if pClock > 0 then now - pClock else 0
					if pDist and loopDt > 0.001 then
						local raw = (dist - pDist) / loopDt
						-- เกตใหม่คูณค่านี้กับ lag ที่ยาวขึ้น noise จาก loop สั้น ๆ จึงถูกทำให้เรียบก่อนใช้
						vRad = if (s.reachGateOn and vSmooth) then vSmooth * 0.6 + raw * 0.4 else raw
						if s.reachGateOn then
							vSmooth = vRad
						end
					end
					pDist, pClock = dist, now
					-- เกต "ตีไม่ถึงแน่ๆ": ระยะตอนนี้ + ระยะที่เขาจะถอยต่อระหว่างหมัดเดินทาง ยังไกลกว่าขอบที่เกมรับได้
					-- ข้ามตอนเขา stun เพราะตอนนั้นเขาถอยเองไม่ได้ (ระยะที่เปลี่ยน = knockback ไม่ใช่การหนี)
					-- v1.49 (reachGateOn): lag = เวลาตั้งแต่ตัดสินใจจนหมัดลงจริง วัดจาก probe ที่ rng 5.0 ได้เฉลี่ย 0.42 วิ
					-- (n=40, max 0.93) ค่าเดิม 0.15 ต่ำกว่าจริงราว 3 เท่า ตอนเขาถอยจึงคำนวณสั้นไป = ต่อยอากาศแล้วติด endlag
					local lag = if s.reachGateOn then math.max(REACH_LAG, loopDt * 2) else FLY_TIME
					local cut = (not oppStunned) and vRad > 0 and (dist + vRad * lag) > s.range
					-- เกมไม่รับ dash ตอนกำลังชกหรือกำลัง stun และ dash กินพลังราว 19 เลยเว้นระยะไว้
					-- หน้าต่าง perfect dodge มีอายุ 0.13 วิ จึงลด cooldown จากโหมดคน (2.5) เหลือค่าปกติเฉพาะรอบนั้น
					local wantDash = s.dash and (not passive) and (not ultIn) and dodgeRoll
						and dist <= DASH_RANGE and ((inWindow and not myNoPd) or threat)
						and (not occ.Dashing.Value) and (not occ.Punching.Value) and (not occ.Stunned.Value)
						and cd.Stamina.Value >= DASH_STAM
						and now - lastDash >= (if (pdOpen or (not s.human)) then DASH_CD else DASH_HUMAN_CD)
					if wantDash then
						-- ทิศ dash มาจาก stick ที่ป้อนอยู่ตอนเกมเริ่ม dash ถ้าป้อนศูนย์จะ ณ ที่เดิมไม่พ้นหมัด
						-- เลยป้อนค้างไว้ DASH_HOLD วิ ตั้งแต่ก่อนส่งคำสั่ง
						local dir = dodgeWorld or (toOpp.Unit:Cross(Vector3.yAxis) * side)
						side = -side
						lastDash = now
						dodgeUntil = now + DASH_HOLD
						dodgeVec = stickAlong(dir)
						MOVE = dodgeVec
						sendBlock(false)
						pcall(function()
							tryDash:Fire()
						end)
						rec.dashes = rec.dashes + 1
						if inWindow and dodgeWorld then
							rec.pdodges = rec.pdodges + 1
						end
						if pdOpen then
							pdKey = openAt
							pdAt = now
							pdLogged = false
							pdTry = pdTry + 1
							-- เกมเขียน LocalPendingHitUntil (เวลาฐานเซิร์ฟเวอร์) ทับทุกลูกใหม่
							-- จำค่าเลือด+พลังการ์ดตอนนั้นไว้เทียบตอนลูกนี้คลี่คลาย = ตัดสินว่าเป็น perfect dodge ไหม
							if type(hitUntil) == "number" then
								pdPend = { deadline = hitUntil, hp = cd.Health.Value, en = cd.BlockEnergy.Value }
							end
						end
					end
					-- ตัดสินรอบที่รอไว้: เลย deadline ที่เกม predicted แล้วเลือดไม่ลด พลังการ์ดไม่ลด = ไม่โดน
					-- shortcut: ใช้เลือด/พลังการ์ดไม่ลดเป็นตัววัด รวมกรณีเขา whiff/โดนบล็อกกับ perfect dodge เข้าด้วยกัน,
					-- ถ้าต้องการแยกให้ชัดต้องหา attribute ยืนยัน (PerfectDodged/PDStunUntil วัดสด 40 วิ = ไม่โผล่เลย)
					if pdPend and srvNow() > pdPend.deadline + PD_JUDGE then
						if cd.Health.Value >= pdPend.hp and cd.BlockEnergy.Value >= pdPend.en then
							pdOk = pdOk + 1
						end
						pdPend = nil
					end
					-- หลังหลบเนียนให้สวนทันที (ผู้ใช้ขอ): เกมมี CounterWindow + คนเล่นกดชกตาม dodge จริง
					local pdStrike = pdAt > 0 and now - pdAt <= PD_STRIKE
					-- v1.43 tip: บันทึกหลอด PerfectDodgeMeter ตอนหน้าต่างหลบเปิด (หน้าต่างละครั้ง)
					-- เกมตั้งเงื่อนไข CanPerfectDodge = หลอดต้อง >= Tendonitis.MinPDMeter (30) ตัวเลขนี้ไว้ดูว่าหลอดเราปกติอยู่แค่ไหน
					if pdStrike and pdAt ~= pdmLastAt and cd:FindFirstChild("PerfectDodgeMeter") then
						pdmLastAt = pdAt
						pdmSum = pdmSum + cd.PerfectDodgeMeter.Value
						pdmN = pdmN + 1
					end
					-- v1.41: หลบเนียนแล้วสวนด้วยหมัดหนักฟรี (ปิดเป็นค่าเริ่มต้น)
					-- ต้องกัน easing ไว้ด้วย เพราะเงื่อนไข heavy ข้างล่างห้ามหมัดหนักทุกกรณีระหว่าง easing (ยกเว้น solo)
					-- ถ้าไม่กันจะพังกติกาถ่วงจังหวะช่วงแรกให้ stats ดูไม่เป็นคน
					local pdFree = s.pdHeavyOn and pdStrike and (s.solo or (not easing))
					-- v1.46: อ่าน Adrenaline เฉพาะตอน pdFree จริง (v1.43 วางไว้ก่อนเช็ค = หาชื่อทุก tick
					-- ทั้งที่ค่าเริ่มต้นปิดหมัดหนักหลังหลบ = ทำงานฟรีรอบละ 0.02 วิโดยไม่มีผลกับพฤติกรรม)
					local adren = if pdFree then cd:FindFirstChild("Adrenaline") else nil
					if pdFree and adren then
						adrSum = adrSum + adren.Value
						adrN = adrN + 1
						-- v1.43 tip: หลอด adrenaline ต่ำกว่าครึ่ง = หมัดหนักที่ลงส่วนใหญ่รักษาคืนได้
						-- (เกมลด AntiHeal ตามหลอด) ยอมสละหมัดหนักฟรีเป็นหมัดเบาเพื่อชาร์จหลอดแทน (ปิดเป็นค่าเริ่มต้น)
						if s.adrGateOn and adren.Value < ADR_MIN then
							pdFree = false
						end
					end
					if now < dodgeUntil and dodgeVec then
						MOVE = dodgeVec
					elseif cd.CanWalk.Value and not cd.Cutscene.Value and dist > 0.05 then
						if weary then
							-- ถอยเฉียงออก (เดินหลังล้วนช้ากว่าเลยโดนตามมาทัน) พอได้ระยะแล้วหยุดยืนรอพลังฟื้น
							MOVE = if dist < backStop then stickAlong((-toOpp.Unit + Vector3.yAxis:Cross(toOpp.Unit) * side).Unit) else Vector3.zero
						else
							-- Keep the pocket: step back in when pushed out of reach, hold ground inside it.
							-- v1.49: ขอบเดินเข้าผูกกับระยะที่หมัดลงจริง (s.range) ไม่ใช่ค่าคงที่ 6.0
							-- ไม่งั้นพอตั้ง rng ต่ำกว่า 6 ช่วงระหว่าง rng ถึง 6.0 = ไม่เดินเข้า แล้วก็ไม่ได้ชก ยืนเฉย
							MOVE = if dist > math.min(WALK_RANGE, s.range - WALK_MARGIN) then stickAlong(toOpp.Unit) else Vector3.zero
						end
					else
						MOVE = Vector3.zero
					end

					-- หมัดมี 3 แบบตามที่คนเล่นกดเมาส์: เบา (m1 ยัปตอดเลือด), หนัก (m2 ตัดเลือด/เจาะการ์ด),
					-- หลอก (feint = กด m1 แล้วตาม m2 ตอนยังอยู่ในหน้าต่างหลอก ของที่อีกฝ่ายเห็นเป็น yap แต่ลงเป็นหนัก)
					local free = occ.CanPunch.Value and (not occ.Stunned.Value)
					local canPunch = free and (not occ.Punching.Value)
					-- No turn-taking: waiting for the other glove to land first roughly halved how many
					-- punches connected, which is what made a round run long.
					-- ชกไวสุด (0.12 วิ) เมื่อเป็นผู้ชนะที่ตั้งไว้, กำลังไล่ chain หมัดที่ลง, หรืออีกฝ่ายหมดพลัง
					-- v1.44 เพิ่ม "อีกฝ่ายน็อค" เพราะวัดจากแมทจริง: แมทชนะมี stunP 64 แมทแพ้ 50
					-- หน้าต่างสตันคือช่วงหมัดลง 85.7% ฟรีๆ ไม่เร่งจังหวะช่วงนี้ = แพ้โอกาสปิดแมท
					-- v1.45 เร่งเหมือนกันตอนการ์ดเขาพัง (หน้าต่างที่หมัดเราไม่โดนบล็อก)
					local gapBase = if (iWin or chaining or tired or rushAll or oppStunned or oppBlockBroken
						or oppNoPd or oppNoDash or (oppGuarding and guardLow)
						or (s.dashPunishOn and dpPunish)) then math.min(s.gap, WIN_GAP)
						elseif easing then s.gap * easeMul else s.gap
					-- สวนหมัด: ส่งทันทีที่อีกฝ่ายกำลังเหวี่ยงและหน้าต่างสวนของเขายังเปิด ไม่ต้องรอจังหวะ gap
					-- v1.37 เพิ่มเส้นทางที่สอง: หลังหลบเนียน (pdStrike) ให้สวนเลย ยังอยู่ในกรอบเกม
					-- เพราะเกมมี CounterWindow รองรับคนกดชกตามหลัง dodge อยู่แล้ว (ใช้ปุ่มเดียวกับที่คนกด)
					local counter = (not passive) and canPunch and dist <= s.range
						and ((s.counter and swing and CounterWindow.IsOpen(ochar)) or (s.dash and pdStrike))
					-- ของเดิมอ่านจาก Occupied ซึ่งไม่ replicate สำหรับผู้เล่นอื่น = เงื่อนไขนี้ false ตลอด (m2 ไม่เคยถูกเลือกเพราะเขายกการ์ด)
					-- v1.47 ย้าย oppGuarding ขึ้นไปไว้หลัง oppBlockBroken แล้ว (gapBase ต้องใช้คู่กับ guardLow)
					-- v1.41 ต้องรู้ว่าเขายกการ์ดก่อนตัดสิน feint/heavy เพื่อนับหมัดเบาที่ลงตอนเขายกการ์ด
					-- ยังไม่เคยวัดในเกมว่าต้องตีเบากี่ลูกถึงลดการ์ดหมด ตัวเลขในเมนูจึงเป็นแค่ค่าตั้งต้น
					-- v1.45: การ์ดเขาพังแล้ว (BlockBroken) = ไม่ต้องชิปต่อ ปล่อยหนักซ้ำหน้าต่างนั้นได้เลย
					local warm = s.guardBreakOn and oppGuarding and (not oppStunned) and (not oppBlockBroken)
						and guardLightsN < s.guardLights and (not guardLow)
					-- อัปเดตสถานะการ์ดทุก tick: เริ่มยกใหม่ = เริ่มนับ 0, ปล่อยการ์ด = ล้างตัวนับ
					if not oppGuarding then guardLightsN, wasGuarding = 0, false elseif not wasGuarding then wasGuarding, guardLightsN = true, 0 end
					-- หมัดหลอก = ตามด้วย m2 ตอน animation ของ m1 ยังวิ่งอยู่ ช่วงนั้นเกมปิด CanPunch ไว้ เลยเช็คแค่เขายิง Punching
					local since = now - lastFire
					local mixHeavyOK = (not s.mixOn) or (mixHeavyN < MIX_MAX_HEAVY and now - lastHeavyAt >= MIX_HEAVY_CD)
					local mixFeintOK = (not s.mixOn) or (mixFeintN < MIX_MAX_FEINT and now - lastFeint >= MIX_FEINT_CD)
					local feint = s.feint and (not passive) and (not easing) and dist <= s.range and occ.Punching.Value
						and (not occ.Stunned.Value) and (not occ.Dashing.Value)
						and since >= FEINT_AFTER and since <= FEINT_BY and now - lastFeint >= FEINT_CD
						and (not pdFree) and (not warm)
						and (not s.pdM1On or not pdStrike) and (not (s.dashPunishOn and dpPunish))
						and (not s.mixOn or mixFeintOK)
					-- เลือกหนักเมื่อเขายกการ์ดรอ (m2 เจาะการ์ด) หรือตอนปิดโหมด m1 รัว
					-- บวกอีกข้อ: ฝ่ายที่ต้องทำ knockdown ให้ครบโควตา ต่อยหนักตั้งแต่ต้น เพราะหมัดเบา
					-- ใช้หลายหมัดกว่าจะลงหนึ่งครั้ง เป็นสาเหตุหลักที่แมทลากยาว (ผู้ชนะยังชกเบา+ช้าอยู่ดี)
					-- ปิดแมท: อีกฝ่ายทำโควตา knockdown ครบแล้ว (easing จบ) ผู้ชนะต้องสลับ m2 ไม่งั้นเลือดเทา Recovery หมอบทัน
					-- วัดจริง: หมัดเบา 79 ลูกที่ลง = 0 knockdown ส่วนหมัดหนัก 29 ลูก = 1 knockdown
					-- solo ใช้ (not easing) ไม่ได้: 150 วิแรกคือช่วง holdBack ของโหมดนัว ซึ่งปิดหมัดหนัก
					-- ทั้งหน้าต่าง ๆ วัดจริงแมท 23:32 จอ BURNING = P0 (หมัดหนักลง 0 ลูกจาก 202 วิ) แพ้ 0-3
					-- ที่ยังให้ easing ลดจังหวะต่อ = แมทไม่สั้นกว่าเพดาน MIN_MATCH เป้าแค่ให้ชกลงมากขึ้น
					local closing = (iWin or rushAll) and (not easing)
					-- เปิดชุดด้วย M1 (v1.32 เดิม `volley == 0` บังคับ m2 เป็นลูกแรก): การกด m2 ต้องค้าง
					-- HEAVY_HOLD และบรรทัด 1270 บังคับจังหวะลูกถัดไปอย่างน้อย HEAVY_HOLD*2 = ลูกแรกหนัก
					-- ทำให้ทั้งชุดออกตัวช้า + animation ยาวกว่าจะถึงอีกฝ่าย เปลี่ยนไปเก็บ m2 ไว้ลูกที่ 2/4 ของชุด
					-- v1.37 ลูกแรกของชุดต้องเป็นหมัดเบา (ผู้ใช้ขอ "หมัดหลอกตอนเปิดหมัดครั้งแรก")
					-- เพราะหมัดหลอกคือ m1 ที่ตามด้วย m2 ตอน animation ยังวิ่ง ถ้าลูกเปิดเป็น m2 เลยจะไม่มีอะไรให้หลอก
					-- ยกเว้นตอนที่ m2 มีค่ากว่าชัดเจน: เขา stun (หมัดลง 85.7%) หรือเขายกการ์ดรอ (m2 เจาะการ์ด)
					local openFeint = s.feint and volley == 0 and (not oppStunned) and (not oppGuarding) and (not pdFree)
					-- v1.44: หมัดกำลังบินหาเรา = ห้ามเริ่มหมัดหนักใหม่ (หนักตั้งแกว่งนาน แลกแล้วเราคือฝ่ายโดน)
					-- วัดจาก 30 แมทจริง: แมทแพ้ hvy 27 + tradeP 35, แมทชนะ hvy 22 + tradeP 24 = เหนักเกินคือถูกสวน
					-- หมัดเบาสวนได้ตามเดิม (เกมมี CounterWindow รองรับ) และหมัดหนักฟรีหลังหลบเนียนไม่โดนห้าม
					-- เพราะหน้าต่างนั้นหมัดเขาหลุดไปแล้ว
					local tradeRisk = threat and (not pdFree)
					-- v1.45: ตอนการ์ดเขาพัง หนักลงเต็มไม่โดนบล็อก = ปล่อยได้แม้ยังไม่เข้าเงื่อนไขอื่น
					local mixFree = oppStunned or oppBlockBroken or (oppGuarding and guardLow) or pdFree
					local heavy = pdFree or ((not tradeRisk) and (not openFeint) and ((not easing) or s.solo)
						and ((not s.mixOn) or mixHeavyOK or mixFree)
						and (oppStunned or oppBlockBroken or oppGuarding or (not s.m1)
						or oppNoPd or oppNoDash or (oppGuarding and guardLow)
						or (pick and s.loserHeavy and not iWin)
						or (closing and volley % 2 == 1) or math.random() < (if s.mixOn then MIX_HEAVY_CHANCE else M2_CHANCE)))
					-- v1.41 ระหว่างตีเบาลดการ์ด ห้ามออกหมัดหนักทุกเส้นทาง แต่ถ้า pdFree ทำงานพร้อมกันให้ pdFree ชนะ
					-- เพราะหมัดหนักฟรีหลังหลบเนียนกันไม่ได้อยู่แล้ว และการ์ดไม่นับตอนนั้น
					if warm and (not pdFree) then
						heavy = false
					end
					-- v1.48 ถ้าเปิด both pdHeavyOn กับ pdM1On แล้ว pdM1On ชนะ (สวนเบา เร็วกว่าและแลกไม่เจ็บ)
					if s.pdM1On and pdStrike then
						heavy = false
					end
					if s.dashPunishOn and dpPunish then
						heavy = false
					end
					-- ตอนมีหมัดเขากำลังจะถึงเรา ให้สิทธิ์การ์ดกับการหลบก่อนชก
					-- ถ้าไม่ให้ ลูปชกจะชนะทุก tick การ์ดเลยไม่เคยยก (เทสต์จริง Defended = 0 ทั้งแมท)
					-- เขายกการ์ดค้างอยู่ก็ชกต่อได้ถ้าอีกฝ่ายน็อค (guardUntil คือหางการ์ดรอบก่อน ไม่ใช่กติกาเกม)
					-- strike = เพิ่งสวน/เพิ่งหลบเนียนมา ข้ามเฉพาะหางที่ระบบของเราเองตั้งไว้ (turtle/rest/guard/yank/gap)
					-- ยังเคารพสิ่งที่เกมบังคับ: CanPunch, stamina, ระยะ และจังหวะปล่อยหมัดหนักที่กดค้างอยู่
					local strike = counter or pdStrike or (s.dashPunishOn and dpPunish)
					local due = dist <= s.range and (not cut) and (not weary) and (not lowStam) and (not passive)
						and now >= releaseAt and (strike or ((not yank) and (not turtle) and now >= restUntil))
						and (strike or oppStunned or now >= guardUntil)
						and (feint or (canPunch and now - lastFire >= (if strike then nextGap * 0.5 else nextGap)))
					-- บันทึกเหตุผลที่รอบนี้ไม่ได้ชก (เรียงจากเหตุที่เจอบ่อยสุด) ไว้เทียบกับเป้าความถี่
					if due then
						stallWhy = "punch"
					elseif dist > s.range then
						stallWhy = "far"
					elseif cut then
						-- นับเป็นครั้ง ไม่ใช่ต่อ tick: เทียบกับ thr/punches แล้วรู้ว่าเกตนี้ตัดoutput เท่าไร
						if stallWhy ~= "short" then cutN = cutN + 1 end
						stallWhy = "short"
					elseif weary or now < restUntil then
						stallWhy = "rest"
					elseif lowStam then
						stallWhy = "stam"
					elseif yank then
						stallWhy = "threat"
					elseif turtle then
						stallWhy = "turtle"
					elseif blocking or now < guardUntil then
						stallWhy = "guard"
					elseif not canPunch then
						stallWhy = "busy"
					else
						stallWhy = "gap"
					end
					-- สิทธิ์สวนหลังหลบถูกเกตไหนกิน: บันทึกครั้งแรกของหน้าต่าง (pd>0 แต่ fire=0 ต้องตอบได้ว่าเพราะอะไร)
					if pdStrike and (not due) and (not pdLogged) then
						pdLogged = true
						pdBlock[stallWhy] = (pdBlock[stallWhy] or 0) + 1
					end
					-- อันติ: เกมยอมให้กดตอนพลังครบ 100 และไม่มี animation อันติค้างอยู่
					-- กดตอนเลือดตัวเองเหลือตามที่ตั้ง (ของเดิมดูเลือดอีกฝ่าย = คนโดนรัวไม่ได้กด)
					-- v1.43 tip: กดทันทีตอนการ์ดเขาพัง (BlockBroken) ตามที่คลิปแนะนำ = อันติลงไม่ถูกบล็อก (ปิดเป็นค่าเริ่มต้น)
					local breakUlt = s.ultBreakOn and oppBlockBroken
					local ult = false
					if s.ult and ocd and canPunch and (not weary) and (not blocking) and dist <= s.range
						and cd.UltimateEnergy.Value >= ULT_EN and now - lastUlt >= ULT_CD
						and not me:GetAttribute("PerformingUltimate") then
						ult = breakUlt or (100 * cd.Health.Value / math.max(1, cd.MaxHealth.Value) <= s.ultHp)
					end
					-- กด m2 แล้วต้องส่งคืนปุ่มด้วย ไม่งั้นเกมถือว่ายังกดค้าง (โค้ดเกมเรียก ReleaseHeavyAttackInput)
					-- อันติบางสไตล์ (Ryu) เป็น 2 จังหวะ กด Q ครั้งเดียวได้แค่ท่าเปิด ต้องซ้ำอีกที
					-- วัดจริง: attribute PerformingUltimate ไม่เคยโผล่ที่ตัวละครเรา เลยใช้พลังเป็นตัวตัดสิน
					-- ถ้าเกมหักพลังไปแล้วแปลว่ากดแรกติดจริง (สไตล์กดครั้งเดียว) ก็ไม่ต้องกดซ้ำ
					if ultRetryAt > 0 and now >= ultRetryAt then
						ultRetryAt = 0
						if cd.UltimateEnergy.Value >= ULT_EN then
							tryPunch:Fire({ IsUltimate = true })
							note("ultimate, second press (2-press style)")
						end
					end
					if releaseAt > 0 and now >= releaseAt then
						releaseAt = 0
						pcall(function()
							tryPunch:Fire({ StopHoldingDownHeavy = true, InputType = "Heavy" })
						end)
					end
					if ult then
						sendBlock(false)
						if now - lastUnblock >= SWING_SETTLE then
							tryPunch:Fire({ IsUltimate = true })
							lastUlt = now
							lastFire = now
							ultRetryAt = now + 0.35
							rec.ults = rec.ults + 1
							if breakUlt then
								ultBreakN = ultBreakN + 1
								note("ultimate, opp guard broken (BlockBroken)")
							else
								note(string.format(
									"ultimate, my hp %.0f%%",
									100 * ocd.Health.Value / math.max(1, ocd.MaxHealth.Value)
								))
							end
						end
					elseif due then
						-- ตอนยกการ์ดเกมไม่รับหมัดตัวเอง เลยปล่อยการ์ดก่อนชกทุกครั้ง
						if blocking then
							sendBlock(false)
						elseif now - lastUnblock >= SWING_SETTLE then
							-- หมัดหลอกคือหมัดหนักที่ส่งตอน animation เบายังไม่จบ
							local isHeavy = feint or heavy
							tryPunch:Fire({ IsHeavy = isHeavy })
							if oppStunned then
								stunFire = stunFire + 1
							end
							if threat then
								tradeFire = tradeFire + 1
							end
							if isHeavy then
								releaseAt = now + HEAVY_HOLD
								myHvyN = myHvyN + 1
							end
							-- v1.41 จำไว้ว่าลูกที่เพิ่งยิงเป็นหมัดหนักไหม ไว้รู้ตอนหมัดลงว่าเป็นเบาลดการ์ดหรือไม่
							lastShotHeavy = isHeavy
							-- v1.47 จำว่าลูกนี้ยิงตอนหลอดอีกฝ่ายต่ำไหม (ประมาณเหมือน guardLightsN เพราะหมัดบิน ~0.15 วิ)
							lastShotG = (oppGuarding and guardLow) == true
							lastShotP = oppNoPd == true
							lastShotS = oppNoDash == true
							if lastShotG then
								ogF = ogF + 1
							end
							if lastShotP then
								opdF = opdF + 1
							end
							if lastShotS then
								ostF = ostF + 1
							end
							local kind = "m1"
							if feint then
								kind = "fn"
							elseif isHeavy then
								kind = "m2"
							end
							lastShotKind = kind
							if kind == "m1" then
								m1T = m1T + 1
							elseif kind == "m2" then
								m2T = m2T + 1
								lastHeavyAt = now
							else
								fnT = fnT + 1
								lastHeavyAt = now
							end
							if s.mixOn then
								mixPush(kind)
							end
							lastShotPM = (s.pdM1On and pdStrike) == true
							if lastShotPM then
								pmT = pmT + 1
							end
							lastShotDP = (s.dashPunishOn and dpPunish) == true
							if lastShotDP then
								dpF = dpF + 1
							end
							-- v1.41 นับหมัดหนักที่ยิงใส่การ์ด (ไว้ดูใน stats ว่าโหมดลดการ์ดทำงานจริง)
							if s.guardBreakOn and oppGuarding and isHeavy then
								gbN = gbN + 1
							end
							lastFire = now
							rec.punches = rec.punches + 1
							if feint then
								lastFeint = now
								rec.feints = rec.feints + 1
								-- volley ยังไม่ได้ +1 ตอนนี้ = ค่าเดิม: 1 หมายความว่า m1 ลูกเปิดชุดยิงไปแล้วลูกเดียว
								-- (คือหมัดหลอกของลูกเปิดตามที่ผู้ใช้ขอ) นับคู่กับ fWin ว่าหน้าต่างเกมยังเปิดอยู่ไหม
								if volley == 1 then
									fopN = fopN + 1
									-- เกมเขียนเส้นตายของหมัดหลอกไว้บนตัวเราเอง (TimeForFeint ฐาน tick() วัดสด ≈ tick()+0.45)
									-- v1.37 ใช้เป็น "หลักฐาน" ว่าหน้าต่างที่เรายิงยังเปิดอยู่จริง ไม่ใช่เกต ยังไม่เกตเพราะ
									-- สไตล์บางแบบอาจไม่เขียนค่านี้เลย = จะปิดหมัดหลอกทั้งระบบ (นับไว้ดูใน MATCH: fWin/fop)
									-- v1.40 ย้ายจากต้นรอบมาอ่านตรงนี้: ของเดิมเรียก GetAttribute + tick() ทุก 0.02 วิ
									-- ทั้งที่ค่านี้ถูกใช้แค่ตอนนับลูกเปิดชุดเท่านั้น (ผลลัพธ์ที่ลงไฟล์เหมือนเดิม)
									local feintDead = me:GetAttribute("TimeForFeint")
									if (type(feintDead) == "number") and feintDead > tick() then
										fWinN = fWinN + 1
									end
								end
							end
							if pdStrike then
								pdFire = pdFire + 1
							end
							-- v1.41 นับหมัดหนักฟรีหลังหลบเนียนที่ยิงออกจริง (ไว้ดูใน stats)
							if pdFree and not (s.pdM1On and pdStrike) then
								pdHvyN = pdHvyN + 1
							end
							if counter then
								rec.counters = rec.counters + 1
							end
							pending = { t = myT, at = now }
							nrF = nrF + 1
							-- ตั้งจังหวะลูกถัดไปแบบสุ่ม + พักเป็นชุด คนไม่ชกตรงจังหวะ metronome
							-- หมัดหนักต้องกดค้าง (releaseAt = now + HEAVY_HOLD) ถ้าลูกถัดไปมาไวกว่านั้น การกดถูกตัดเป็นหมัดเบา
							-- วัดจริง: ผู้ชนะใช้จังหวะ 0.12 วิ Thrown 194 Landed 152 แต่ PowerLanded แค่ 2 (อีกฝ่าย 43)
							local base = if isHeavy and gapBase < HEAVY_HOLD * 2 then HEAVY_HOLD * 2 else gapBase
							nextGap = if s.human then base * (0.7 + math.random() * 1.1) else base
							-- นับชุดหมัดตลอด (ไม่ใช่เฉพาะโหมดคน) ลูกแรกของชุดเป็น m1 แล้วค่อยสลับ m2 ลูกถัดไป
							volley = volley + 1
							if volley >= volleyMax then
								volley = 0
								-- ชุดถัดไปยาวแค่ไหนดูจากพลังที่เหลือตอนนั้น ไม่ใช่สุ่มตัวเลขตาย
								-- วัดจริง: คนชกเป็นชุดแล้วหยุดพัก พลังตอนชกลูกสุดท้ายของชุดอยู่ราว 51
								volleyMax = volleySize(cd.Stamina.Value)
								-- ตอนปิดแมท (โควตาอีกฝ่ายครบแล้ว) ไม่พักเลย: วัดจริงผู้ชนะชกแค่ 1.2 หมัด/วิ เพราะพักเป็นชุด
								-- กินเวลาไป 1 ใน 3 ของแมท 289 วิ
								-- v1.34 ใช้กับ solo ด้วย: วัดสดกลางแมท (02:24 จอ dog) stall = rest 35% busy 18% stam 17%
								-- turtle 10% guard 5% = เวลาของแมทหายไปกับการพักเป็นชุดมากที่สุด การฟื้นพลังยังถูกคุม
								-- อยู่ด้วย `lowStam` (หยุดชก) และ `weary` (ถอยออก) ไม่ใช่ไม่มีอะไรคุม
								if s.human and (not s.solo) and (not closing) and (not chaining) and (not rushAll) then
									restUntil = now + (REST_MIN + math.random() * (REST_MAX - REST_MIN)) * pace
								end
							end
						end
					else
						-- การ์ดค้างตอนโดนรัว: ยกตอนมีหมัดเขากำลังจะถึง แม้ตอนนั้น animation หมัดเราวิ่งอยู่
						-- (แบบเดิมบังคับว่าต้องไม่ได้ชก = การ์ดไม่ยกเลย Defended เป็น 0 ทั้งแมท)
						local lowEn
						if s.guardMeterOn then
							local mv = cdVals(cd)
							local mbe = mv and mv.mbe
							lowEn = if mbe then cd.BlockEnergy.Value / math.max(1, mbe.Value) < GUARD_MIN_FRAC
								else cd.BlockEnergy.Value < GUARD_EN
						else
							lowEn = cd.BlockEnergy.Value < GUARD_EN
						end
						if s.guard and (not passive) and (not blocking) and (not lowEn) and (threat or turtle)
							and occ.CanBlock.Value and now - lastUnblock >= REBLOCK then
							sendBlock(true)
							guardUntil = now + GUARD_HOLD
							rec.blocks = rec.blocks + 1
						elseif blocking and (threat or turtle) then
							-- เขายังเหวี่ยงไม่หยุด ต่อเวลาค้างการ์ดออกไปอีก
							guardUntil = now + GUARD_HOLD
						elseif blocking and ((not s.guard) or lowEn or passive or occ.Stunned.Value
							or (now >= guardUntil and not threat and not turtle)) then
							sendBlock(false)
						end
					end
				end
			end
			task.wait(LOOP_WAIT)
		end
	end)

	-- ตัวที่โดน copy ใหม่แทนที่แล้ว ปล่อยให้ copy ใหม่คุมของร่วมกันเอง
	-- ไม่งั้นค่า phase/status ที่ตัวเก่าเขียนทับทีหลังจะทำให้เมนูแสดงสถานะผิด (เคยเป็น "done" ทั้งที่ยังชกอยู่)
	if rec.gen ~= myGen then
		return ended
	end
	handsOff()
	if farm.farmOn == false then
		rec.status = "farm-off"
		note("stopped by the menu during the match")
	elseif not ok then
		rec.status = "error: " .. tostring(err)
		note("err " .. tostring(err))
	elseif ended then
		rec.status = "match-ended"
	else
		rec.status = "loop-exit"
	end
	if ended then
		rec.phase = "reward"
		local got = collectReward()
		rec.rewards = (rec.rewards or 0) + (if got then 1 else 0)
		rec.prizes = (rec.prizes or 0) + (if got then 1 else 0)
		rec.matches = rec.matches + 1
		-- เลขแมทสำหรับประวัติต้องไม่รีเซ็ตตอน reload (rec.matches รีเซ็ต)
		rec.done = (rec.done or 0) + 1
		-- จบแมทแล้วไม่เห็นกล่องใน 10 วิ ไม่ได้แปลว่าไม่ได้กล่อง (กล่องมักมาช้า) → ค้างไว้ให้ settleLate ตัดสิน
		rec.lastSec = math.floor(os.clock() - matchAt)
		rec.easeSec, rec.closeSec = math.floor(phaseTime.ease), math.floor(phaseTime.close)
		-- Snapshot ของแมทนี้ เก็บไว้เขียนไฟล์ตอนตัดสิน (ตอนนั้น rec จะเป็นตัวเลขของแมทใหม่ไปแล้ว)
		-- เหตุผลที่ไม่ได้สวนหลังหลบ เรียงชื่อให้อ่านเทียบข้ามแมทได้ง่าย
		local why = {}
		for k, v in pairs(pdBlock) do
			table.insert(why, k .. " x" .. v)
		end
		table.sort(why)
		-- v1.43 ค่าเฉลี่ยหลอด adrenaline (0-1) กับหลอด PerfectDodgeMeter ตอนหน้าต่างหลบเปิด (คูณ 100 เป็นเปอร์เซ็นต์)
		local adrAvg = adrN > 0 and math.floor(100 * adrSum / adrN + 0.5) or 0
		local pdmAvg = pdmN > 0 and math.floor(pdmSum / pdmN + 0.5) or 0
		-- v1.51 stl = เปอร์เซ็นต์เวลาทั้งแมทที่ไม่ได้ชก แยกสาเหตุ เรียงมากไปน้อย เอาเฉพาะ >= 1% เช่น gap34.rest22.punch15
		local stlText = "-"
		local stlTot = 0
		for _, v in pairs(STALLM) do
			stlTot = stlTot + v
		end
		if stlTot > 0 then
			local list = {}
			for k, v in pairs(STALLM) do
				local pct = math.floor(100 * v / stlTot + 0.5)
				if pct >= 1 then
					list[#list + 1] = { k = k, pct = pct }
				end
			end
			table.sort(list, function(a, b)
				if a.pct ~= b.pct then
					return a.pct > b.pct
				end
				return a.k < b.k
			end)
			local parts = {}
			for _, it in ipairs(list) do
				parts[#parts + 1] = it.k .. it.pct
			end
			stlText = table.concat(parts, ".")
		end
		-- v1.52 frs = ในเวลาที่ถูกนับเป็น far ทั้งหมด เป็นก้อนไหนบ้าง w=walk s=swing l=lock b=back
		-- (เปอร์เซ็นต์ของ far ไม่ใช่ของทั้งแมท = เอา 4 ตัวบวกกันได้ ~100 แล้วเทียบว่า wearyNearOn ควรขยับก้อนไหน)
		local frsText = "-"
		local farTot = FARS.back + FARS.lock + FARS.swing + FARS.walk
		if farTot > 0 then
			frsText = table.concat({
				"w" .. math.floor(100 * FARS.walk / farTot + 0.5),
				"s" .. math.floor(100 * FARS.swing / farTot + 0.5),
				"l" .. math.floor(100 * FARS.lock / farTot + 0.5),
				"b" .. math.floor(100 * FARS.back / farTot + 0.5),
			}, "/")
		end
		local snap = string.format("%s cfg=%s | %ds score %s T%s/L%s/P%s rate %s opp %s(%s) ease %ss close %ss stunP %s tradeP %s thr %s hvy %s pd %s/%s fire %s pdHvy %s cut %s fop %s/%s pdb %s gb %s ub %s adr %s pdm %s mh %s og %s opd %s ost %s m1 %s m2 %s fn %s pm %s dp %s nr %s stl %s frs %s",
			tostring(rec.ver), cfgTag,
			rec.lastSec, tostring(rec.score), tostring(rec.thrown), tostring(rec.landed), tostring(rec.pw),
			tostring(rec.myRate), tostring(rec.opp), tostring(rec.oppStyle), tostring(rec.easeSec), tostring(rec.closeSec),
			tostring(stunFire), tostring(tradeFire), tostring(threatSeen), tostring(threatHvy),
			tostring(pdTry), tostring(pdOk), tostring(pdFire), tostring(pdHvyN), tostring(cutN), tostring(fopN), tostring(fWinN),
			if #why > 0 then table.concat(why, ",") else "-", tostring(gbN), tostring(ultBreakN), tostring(adrAvg), tostring(pdmAvg), tostring(myHvyN),
			string.format("%d/%d/%d", ogMin, ogF, ogL), string.format("%d/%d/%d", opdMin, opdF, opdL),
			string.format("%d/%d/%d", ostMin, ostF, ostL),
			string.format("%d/%d", m1T, m1L), string.format("%d/%d", m2T, m2L),
			string.format("%d/%d", fnT, fnL), string.format("%d/%d", pmT, pmL),
			string.format("%d/%d/%d", dpSeen, dpF, dpL),
			string.format("%d/%d", nrN, nrF), stlText, frsText)
		if got then
			logLine("MATCH", string.format("#%d PAID +%ss %s prize %s", rec.done,
				tostring((store.crate or {}).after or 0), snap, tostring(rec.prize)))
		else
			-- ตัดสินหัวคิวก่อนเก็บแมทนี้ (หัวคิวหมดเวลารอระหว่างที่เราชกแมทถัดไปพอดี)
			settleLate()
			rec.unjudged = rec.unjudged or {}
			table.insert(rec.unjudged, {n = rec.done, at = os.clock(), snap = snap})
		end
		rec.phase = "done"
		table.insert(rec.history, string.format("#%d %s score %s T%s/L%s/P%s %s vs %s | %s",
			rec.done, mmss(rec.lastSec), tostring(rec.score),
			tostring(rec.thrown), tostring(rec.landed), tostring(rec.pw),
			tostring(rec.style), tostring(rec.oppStyle), tostring(rec.prize)
		))
		if #rec.history > 12 then
			table.remove(rec.history, 1)
		end
		note(string.format(
			"match %d finished in %ds, score %s, reward %s (%s), %s %ss/s vs %s %ss/s, T%s L%s P%s | opp T%s L%s | ease %ss close %ss",
			rec.matches,
			rec.lastSec,
			tostring(rec.score),
			if got then "rolled" else "none",
			tostring(rec.prize),
			tostring(rec.style), tostring(rec.myRate), tostring(rec.oppStyle), tostring(rec.oppRate),
			tostring(rec.thrown), tostring(rec.landed), tostring(rec.pw), tostring(rec.oppThrown), tostring(rec.oppLanded),
			tostring(rec.easeSec), tostring(rec.closeSec)
		))
		return true
	end
	rec.phase = "done"
	return false
end

-- ติด hook ก่อนเข้าวงหลัก ไม่งั้นกล่องที่โผล่ระหว่างรอคิวหรือระหว่างชกแมทถัดไปจะหลุดการนับ
crateHook()
fpsBoost()

-- ข้ามเซิร์ฟเวอร์เพื่อไปหาแมทใหม่: Teleport ไป PlaceId เดิม = Roblox สุ่มเซิร์ฟอื่นให้ (ใช้ในเซิร์ฟที่ไม่มีใครชก)
-- โลกใหม่ลบ script ในหน่วยความจำทิ้งหมด แต่ autoexec/farm_boot จะปลุกกลับมาเองและอ่านค่าจาก garnfarm/cfg.txt คืน
-- (ทดสอบจริงรอบนี้: บังคับ teleport จอ dog แล้วฟาร์มกลับไปชกต่อเองพร้อมค่าเดิม)
local function hopServer(why)
	-- เขียนก่อน teleport เพราะ VM อาจถูกลบทิ้งกลางคำสั่ง ตัวเลขในหน่วยความจำจะหายพร้อมเซิร์ฟเก่า
	logLine("HOP", string.format("hops=%d %s job=%s", (rec.hops or 0) + 1, why, tostring(game.JobId):sub(1, 8)))
	local ok, err = pcall(function()
		return game:GetService("TeleportService"):Teleport(game.PlaceId, pl)
	end)
	rec.hops = rec.hops + 1
	rec.phase = "hopping"
	rec.status = "hopping: " .. why
	note(string.format("jump to a new server (%s) hops=%d ok=%s %s",
		why, rec.hops, tostring(ok), tostring(err):sub(1, 90)))
	return ok
end

-- มีบัญชีเดียวกันอยู่ในเซิร์ฟนี้กี่คน + ชื่อที่เจอ + เราเป็นคนชื่อท้ายสุดของกลุ่มไหม
-- ให้เฉพาะคนชื่อท้ายสุดหนี: ถ้าทุกคน hop พร้อมกัน = ทุกจอ rejoin พร้อมกัน = ว่างทั้ง rig
local function siblings()
	local n, who, maxName = 0, "?", pl.Name
	for _, p in game.Players:GetPlayers() do
		if SELF_NAMES[p.Name] and p.Name ~= pl.Name then
			n += 1
			who = p.Name
			if p.Name > maxName then
				maxName = p.Name
			end
		end
	end
	return n, who, (maxName == pl.Name)
end

-- ทุก hop = teleport = rejoin = ลบ VM ทั้งก้อน (ถ้ากลับมาเจอ job เดิม = Roblox ส่งกลับเซิร์ฟเดิม
-- ซึ่งเจอจริงรอบ 03:16: hop แล้ว 4 จอยังอยู่ job eb0249fa เหมือนเดิม) จึงจำ job+เวลาไว้บนไฟล์
-- ว่าจะไม่ลองซ้ำจาก job เดิมภายใน 15 นาที
local HOPFILE = "garnfarm/hop_" .. pl.Name .. ".txt"
local function hoppedFromThisJob()
	if type(readfile) ~= "function" then
		return false
	end
	local ok, txt = pcall(readfile, HOPFILE)
	if not ok or type(txt) ~= "string" then
		return false
	end
	local at = tonumber(txt:match("^(%d+)")) or 0
	local job = txt:match("|(%S+)") or ""
	return job == tostring(game.JobId) and (os.time() - at) < SELF_HOP_BACKOFF
end
local function markHop()
	if type(writefile) ~= "function" then
		return
	end
	pcall(writefile, HOPFILE, tostring(os.time()) .. "|" .. tostring(game.JobId))
end

-- วงหลัก: Start Farm ปิด = หยุดทันทีพร้อมคืนการควบคุม, จบแมทแล้วดู Requeue ว่าจะขึ้นชกแมทใหม่ไหม
local armed = true
local miss = 0 -- จำนวนรอบติดต่อกันที่เดินไปเบาะแล้วยังไม่มีแมท
local lastSelfHop = -SELF_HOP_CD
local lastSibN = -1 -- จำนวนจอรวมกันครั้งที่เขียนบรรทัด SIB ล่าสุด (เขียนเฉพาะตอนเปลี่ยน)
local hopSameJobLogged = false -- โดนส่งกลับ job เดิมแล้วแจ้งครั้งเดียวพอ อย่า spam note
while alive() do
	if farm.farmOn == false then
		handsOff()
		armed = true
		-- v1.40 ตัดสินคิวค้างด้วย ของเดิม 2 branch นี้ไม่เรียก settleLate เลย
		-- = แมทที่จบตอนกดปิด Start Farm หรือตอนโหมด one-match ค้างใน rec.unjudged ทั้งคิว
		-- ไม่มีแถว MATCH ในไฟล์ (อาการเดียวกับ 13 แมทติดที่ v1.38 แก้ แต่คนละสาเหตุ)
		-- branch เหล่านี้รออยู่ที่ POLL_WAIT จึงไม่ทำให้ตัดสินถี่ขึ้น
		settleLate()
		rec.phase = "stopped"
		rec.status = "farm-off"
		task.wait(POLL_WAIT)
	elseif not armed then
		handsOff()
		settleLate()
		rec.phase = "finished"
		rec.status = "one-match-only"
		task.wait(POLL_WAIT)
	else
		settleLate()
		local s = settings()
		-- เช็คก่อนขึ้นชกว่าอยู่เซิร์ฟเดียวกับบัญชีเดียวกันไหม (กลางแมท teleport = ทิ้งแมท+ไม่ได้ crate)
		-- บรรทัด SIB ในไฟล์ stats = หลักฐานว่าตรวจอยู่จริง ส่วนจะหนีหรือดูเฉย ๆ อยู่ที่ SELF_ESCAPE
		local nSib, sibWho, iAmLast = 0, "?", false
		if s.hop and s.solo then
			nSib, sibWho, iAmLast = siblings()
		end
		if nSib ~= lastSibN then
			lastSibN = nSib
			logLine("SIB", (nSib > 0 and ("with " .. sibWho .. " x" .. nSib) or "alone")
				.. " players=" .. #game.Players:GetPlayers())
		end
		if nSib > 0 and SELF_ESCAPE and iAmLast and os.clock() - lastSelfHop >= SELF_HOP_CD
			and not hoppedFromThisJob() then
			-- ให้เฉพาะคนชื่อท้ายสุดของกลุ่มhop: ถ้าทุกคน teleport พร้อมกัน = ทั้ง rig ว่างพร้อมกัน
			lastSelfHop = os.clock()
			markHop()
			if hopServer("sibling " .. sibWho .. " x" .. nSib) then
				break
			end
		end
		local finished = runMatch(s)
		handsOff()
		if alive() then
			if finished then
				miss = 0
				armed = (farm.requeue ~= false)
			else
				miss += 1
				-- เซิร์ฟนี้ไม่มีคนขึ้นเวทีเลย = ไล่หาเซิร์ฟใหม่เอง (เฉพาะโหมดชกกับคนอื่น กันโหมด 2 บัญชีกระเด็นจากกัน)
				if s.hop and s.solo and miss >= s.hopAfter and (rec.status == "no-match" or rec.status == "no-pad") then
					-- teleport จาก job ที่เคยส่งเรากลับมาที่เดิมแล้ว = ไม่ได้เซิร์ฟใหม่ ได้แต่ลบ VM ทิ้งทั้งก้อน
					-- (วัดจริงคืนนี้ GARNT+dog hop 05:07 แล้ว BOOT บรรทัดถัดมายัง job eb0249fa เท่าเดิม ทุก 5-8 นาที
					-- = เททิ้งคิวบนเวทีที่ยืนอยู่ฟรี ๆ) ใช้เกทเดียวกับทาง sibling ซึ่งกันไว้ตั้งแต่รอบ 03:16 แล้ว
					if hoppedFromThisJob() then
						if not hopSameJobLogged then
							hopSameJobLogged = true
							note("skip hop: this job already sent us back to itself, staying on the pad")
						end
					else
						markHop() -- จำ job ก่อน teleport จริง เหมือนทาง sibling (VM อาจถูกลบทิ้งกลางคำสั่ง)
						if hopServer(miss .. " idle tries, last " .. tostring(rec.status)) then
							break
						end
					end
					miss = 0
				end
			end
			task.wait(if finished then BETWEEN_MATCH else BACKOFF)
		end
	end
end
-- reaching here means a newer copy replaced this one, so leave the shared controls to it
if rec.gen == myGen and rec.phase ~= "hopping" then
	handsOff()
	rec.phase = "exit"
end
