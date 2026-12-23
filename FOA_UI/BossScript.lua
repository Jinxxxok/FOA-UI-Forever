-- FOA UI · 보스 타이머 엔진 (0.77.0)
--  포에버 새 공격대는 블리자드 보스 타임라인(C_EncounterTimeline)이 비어 있어, FOA 막대가 아무것도 못 그렸다.
--  그래서 FOA 가 직접: 전투 시작(ENCOUNTER_START 전투 번호)에 BossTimers.lua 의 막대를 띄우고 시간을 잰다.
--   · 보스 시전(시작 · 끝 · 정신 집중 · 외침)을 받아, 그 모양(det)이 맞고 예정 시간이 가장 가까운 막대를 "지금 썼다"로 맞춘다
--     → 다음 막대 = 실제 시전 시각 + 주기 (보스가 늦게 쓰거나 일찍 써도 따라감)
--   · 보스가 안 보이면(이름표 밖 · 감춰진 기술) 예정 시간에 저절로 넘어간다 (오차 범위만큼 "곧"으로 기다렸다가)
--   · 미리 알림(pre) · 그 순간 경고(w, 할 일 문구) · 진행 막대(act) · 단계 전환(go) · 연쇄(after)
--   · 나에게 디버프: 게임이 직접 소리를 낸다(C_UnitAuras.AddAuraSound · 전투 중 비공개여도 됨) + 알 수 있으면 경고 띠
--  블리자드 타임라인에 기술이 오면 그쪽이 먼저 (FOA 막대 · 경고는 쉰다).
--  기록: Ink.db.bossLog (최근 25 전투) · 블리자드 타임라인 · 경고 수, 보스 시전 모양 · 맞춘 수 (다음 보정용)

local _, ns = ...
local Ink = ns.Ink
local M = Ink.modules.Boss
local C = Ink.c
local plain = Ink.plain

local S = { on = false }
M.S = S

local ALERT = "Interface\\AddOns\\FOA_UI\\Media\\Sounds\\BossAlert.ogg"
local GTFO = "Interface\\AddOns\\FOA_UI\\Media\\Sounds\\BossGTFO.ogg"

-------------------------------------------------------------------------------
-- 감지 모양
-------------------------------------------------------------------------------
local DET = {
	st = { ev = "st" }, tg = { ev = "st", tg = true }, nt = { ev = "st", tg = false }, nb = { ev = "st", tg = false, bt = false },
	sf = { ev = "st5", tg = false, bt5 = true }, mk = { ev = "st5", tg = false, bt = true, bt5 = false }, lt = { ev = "st5", bt5 = false },
	ch = { ev = "ch" }, sty = { ev = "sty" },
}

