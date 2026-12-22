-- FOA UI · 전투 기록
--  1) 로그 사이트(Warcraft Logs)용: 공격대(설정하면 던전도)에 들어가면 게임 전투 기록(/combatlog)과
--     고급 전투 기록을 켠다. 로그 사이트는 게임이 쓰는 파일(WoW 폴더 _forever_/Logs/WoWCombatLog*.txt)만 받는다.
--     애드온은 그 파일을 만들거나 읽을 수 없고, 켜기 전 전투는 파일에 없다.
--  2) FOA 보관함: 보스 전투가 끝나면 블리자드 미터기 집계(C_DamageMeter)를 전투 밖에서 읽어
--     사람별 피해량 · 치유량 · 시간을 저장해 둔다 (InkUIDB.fightLog · /reload 나 접속 종료 때 파일에 써짐).
--     게임이 아직 들고 있는 이번 접속의 지난 전투(보스 이름과 같은 것 · 90초 넘은 것)도 처음 한 번 건져 둔다.
--     로그 사이트에 올릴 수는 없지만 기록을 남기고, 채팅용 글로 복사할 수 있다.
--  열기: /전투기록 · /foalog · 미터기 제목 메뉴 "지난 전투 기록"

local _, ns = ...
local Ink = ns.Ink
local M = Ink:Module("FightLog")
local F, C = Ink.font, Ink.c
local plain, issecret = Ink.plain, Ink.issecret

local MAX = 300
local DMT = type(Enum) == "table" and type(Enum.DamageMeterType) == "table" and Enum.DamageMeterType or {}
local T_DMG, T_HEAL = DMT.DamageDone or 0, DMT.HealingDone or 2

local function Say(msg) print("|cffFFF468FOA|r " .. msg) end

-------------------------------------------------------------------------------
-- 1) 게임 전투 기록 자동 켜기
-------------------------------------------------------------------------------
local function IsLogging()
	if C_ChatInfo and C_ChatInfo.IsLoggingCombat then
		local ok, on, adv = pcall(C_ChatInfo.IsLoggingCombat)
		if ok then return on, adv end
	end
	if LoggingCombat then local ok, on = pcall(LoggingCombat); if ok then return on end end
end

function M:AutoLog()
	local inInst, kind = IsInInstance()
	local want = inInst and ((kind == "raid" and Ink.db.autoLog ~= false) or (kind == "party" and Ink.db.autoLogParty))
	if not want then
		-- FOA 가 켠 기록은 인스턴스를 나오면 끈다 (파일이 쓸데없이 커지지 않게)
		if self.started and not inInst and LoggingCombat then
			pcall(LoggingCombat, false)
			self.started = nil
			Say("인스턴스를 나와서 전투 기록을 껐어요.")
		end
		return
	end
	if C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("advancedCombatLogging") ~= "1" and not InCombatLockdown() then
		pcall(C_CVar.SetCVar, "advancedCombatLogging", "1")
	end
	if IsLogging() then return end
	if LoggingCombat and pcall(LoggingCombat, true) and IsLogging() then
		self.started = true
		Say("전투 기록을 켰어요 · 로그 사이트에 올릴 파일: WoW 폴더 › _forever_ › Logs › WoWCombatLog")
	else
		Say("전투 기록을 켜지 못했어요 · 채팅창에 |cffFFF468/combatlog|r 를 쳐 주세요.")
	end
end

-------------------------------------------------------------------------------
-- 2) 보스 전투 요약 보관
-------------------------------------------------------------------------------
local function DB()
	Ink.db.fightLog = Ink.db.fightLog or {}
	return Ink.db.fightLog
end

local function Session(id, t)
	if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromID) then return end
	local ok, s = pcall(C_DamageMeter.GetCombatSessionFromID, id, t)
	if ok and type(s) == "table" then return s end
end

-- 같은 전투를 두 번 넣지 않게: 이름 · 시간 · 총 피해
local function Sig(e) return (e.name or "?") .. "|" .. (e.dur or 0) .. "|" .. (e.total or 0) end

