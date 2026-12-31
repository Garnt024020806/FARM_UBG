local LP = game.Players.LocalPlayer
local me = LP.Name
local LOG = "garnfarm/reach_" .. me .. ".txt"
local EDGES = { 2.5, 3.5, 4.5, 5.0, 5.5, 6.0, 6.5, 7.5 }
local NB = #EDGES + 1
local function binof(d)
	for i, e in ipairs(EDGES) do
		if d <= e then
			return i
		end
	end
	return NB
end
local function lbl(b)
	if b == 1 then
		return "<2.5"
	elseif b == NB then
		return ">7.5"
	end
	return tostring(EDGES[b - 1]) .. "-" .. tostring(EDGES[b])
end
local T, L, TA, LA, TC, LC, LD = {}, {}, {}, {}, {}, {}, {}
for i = 1, NB do
	T[i], L[i], TA[i], LA[i], TC[i], LC[i], LD[i] = 0, 0, 0, 0, 0, 0, 0
end
local sumDT, nDT, sumDL, nDL = 0, 0, 0, 0
local lagSum, lagN, lagMax = 0, 0, 0
local samples, ticks = 0, 0
local hrp, ohrp, ochar, crs, lastT, lastL, pDist, pClock
local pendBin, pendAway, pendAt
local function resolve()
	local char = LP.Character
	hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return false
	end
	local st = workspace.States:FindFirstChild(me)
	local cd = st and st:FindFirstChild("CharacterData")
	if not cd then
		return false
	end
	local ok, v = pcall(function() return cd.CurrentRingStats.Value end)
	crs = ok and v or nil
	if not crs then
		return false
	end
	local ok2, opp = pcall(function() return cd.Opponent.Value end)
	local onc = nil
	if ok2 and opp then
		onc = opp
		if not opp:IsA("Model") then
			onc = opp.Character
		end
	end
	if not onc then
		ochar, ohrp = nil, nil
		return false
	end
	if ochar ~= onc or not ohrp or not ohrp.Parent then
		ochar = onc
		ohrp = onc:FindFirstChild("HumanoidRootPart")
	end
	return ohrp ~= nil
end
local function line(tag)
	local p = { tag, os.date("!%m-%d %H:%M:%S"), "s=" .. tostring(samples) }
	for i = 1, NB do
		table.insert(p, string.format("%s %d/%d/%d", lbl(i), T[i], L[i], LD[i]))
	end
	table.insert(p, string.format("avgT=%.2f avgL=%.2f", nDT > 0 and sumDT / nDT or -1, nDL > 0 and sumDL / nDL or -1))
	local at, al, ct, cl = 0, 0, 0, 0
	for i = 1, NB do
		at, al, ct, cl = at + TA[i], al + LA[i], ct + TC[i], cl + LC[i]
	end
	table.insert(p, string.format("away %d/%d still %d/%d", at, al, ct, cl))
	table.insert(p, string.format("lag=%.2f/%d max=%.2f", lagN > 0 and lagSum / lagN or -1, lagN, lagMax))
	return table.concat(p, " | ")
end
local function save(s)
	if not pcall(appendfile, LOG, s .. "\n") then
		pcall(writefile, LOG, s .. "\n")
	end
end
local t0 = os.clock()
local lastFlush = os.clock()
while os.clock() - t0 < (tonumber(_G.__probeSec) or 900) do
	if not resolve() then
		if os.clock() - lastFlush >= 60 then
			lastFlush = os.clock()
			save(line("wait tick=" .. tostring(ticks)))
		end
		task.wait(0.25)
	else
		ticks = ticks + 1
		local now = os.clock()
		local dv = ohrp.Position - hrp.Position
		local d = Vector3.new(dv.X, 0, dv.Z).Magnitude
		samples = samples + 1
		local vRad = 0
		if pDist and now - pClock > 0.001 then
			vRad = (d - pDist) / (now - pClock)
		end
		pDist, pClock = d, now
		local okT, t = pcall(function() return crs.Thrown.Value end)
		local okL, l = pcall(function() return crs.Landed.Value end)
		if (not okT) or (not t) or (lastT and t < lastT) then
			pendBin = nil
		end
		if okT and t and lastT and t > lastT then
			local b = binof(d)
			local away = vRad >= 1.5
			T[b] = T[b] + 1
			if away then
				TA[b] = TA[b] + 1
			else
				TC[b] = TC[b] + 1
			end
			sumDT, nDT = sumDT + d, nDT + 1
			pendBin, pendAway, pendAt = b, away, now
		end
		if okT and t then
			lastT = t
		end
		if okL and l and lastL and l > lastL then
			local lb = binof(d)
			LD[lb] = LD[lb] + (l - lastL)
			sumDL, nDL = sumDL + d, nDL + (l - lastL)
			if pendBin then
				L[pendBin] = L[pendBin] + 1
				if pendAway then
					LA[pendBin] = LA[pendBin] + 1
				else
					LC[pendBin] = LC[pendBin] + 1
				end
				if pendAt then
					local lag = now - pendAt
					lagSum, lagN = lagSum + lag, lagN + 1
					if lag > lagMax then
						lagMax = lag
					end
					pendBin = nil
				end
			end
		end
		if okL and l then
			lastL = l
		end
		if now - lastFlush >= 60 then
			lastFlush = now
			save(line(string.format("snap tick=%d", ticks)))
		end
		task.wait(0.03)
	end
end
save(line("END tick=" .. tostring(ticks)))
return line("final tick=" .. tostring(ticks))