local function ParseDet(s)
	if type(s) ~= "string" then return nil end
	local list = {}
	for part in s:gmatch("[^|]+") do
		local base, pw = part:match("^([^@]+)@?(%a*)$")
		local d
		if base then
			local ct = base:match("^ok([%d%.]+)$")
			local pre = base:match("^ch([%d%.]+)$")
			if ct then
				d = { ev = "ok", ct = tonumber(ct) }
			elseif pre then
				d = { ev = "ch", pre = tonumber(pre) }
			elseif DET[base] then
				d = {}
				for k, v in pairs(DET[base]) do d[k] = v end
			end
		end
		if d then
			if pw and pw ~= "" then d.pw = pw end
			list[#list + 1] = d
		end
	end
	return list[1] and list or nil
end
M.ParseDet = ParseDet

local function Match(d, ev, info)
	if d.ev ~= ev then return false end
	if d.tg ~= nil and info.tg ~= nil and d.tg ~= info.tg then return false end
	if d.bt ~= nil and info.bt ~= nil and d.bt ~= info.bt then return false end
	if d.bt5 ~= nil and info.bt5 ~= nil and d.bt5 ~= info.bt5 then return false end
	if d.pw and info.pw and d.pw ~= info.pw then return false end
	if d.ct then
		if not info.ct or math.abs(info.ct - d.ct) > 0.35 then return false end
	end
	if d.pre then
		if not info.pre or math.abs(info.pre - d.pre) > 0.45 then return false end
	end
	return true
end

-------------------------------------------------------------------------------
-- 역할 · 이름 · 아이콘
-------------------------------------------------------------------------------
local function MyRole()
	local r
	pcall(function() r = plain(UnitGroupRolesAssigned("player")) end)
	if r == "TANK" or r == "HEALER" or r == "DAMAGER" then return r end
	pcall(function()
		local i = GetSpecialization and GetSpecialization()
		r = i and GetSpecializationRole and plain(GetSpecializationRole(i))
	end)
	if r == "TANK" or r == "HEALER" or r == "DAMAGER" then return r end
	return nil
end

local ROLE_CH = { TANK = "T", HEALER = "H", DAMAGER = "D" }
local function RoleOK(d)
	if not d.role or not S.role then return true end
	return d.role:find(ROLE_CH[S.role] or "?", 1, true) ~= nil
end

local function SpellName(sp)
	local n
	if sp then pcall(function() n = plain(C_Spell.GetSpellName(sp)) end) end
	return n
end

local function SpellIcon(sp)
	local i
	if sp then pcall(function() i = plain(C_Spell.GetSpellTexture(sp)) end) end
	return i or 134400
end

local function Active(t)
	local ph = t.d.ph
	if not ph then return true end
	return ph[S.phase] ~= nil
end

local function NextCD(t)
	local d = t.d
	if d.pcd and d.pcd[S.phase] then return d.pcd[S.phase] end
	if d.cds then
		local n = t.n or 1
		if d.cyc then return d.cds[(n - 1) % #d.cds + 1] end
		return d.cds[math.min(n, #d.cds)]
	end
	return d.cd
end

local function Set(t, at, total, v)
	t.due = at
	t.tot = math.max(0.5, total or (at - GetTime()))
	t.v = v or 0
	t.preDone = nil
	t.approx = nil
end

-------------------------------------------------------------------------------
-- 기록 (Ink.db.bossLog · 최근 25 전투)
-------------------------------------------------------------------------------
function M:LogStart(encID, name)
	local log = Ink.db.bossLog
	if type(log) ~= "table" or log.v ~= 2 then log = { v = 2 }; Ink.db.bossLog = log end
	local e = { d = date("%m-%d %H:%M"), id = plain(encID), n = plain(name), z = GetRealZoneText and GetRealZoneText() or "",
		tl = 0, wr = 0, st = 0, ch = 0, ok = 0, m = 0, s = {} }
	log[#log + 1] = e
	while #log > 25 do table.remove(log, 1) end
	self.logE = e
	self.logPull = GetTime()
end

function M:LogCount(k)
	local e = self.logE
	if e then e[k] = (e[k] or 0) + 1 end
end

function M:LogSample(txt)
	local e = self.logE
	if e and #e.s < 120 then e.s[#e.s + 1] = string.format("%.1f %s", GetTime() - (self.logPull or GetTime()), txt) end
end

function M:LogEnd(ok)
	local e = self.logE
	if not e then return end
	e.dur = math.floor((GetTime() - (self.logPull or GetTime())) * 10 + 0.5) / 10
	e.res = plain(ok)
	self.logE = nil
end

-------------------------------------------------------------------------------
-- 시작 · 끝
-------------------------------------------------------------------------------
function M:ScriptStop()
	S.on = false
	S.def = nil
	S.t, S.byK, S.act, S.cast = {}, {}, {}, {}
	S.auraOn = {}
	if self.scriptBars then
		self.scriptBars = nil
		if self.bars then for _, b in ipairs(self.bars) do b:Hide(); b.sid, b.sck, b.stxt = nil, nil, nil end end
		if self.Header then self:Header(false) end
	end
end

-- 막대 자료가 있는 전투만 FOA 막대 (디버프 소리만 있는 보스는 블리자드 쪽 그대로)
function M:ScriptActive()
	return S.on and S.hasBars == true
end

function M:ScriptStart(encID, name)
	self:ScriptStop()
	if Ink.db.bossMod == false or Ink.db.bossScript == false then return end
	local def = ns.BossScript and ns.BossScript[plain(encID)]
	if not def then return end
	local now = GetTime()
	S.def, S.pull, S.phase, S.on = def, now, 1, true
	S.role = MyRole()
	S.cid, S.mute, S.lastStart, S.claimed = 0, 0, nil, {}
	local list = def.bars or {}
	if def.berserk then
		list = { unpack(list) }
		list[#list + 1] = { k = "berserk", sp = 26662, n = "광폭화", t = def.berserk, c = "big", pre = 10, w = true, big = true }
	end
	S.hasBars = list[1] ~= nil
	for _, d in ipairs(list) do
		local t = { d = d, det = ParseDet(d.det), n = 0, fires = 0 }
		-- 감지를 기다리는 여유: 시전이 끝나야 아는 기술(ok)은 그 시전 길이만큼 더
		local g = 2
		for _, x in ipairs(t.det or {}) do
			if x.ct then g = math.max(g, x.ct + 1.5) end
			if x.ev == "st5" then g = math.max(g, 2.5) end
		end
		t.grace = g
		t.name = d.n or SpellName(d.sp) or "?"
		t.icon = SpellIcon(d.sp)
		S.t[#S.t + 1] = t
		S.byK[d.k] = t
		if d.ph then
			local off = d.ph[1]
			if type(off) == "number" then Set(t, now + off, off, d.v) end
		elseif d.t then
			Set(t, now + d.t, d.t, d.v)
		end
	end
	self.dirty = true
end

function M:ScriptPhase(p, at)
	S.phase = p
	local now = GetTime()
	for _, t in ipairs(S.t) do
		local ph = t.d.ph
		if ph then
			local off = ph[p]
			t.fires = 0
			if type(off) == "number" then
				Set(t, at + off, off + (now - at), t.d.v)
			else
				t.due = nil
			end
		end
	end
	self:LogSample("단계 " .. p)
end

-------------------------------------------------------------------------------
-- 기술 "지금" (감지 또는 예정 시간)
-------------------------------------------------------------------------------
function M:ScriptWarn(t, text, tag, dur, big, sound, unit)
	if not RoleOK(t.d) then return end
	local now = GetTime()
	if t.lastWarn and now - t.lastWarn < 1.5 and t.lastWarnText == text then return end
	t.lastWarn, t.lastWarnText = now, text
	self:ShowWarning({ iconFileID = t.icon, isDeadly = big, duration = dur or 3.5, tag = tag }, text)
	if unit and t.d.chip and Ink.db.bossTarget ~= false then
		pcall(self.FollowCastTarget, self, self.warns[self.warnIdx], unit, dur or 3.5)
	end
	if sound and Ink.db.bossSound ~= false and now - (self.lastSoundAt or 0) > 1.2 then
		self.lastSoundAt = now
		pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
	end
end

function M:ScriptFire(t, at, detected, warn, unit)
	local d = t.d
	local now = GetTime()
	t.n = (t.n or 0) + 1
	t.fires = (t.fires or 0) + 1
	t.last = at
	if detected then t.lastDet = now end
	if d.mute and detected then S.mute = now + d.mute end
	local cd = NextCD(t)
	if cd and (not d.rep or t.fires < d.rep) then
		Set(t, at + cd, cd, d.cv or d.v)
		t.approx = not detected and t.det ~= nil
	else
		t.due = nil
	end
	local aft = d.after or (d.aft and d.aft[(t.n - 1) % #d.aft + 1])
	if aft then
		for k, off in pairs(aft) do
			local o = S.byK[k]
			if o and Active(o) then
				o.fires = 0
				Set(o, at + off, off, o.d.v)
				o.approx = not detected
			end
		end
	end
	if d.act then
		S.act[#S.act + 1] = { name = d.actn or (t.name .. " 진행"), icon = t.icon, due = at + d.act, tot = d.act, role = d.role }
	end
	if warn and d.w then
		local tag = d.tags and d.tags[(t.n - 1) % #d.tags + 1] or (type(d.w) == "string" and d.w or nil)
		local text = t.name .. (d.cnt and (" " .. t.n) or "")
		self:ScriptWarn(t, text, tag, d.wd or (d.big and 4 or 3.5), d.big, d.snd or d.big, unit)
	end
	if d.go then self:ScriptPhase(d.go, at) end
	self:LogSample((detected and "맞춤 " or "예정 ") .. (d.k or "?"))
	self.dirty = true
end

-- 보스 시전 하나를 막대에 맞춘다 → 맞춘 막대가 있으면 true
function M:ScriptMatch(ev, info)
	if not S.on then return false end
	local now = GetTime()
	if ev == "st" and S.mute and now < S.mute then return true end
	if info.cid and ev ~= "sty" and S.claimed and S.claimed[info.cid] then return false end
	local best, bestD
	for _, t in ipairs(S.t) do
		local d = t.d
		if t.det and Active(t) and (now - (t.lastDet or -1e9)) >= (d.lock or 3) then
			local ok = false
			for _, x in ipairs(t.det) do
				if Match(x, ev, info) then ok = true break end
			end
			if ok then
				local dist
				if t.due then
					local lo, hi = t.due, t.due + (t.v or 0)
					dist = info.at < lo and lo - info.at or (info.at > hi and info.at - hi or 0)
					if dist > (d.win or 7) and not d.any then dist = nil end
				elseif d.any then
					dist = 999
				end
				if dist and (not bestD or dist < bestD) then best, bestD = t, dist end
			end
		end
	end
	if not best then return false end
	if info.cid then
		S.claimed = S.claimed or {}
		S.claimed[info.cid] = true
	end
	self:LogCount("m")
	self:ScriptFire(best, info.at, true, true, info.unit)
	return true
end

-------------------------------------------------------------------------------
-- 보스 시전 받기 (Boss.lua 의 OnBossCast · 이벤트에서 부른다)
-------------------------------------------------------------------------------
local function SpellTarget(unit)
	if not UnitSpellTargetName then return nil end
	local ok, r = pcall(function() return UnitSpellTargetName(unit) ~= nil end)
	if ok then return r end
	return nil
end

local function HasTarget(unit)
	local ok, r = pcall(function() return UnitExists(unit .. "target") and true or false end)
	if ok then return plain(r) == true end
	return nil
end

local PW = { [0] = "mana", [1] = "rage", [3] = "energy" }
local function PowerOf(unit)
	local p
	pcall(function() p = plain(UnitPowerType(unit)) end)
	return p and PW[p]
end

local function Flags(c)
	local function b(v) return v == nil and "?" or (v and "1" or "0") end
	return "T" .. b(c.tg) .. "B" .. b(c.bt) .. (c.pw and ("@" .. c.pw) or "")
end

-- 시전 시작 · 정신 집중 시작 → true 면 FOA 타이머가 맡았으니 일반 시전 경고는 안 띄운다
function M:ScriptCastStart(unit, channel)
	if not S.on then return false end
	local now = GetTime()
	local g = S.lastStart
	-- 같은 시전이 boss1 · 대상 · 이름표로 같은 순간에 여러 번 온다
	if g and now - g.t < 0.25 and g.channel == (channel or false) then
		if channel then S.cast[unit] = nil else S.cast[unit] = g.c end
		return g.handled
	end
	if channel then
		local prev = S.cast[unit]
		local pre = prev and now - prev.t or nil
		if pre and pre > 6 then pre, prev = nil, nil end
		for u, x in pairs(S.cast) do if x == prev then S.cast[u] = nil end end
		S.cast[unit] = nil
		self:LogCount("ch")
		self:LogSample(string.format("집중 %s", pre and string.format("%.1f", pre) or "-"))
		local info = { at = prev and prev.t or now, pre = pre or 0, pw = PowerOf(unit), unit = unit, cid = prev and prev.id or nil }
		if prev then S.claimed = S.claimed or {}; S.claimed[prev.id] = nil end
		local m = self:ScriptMatch("ch", info)
		local handled = m or S.def.quiet or false
		S.lastStart = { t = now, channel = true, handled = handled }
		return handled
	end
	local prev = S.cast[unit]
	if prev and now - prev.t < 5 and not prev.done then
		-- 멈춤 없이 같은 시전이 다시 시작 (시전 막대만 새로)
		S.lastStart = { t = now, channel = false, c = prev, handled = prev.handled }
		return prev.handled
	end
	S.cid = (S.cid or 0) + 1
	local c = { t = now, id = S.cid, tg = SpellTarget(unit), bt = HasTarget(unit), pw = PowerOf(unit) }
	S.cast[unit] = c
	self:LogCount("st")
	self:LogSample("시작 " .. Flags(c))
	local m = self:ScriptMatch("st", { at = now, tg = c.tg, bt = c.bt, pw = c.pw, cid = c.id, unit = unit })
	c.handled = m or S.def.quiet or false
	S.lastStart = { t = now, channel = false, c = c, handled = c.handled }
	C_Timer.After(0.5, function()
		if not S.on or S.cid == nil then return end
		local bt5 = HasTarget(unit)
		M:ScriptMatch("st5", { at = c.t, tg = c.tg, bt = c.bt, bt5 = bt5, pw = c.pw, cid = c.id, unit = unit })
	end)
	return c.handled
end

-- 시전 끝 (성공 · 멈춤 · 끊김 · 정신 집중 끝)
function M:ScriptCastEnd(event, unit)
	if not S.on or not unit then return end
	local c = S.cast[unit]
	if not c then return end
	for u, x in pairs(S.cast) do if x == c then S.cast[u] = nil end end
	if event ~= "UNIT_SPELLCAST_SUCCEEDED" or c.done then return end
	c.done = true
	local ct = GetTime() - c.t
	self:LogCount("ok")
	self:LogSample(string.format("끝 %.2f %s", ct, Flags(c)))
	self:ScriptMatch("ok", { at = c.t, ct = ct, tg = c.tg, bt = c.bt, pw = c.pw, cid = c.id, unit = unit })
end

-- 보스 외침: 시전 시작 0.5초 안이면 그 시전에 붙은 외침
function M:ScriptYell()
	if not S.on then return end
	local g = S.lastStart
	local c = g and g.c
	if c and GetTime() - c.t < 0.5 then
		self:LogSample("외침")
		self:ScriptMatch("sty", { at = c.t, cid = c.id })
	end
end

-------------------------------------------------------------------------------
-- 0.1초마다: 미리 알림 · 예정 시간 넘기기 · 나에게 디버프
-------------------------------------------------------------------------------
function M:ScriptTick()
	if not S.on then return end
	local now = GetTime()
	for _, t in ipairs(S.t) do
		local d = t.d
		if t.due and Active(t) then
			local rem = t.due - now
			if d.pre and not t.preDone and rem <= d.pre and rem > -0.3 then
				t.preDone = true
				if d.w then
					local tag = d.tags and d.tags[t.n % #d.tags + 1] or (type(d.w) == "string" and d.w or nil)
					self:ScriptWarn(t, "곧 " .. t.name, tag, math.max(1.5, rem), false, false)
				end
			end
			local v = t.v or 0
			if t.det then
				if d.auto == false then
					if now >= t.due + v + (d.hold or 20) then t.due = nil; self.dirty = true end
				elseif now >= t.due + v + (t.grace or 2) then
					-- 보스 시전을 못 봤다 (이름표 밖 등) → 오차 가운데쯤 썼다고 보고 조용히 다음으로
					self:ScriptFire(t, t.due + v / 2, false, false)
				end
			elseif now >= t.due then
				-- 감지할 수 없는 기술: 예정 시간이 그 순간
				self:ScriptFire(t, t.due + v / 2, false, true)
			end
		end
	end
	if (S.nextAura or 0) <= now then
		S.nextAura = now + 0.2
		pcall(self.ScriptAuraCheck, self)
	end
end

-- 나에게 걸린 디버프 (C_UnitAuras.GetPlayerAuraBySpellID 가 알려 주면 경고 띠 · 소리는 AddAuraSound 가 따로)
function M:ScriptAuraCheck()
	local def = S.def
	local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
	if not (def and def.aura and get) then return end
	S.auraOn = S.auraOn or {}
	for i, a in ipairs(def.aura) do
		local ids = type(a[1]) == "table" and a[1] or { a[1] }
		local on
		for _, sp in ipairs(ids) do
			local ok, x = pcall(get, sp)
			if ok and x ~= nil then on = sp break end
		end
		if on and not S.auraOn[i] then
			S.auraOn[i] = true
			if a[3] ~= "tank" or S.role == nil or S.role == "TANK" then
				local fake = { d = { k = "aura" .. i }, icon = SpellIcon(on) }
				self:ScriptWarn(fake, "나에게: " .. (SpellName(on) or "디버프"), a[2], 3.5, a[3] == "run" or a[3] == "gtfo", false)
				self:LogSample("나에게 " .. on)
			end
		elseif not on then
			S.auraOn[i] = nil
		end
	end
end

-- 나에게 디버프가 걸리면 게임이 소리를 낸다 (한 번만 등록 · 전투 밖에서)
function M:ScriptAuraSounds()
	if self.auraSoundsDone or Ink.db.bossMod == false or Ink.db.bossAuraSound == false then return end
	local AU = C_UnitAuras
	local TRIG = Enum and Enum.UnitAuraSoundTrigger
	if not (AU and AU.AddAuraSound and TRIG and TRIG.Added ~= nil) then return end
	if InCombatLockdown() then return end
	if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
	self.auraSoundsDone = true
	local seen, n = {}, 0
	for _, def in pairs(ns.BossScript or {}) do
		for _, a in ipairs(def.aura or {}) do
			local ids = type(a[1]) == "table" and a[1] or { a[1] }
			for _, sp in ipairs(ids) do
				if not seen[sp] then
					seen[sp] = true
					local ok, id = pcall(AU.AddAuraSound, TRIG.Added, { unitToken = "player", spellID = sp,
						soundFileName = a[3] == "gtfo" and GTFO or ALERT, outputChannel = "Master", throttleSeconds = 2 })
					if ok and id then n = n + 1 end
				end
			end
		end
	end
	self.auraSoundCount = n
end

-------------------------------------------------------------------------------
-- 막대 그리기 (블리자드 타임라인이 비어 있을 때 · 매 프레임)
-------------------------------------------------------------------------------
local COL = { tank = "tank", add = "green", heal = "healer", big = "red", act = "gold" }

function M:ScriptRows()
	local rows = {}
	if not S.on then return rows end
	local now = GetTime()
	for _, t in ipairs(S.t) do
		local d = t.d
		if t.due and Active(t) and RoleOK(d) then
			local rem = t.due - now
			local label = t.name .. (d.cnt and (" " .. ((t.n or 0) + 1)) or "") .. (d.est and " (예상)" or "")
			rows[#rows + 1] = { name = label, icon = t.icon, rem = rem, tot = t.tot or 10, c = d.c or (d.big and "big") or nil, v = t.v or 0, d = d }
		end
	end
	for i = #S.act, 1, -1 do
		local a = S.act[i]
		local rem = a.due - now
		if rem <= 0 then
			table.remove(S.act, i)
		elseif RoleOK(a) then
			rows[#rows + 1] = { name = a.name, icon = a.icon, rem = rem, tot = a.tot, c = "act", act = true }
		end
	end
	table.sort(rows, function(a, b) return a.rem < b.rem end)
	return rows
end

function M:PaintScript()
	if not self.bars then return end
	local rows = self:ScriptRows()
	local SetColor, TimeText, Urgency = self.BarSetColor, self.BarTimeText, self.BarUrgency
	for i = 1, (self.MAX_BARS or #self.bars) do
		local b, r = self.bars[i], rows[i]
		if r then
			b.id = nil
			if b.sid ~= r.name then
				b.sid = r.name
				b.icon:SetTexture(r.icon)
				b.name:SetText(r.name)
			end
			local ck = COL[r.c] or "orange"
			if b.sck ~= ck then
				b.sck = ck
				local col = C[ck] or C.orange
				SetColor(b, col[1], col[2], col[3])
			end
			b.bar:SetMinMaxValues(0, r.tot)
			b.bar:SetValue(math.max(0, math.min(r.tot, r.rem)))
			local txt
			if r.rem > 0.05 then
				txt = TimeText(r.rem)
				if not r.act and (r.v or 0) >= 2 then txt = "~" .. txt end
			else
				txt = "곧"
			end
			if b.stxt ~= txt then b.stxt = txt; b.time:SetText(txt) end
			Urgency(b, r.act and 99 or r.rem)
			b:Show()
		else
			b.sid, b.sck, b.stxt = nil, nil, nil
			b:Hide()
		end
	end
	self:Header(rows[1] ~= nil)
end