function M:Snapshot(sid, meta)
	if InCombatLockdown() then return end
	local dmg = Session(sid, T_DMG)
	if not dmg then return end
	local heal = Session(sid, T_HEAL)
	local rows, by = {}, {}
	local function add(s, field)
		for _, src in ipairs(s and s.combatSources or {}) do
			local name, amt = plain(src.name), plain(src.totalAmount)
			if type(name) == "string" and name ~= "" and type(amt) == "number" then
				local r = by[name]
				if not r then
					r = { n = name, c = plain(src.classFilename), me = plain(src.isLocalPlayer) and true or nil }
					by[name] = r
					rows[#rows + 1] = r
				end
				r[field] = math.floor(amt + 0.5)
			end
		end
	end
	add(dmg, "d")
	add(heal, "h")
	if #rows == 0 then return end
	local total = 0
	for _, r in ipairs(rows) do total = total + (r.d or 0) end
	table.sort(rows, function(a, b) return (a.d or 0) > (b.d or 0) end)
	local dur = plain(dmg.durationSeconds)
	local zone, _, diff = GetInstanceInfo()
	local e = {
		t = meta.t or time(), name = meta.name, enc = meta.enc, ok = meta.ok, salvaged = meta.salvaged,
		dur = type(dur) == "number" and math.floor(dur + 0.5) or meta.dur, total = total,
		zone = plain(zone), diff = plain(diff), size = meta.size, rows = rows,
	}
	local sig = Sig(e)
	local db = DB()
	for i = math.max(1, #db - 40), #db do if db[i] and Sig(db[i]) == sig then return end end
	db[#db + 1] = e
	while #db > MAX do table.remove(db, 1) end
	if self.frame and self.frame:IsShown() then self:Paint() end
	return e
end

local function Sessions()
	if not (C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions) then return {} end
	local ok, list = pcall(C_DamageMeter.GetAvailableCombatSessions)
	return ok and type(list) == "table" and list or {}
end

-- 보스 이름 모음 (지난 전투 건질 때)
local function BossNames()
	local t = {}
	local R = ns.RaidBossData
	for _, r in ipairs(R and R.raids or {}) do
		for _, b in ipairs(r.bosses or {}) do
			if b.ko then t[b.ko] = true end
			if b.enc then t[b.enc] = true end
			if b.en then t[b.en] = true end
		end
	end
	for _, d in ipairs(ns.FOREVER_LOOT and ns.FOREVER_LOOT.list or {}) do
		for _, b in ipairs(d.bosses or {}) do if b[1] then t[b[1]] = true end end
	end
	return t
end

-- 보스 전투가 끝나면: 전투 밖이 된 뒤 가장 최근 집계(이름이 같으면 그것)를 저장
function M:OnEncounterEnd(enc, name, diff, size, ok)
	self.pending = { enc = plain(enc), name = plain(name), ok = plain(ok) == 1, size = plain(size), t = time() }
	self:TrySave()
end

function M:TrySave()
	local p = self.pending
	if not p or InCombatLockdown() then return end
	C_Timer.After(1.5, function()
		if self.pending ~= p or InCombatLockdown() then return end
		self.pending = nil
		-- 이름이 같은 것 중 가장 최근(번호가 큰) 것 · 없으면 그냥 가장 최근 것
		local named, latest
		for _, s in ipairs(Sessions()) do
			local sid, sname = plain(s.sessionID), plain(s.name)
			if type(sid) == "number" then
				if not latest or sid > latest then latest = sid end
				if p.name and sname == p.name and (not named or sid > named) then named = sid end
			end
		end
		if not (named or latest) then return end
		local e = self:Snapshot(named or latest, p)
		if e then
			local me
			for i, r in ipairs(e.rows) do if r.me then me = i end end
			if me and e.dur and e.dur > 0 then
				Say(string.format("%s %s · FOA 전투 기록에 저장 (내 피해 %d위 · 초당 %s) · /전투기록",
					e.name or "전투", e.ok and "처치" or "전멸", me, M.Num((e.rows[me].d or 0) / e.dur)))
			end
		end
	end)
end

-- 이번 접속의 지난 전투 건지기 (보스 이름과 같은 것 · 90초 넘는 것)
function M:Salvage()
	if InCombatLockdown() then return end
	local names = BossNames()
	local n = 0
	for _, s in ipairs(Sessions()) do
		local sid, sname, dur = plain(s.sessionID), plain(s.name), plain(s.durationSeconds)
		if type(sid) == "number" and ((sname and names[sname]) or (type(dur) == "number" and dur >= 90)) then
			if self:Snapshot(sid, { name = sname, salvaged = true, t = time() }) then n = n + 1 end
		end
	end
	if n > 0 then Say(n .. "개의 지난 전투를 FOA 전투 기록에 건져 뒀어요 · /전투기록") end
end

-------------------------------------------------------------------------------
-- 보기 창
-------------------------------------------------------------------------------
function M.Num(v)
	v = tonumber(v) or 0
	if v >= 1e6 then return string.format("%.2fm", v / 1e6) end
	if v >= 1e4 then return string.format("%.1fk", v / 1e3) end
	return tostring(math.floor(v + 0.5))
end
local Num = M.Num
local function Clock(sec)
	sec = math.floor(tonumber(sec) or 0)
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end
local function ClassRGB(c)
	local col = c and (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(c) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]))
	if col then return col.r, col.g, col.b end
	return 0.85, 0.85, 0.85
end

local LW, LIST_ROWS, ROWS = 268, 14, 20
function M:Build()
	local f = CreateFrame("Frame", "FOAFightLog", Ink.root)
	f:SetSize(820, 500)
	f:SetPoint("CENTER")
	f:SetFrameStrata("HIGH")
	f:SetClampedToScreen(true)
	f:Hide()
	f.bg = Ink:Round(f, "BACKGROUND", false, false)
	f.bg:SetAllPoints()
	f.bg:SetVertexColor(0.04, 0.045, 0.06, 0.97)
	f.bd = Ink:Round(f, "BORDER", false, true)
	f.bd:SetAllPoints()
	f.bd:SetVertexColor(1, 1, 1, 0.08)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	tinsert(UISpecialFrames, "FOAFightLog")

	f.eyebrow = Ink:Text(f, F.semi, 10, C.accent, "LEFT")
	f.eyebrow:SetPoint("TOPLEFT", 20, -16)
	f.eyebrow:SetText("FIGHT LOG")
	f.title = Ink:Text(f, F.bold, 18, C.text, "LEFT")
	f.title:SetPoint("TOPLEFT", f.eyebrow, "BOTTOMLEFT", 0, -4)
	f.title:SetText("FOA 전투 기록")
	f.sub = Ink:Text(f, F.sans, 11, C.muted, "LEFT")
	f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
	f.sub:SetWidth(780)

	local function Btn(text, w, fn)
		local b = CreateFrame("Button", nil, f)
		b:SetSize(w, 24)
		b.bg = Ink:Round(b, "BACKGROUND", true, false)
		b.bg:SetAllPoints()
		b.bg:SetVertexColor(1, 1, 1, 0.06)
		b.t = Ink:Text(b, F.semi, 11, C.soft, "CENTER")
		b.t:SetPoint("CENTER")
		b.t:SetText(text)
		b:SetScript("OnEnter", function() b.bg:SetVertexColor(1, 1, 1, 0.12) end)
		b:SetScript("OnLeave", function() b.bg:SetVertexColor(1, 1, 1, 0.06) end)
		b:SetScript("OnClick", fn)
		return b
	end
	f.close = Btn("닫기", 56, function() f:Hide() end)
	f.close:SetPoint("TOPRIGHT", -16, -16)
	f.copy = Btn("글로 복사", 76, function() M:ShowCopy() end)
	f.copy:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
	f.del = Btn("이 기록 지우기", 96, function() M:Delete() end)
	f.del:SetPoint("RIGHT", f.copy, "LEFT", -6, 0)

	-- 왼쪽: 전투 목록
	f.list = {}
	for i = 1, LIST_ROWS do
		local b = CreateFrame("Button", nil, f)
		b:SetSize(LW, 26)
		b:SetPoint("TOPLEFT", 16, -84 - (i - 1) * 28)
		b.bg = Ink:Round(b, "BACKGROUND", true, false)
		b.bg:SetAllPoints()
		b.a = Ink:Text(b, F.semi, 12, C.text, "LEFT")
		b.a:SetPoint("LEFT", 10, 5)
		b.a:SetWidth(LW - 70)
		b.a:SetWordWrap(false)
		b.b = Ink:Text(b, F.sans, 10, C.muted, "LEFT")
		b.b:SetPoint("LEFT", 10, -7)
		b.r = Ink:Text(b, F.semi, 11, C.soft, "RIGHT")
		b.r:SetPoint("RIGHT", -10, 0)
		b:SetScript("OnClick", function(self) M.sel = self.idx; M:Paint() end)
		b:SetScript("OnEnter", function(self) if self.idx ~= M.sel then self.bg:SetVertexColor(1, 1, 1, 0.07) end end)
		b:SetScript("OnLeave", function() M:Paint() end)
		f.list[i] = b
	end
	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, d)
		local x = GetCursorPosition() / f:GetEffectiveScale() - f:GetLeft()
		if x < LW + 24 then
			M.lofs = math.max(0, (M.lofs or 0) - d * 3)
		else
			M.tofs = math.max(0, (M.tofs or 0) - d * 3)
		end
		M:Paint()
	end)
	f.empty = Ink:Text(f, F.sans, 12, C.muted, "LEFT")
	f.empty:SetPoint("TOPLEFT", 24, -92)
	f.empty:SetWidth(LW - 16)

	-- 오른쪽: 표
	local X = LW + 36
	f.head = Ink:Text(f, F.bold, 15, C.text, "LEFT")
	f.head:SetPoint("TOPLEFT", X, -84)
	f.meta = Ink:Text(f, F.sans, 11, C.muted, "LEFT")
	f.meta:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -3)
	local cols = { { "#", 22, "RIGHT" }, { "이름", 150, "LEFT" }, { "피해량", 74, "RIGHT" }, { "초당 피해", 74, "RIGHT" },
		{ "치유량", 74, "RIGHT" }, { "초당 치유", 74, "RIGHT" } }
	f.cols = cols
	local hx = X
	for _, c in ipairs(cols) do
		local t = Ink:Text(f, F.semi, 10, C.muted, c[3])
		t:SetPoint("TOPLEFT", hx, -124)
		t:SetWidth(c[2])
		t:SetText(c[1])
		hx = hx + c[2] + 8
	end
	f.rows = {}
	for i = 1, ROWS do
		local r = CreateFrame("Frame", nil, f)
		r:SetSize(hx - X, 17)
		r:SetPoint("TOPLEFT", X, -140 - (i - 1) * 17)
		r.bar = r:CreateTexture(nil, "BACKGROUND")
		r.bar:SetPoint("TOPLEFT", 30, -1)
		r.bar:SetHeight(15)
		r.bar:SetColorTexture(1, 1, 1, 0.08)
		r.c = {}
		local cx = 0
		for j, c in ipairs(cols) do
			local t = Ink:Text(r, j == 2 and F.semi or F.sans, 11, C.soft, c[3])
			t:SetPoint("LEFT", cx, 0)
			t:SetWidth(c[2])
			t:SetWordWrap(false)
			r.c[j] = t
			cx = cx + c[2] + 8
		end
		f.rows[i] = r
	end
	f.foot = Ink:Text(f, F.sans, 10, C.muted, "LEFT")
	f.foot:SetPoint("BOTTOMLEFT", 20, 14)
	f.foot:SetWidth(780)
	f.foot:SetText("로그 사이트에 올릴 파일은 게임이 써요: WoW 폴더 › _forever_ › Logs › WoWCombatLog (공격대에 들어가면 FOA 가 기록을 켜요) · 이 창은 FOA 가 따로 보관한 요약이라 올릴 수는 없어요 · 휠: 목록 / 표 넘기기")
	self.frame = f
	return f
end

function M:Paint()
	local f = self.frame
	if not f then return end
	local db = DB()
	local n = #db
	f.sub:SetText(n > 0 and (n .. "개 보관 · 최근 것이 위 · 최대 " .. MAX .. "개") or "아직 저장된 전투가 없어요")
	-- 목록 (최근이 위)
	self.lofs = math.min(self.lofs or 0, math.max(0, n - LIST_ROWS))
	if not self.sel or not db[self.sel] then self.sel = n > 0 and n or nil end
	for i, b in ipairs(f.list) do
		local idx = n - (self.lofs + i - 1)
		local e = db[idx]
		b:SetShown(e ~= nil)
		if e then
			b.idx = idx
			b.a:SetText((e.name or "전투") .. (e.salvaged and " |cff8A93A3(건짐)|r" or ""))
			local res = e.ok == true and "|cff7FD98A처치|r" or (e.ok == false and e.enc and "|cffFF8C7E전멸|r" or "")
			b.b:SetText(date("%m/%d %H:%M", e.t or 0) .. "  " .. Clock(e.dur) .. "  " .. res)
			local mine
			for _, r in ipairs(e.rows or {}) do if r.me then mine = r end end
			b.r:SetText(mine and e.dur and e.dur > 0 and Num((mine.d or 0) / e.dur) or "")
			if idx == self.sel then b.bg:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.16)
			else b.bg:SetVertexColor(1, 1, 1, 0.03) end
		end
	end
	f.empty:SetShown(n == 0)
	f.empty:SetText("보스 전투가 끝나면 여기 쌓여요.\n이번 접속에서 지난 전투가 게임에 남아 있으면 처음 열 때 건져 둬요.")
	-- 표
	local e = self.sel and db[self.sel]
	f.del:SetShown(e ~= nil)
	f.copy:SetShown(e ~= nil)
	if not e then
		f.head:SetText("")
		f.meta:SetText("")
		for _, r in ipairs(f.rows) do r:Hide() end
		return
	end
	f.head:SetText(e.name or "전투")
	local bits = { date("%Y-%m-%d %H:%M", e.t or 0), Clock(e.dur) }
	if e.ok == true then bits[#bits + 1] = "처치" elseif e.ok == false and e.enc then bits[#bits + 1] = "전멸" end
	if e.zone then bits[#bits + 1] = e.zone end
	bits[#bits + 1] = "총 피해 " .. Num(e.total)
	f.meta:SetText(table.concat(bits, " · "))
	local rows = e.rows or {}
	self.tofs = math.min(self.tofs or 0, math.max(0, #rows - ROWS))
	local top = rows[1] and rows[1].d or 1
	local dur = (e.dur and e.dur > 0) and e.dur or nil
	for i, r in ipairs(f.rows) do
		local p = rows[self.tofs + i]
		r:SetShown(p ~= nil)
		if p then
			local cr, cg, cb = ClassRGB(p.c)
			r.c[1]:SetText(self.tofs + i)
			r.c[2]:SetText(p.n:gsub("%-.*", ""))
			r.c[2]:SetTextColor(cr, cg, cb)
			r.c[3]:SetText(p.d and Num(p.d) or "")
			r.c[4]:SetText(p.d and dur and Num(p.d / dur) or "")
			r.c[5]:SetText(p.h and Num(p.h) or "")
			r.c[6]:SetText(p.h and dur and Num(p.h / dur) or "")
			local w = (top > 0 and (p.d or 0) / top or 0) * 140
			r.bar:SetWidth(math.max(1, w))
			r.bar:SetColorTexture(cr, cg, cb, p.me and 0.35 or 0.16)
		end
	end
end

function M:Text(e)
	local dur = (e.dur and e.dur > 0) and e.dur or 1
	local lines = { string.format("[FOA] %s %s %s (%s)", date("%m/%d", e.t or 0), e.name or "전투",
		e.ok == true and "처치" or (e.ok == false and e.enc and "전멸" or ""), Clock(e.dur)) }
	for i, r in ipairs(e.rows or {}) do
		if i > 10 then break end
		lines[#lines + 1] = string.format("%d. %s %s (%s)", i, r.n:gsub("%-.*", ""), Num(r.d or 0), Num((r.d or 0) / dur))
	end
	return table.concat(lines, "\n")
end

function M:ShowCopy()
	local e = self.sel and DB()[self.sel]
	if not e then return end
	local f = self.frame
	if not f.box then
		local b = CreateFrame("Frame", nil, f)
		b:SetSize(380, 260)
		b:SetPoint("CENTER")
		b:SetFrameLevel(f:GetFrameLevel() + 20)
		b.bg = Ink:Round(b, "BACKGROUND", false, false)
		b.bg:SetAllPoints()
		b.bg:SetVertexColor(0.06, 0.065, 0.085, 0.99)
		b:EnableMouse(true)
		local eb = CreateFrame("EditBox", nil, b)
		eb:SetMultiLine(true)
		eb:SetFontObject(ChatFontNormal)
		eb:SetPoint("TOPLEFT", 14, -30)
		eb:SetPoint("BOTTOMRIGHT", -14, 14)
		eb:SetAutoFocus(false)
		eb:SetScript("OnEscapePressed", function() b:Hide() end)
		b.eb = eb
		b.t = Ink:Text(b, F.semi, 11, C.muted, "LEFT")
		b.t:SetPoint("TOPLEFT", 14, -10)
		b.t:SetText("Ctrl+C 로 복사 · Esc 닫기")
		f.box = b
	end
	f.box.eb:SetText(self:Text(e))
	f.box:Show()
	f.box.eb:SetFocus()
	f.box.eb:HighlightText()
end

function M:Delete()
	local db = DB()
	if self.sel and db[self.sel] then table.remove(db, self.sel) end
	self.sel = nil
	self:Paint()
end

function M:Toggle()
	local f = self.frame or self:Build()
	if f:IsShown() then f:Hide() return end
	if not self.salvaged then self.salvaged = true; pcall(self.Salvage, self) end
	self.sel, self.lofs, self.tofs = nil, 0, 0
	f:Show()
	self:Paint()
end

function M:Init()
	local e = CreateFrame("Frame")
	for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ENCOUNTER_END", "PLAYER_REGEN_ENABLED" }) do
		pcall(e.RegisterEvent, e, ev)
	end
	e:SetScript("OnEvent", function(_, ev, ...)
		if ev == "ENCOUNTER_END" then
			pcall(M.OnEncounterEnd, M, ...)
		elseif ev == "PLAYER_REGEN_ENABLED" then
			pcall(M.TrySave, M)
		else
			C_Timer.After(3, function() pcall(M.AutoLog, M) end)
			-- 접속 · /reload 뒤 한 번: 게임에 남은 지난 보스 전투 건지기
			if ev == "PLAYER_ENTERING_WORLD" and not M.salvaged then
				C_Timer.After(6, function()
					if M.salvaged or InCombatLockdown() then return end
					M.salvaged = true
					pcall(M.Salvage, M)
				end)
			end
		end
	end)
	SLASH_FOAFIGHTLOG1 = "/전투기록"
	SLASH_FOAFIGHTLOG2 = "/foalog"
	SlashCmdList.FOAFIGHTLOG = function() M:Toggle() end
end
