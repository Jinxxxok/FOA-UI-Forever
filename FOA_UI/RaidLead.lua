-- FOA UI · 공대장 도구 (0.67.0)
--  시안 E(맥락형) + D(공략 저널) + B(공대 구성, 0.68.0) + C(원형 퀵메뉴, 0.68.0) + 공대 쿨 (0.69.0)
--   · 공대장 줄: 화면 위 가운데 얇은 줄 — 바닥 징표 8 (왼쪽 클릭 설치 · 오른쪽 클릭 지우기 · Shift+클릭 대상 머리 징표)
--                · 모두 지우기 · 전투 준비 · 풀 카운트 · 경보 · 공략 저널. 공대장/부공대장(파티는 파티장)일 때만.
--   · 경보 입력: 줄의 "경보"나 단축키 → 아래로 입력칸 + 빠른 콜. Enter = 공격대 경보 (권한이 없으면 공격대 채팅)
--                채팅창에 /경보 를 칠 필요가 없다. 위/아래 화살표로 보냈던 문구.
--   · 전투 준비 요약: 준비 N/M · 안 됨 · 대기 · 음식 · 영약 없는 사람 수
--   · 공대원 템렙: FOA 쓰는 사람끼리 평균 템렙 · 마부 빠진 칸 · 최저 내구도를 자동으로 주고받고(FOAIL),
--                  나머지는 가까이 있을 때 살펴보기로 읽는다 → 공대 칸 왼쪽 아래(전투 밖) · 툴팁 · 저널 장비 탭
--   · 보스 툴팁: 공격대 우두머리에 마우스를 올리면 핵심 콜 3줄
--   · 공략 저널 (/공략): 세 공격대 23 우두머리 · 단계 · 기술 · 콜(누르면 경보) · 우리 공대 배정(지금 공대원으로 자동) · 장비
--  보안: 바닥 징표는 보안 버튼이라 전투 중에도 클릭 · 단축키가 된다. 왼쪽 = 보안 매크로 /cwm N + /wm N (이미 깔렸으면 옮기기)
--        unit 속성은 두지 않는다 (대상이 없으면 보안 버튼이 클릭을 버림 → 0.72.1 전엔 대상 없을 때 안 눌렸다)
--        줄을 보이고 숨기는 것은 전투 밖에서만 (전투 중 바뀌면 전투가 끝난 뒤).
--  포에버는 전투 중 보스 체력 · 기술 이름을 비공개로 보내서, 체력 단계 자동 경보는 하지 않는다 (콜은 버튼으로 보낸다).

local _, ns = ...
local Ink = ns.Ink
local M = Ink:Module("RaidLead")
local F, C = Ink.font, Ink.c
local plain = Ink.plain
local issecret = issecretvalue or function() return false end

-- 바닥 징표 1~8 (블리자드 순서) → 머리 징표 번호 · 이름
local WM = {
	{ rt = 6, name = "네모 (파랑)" }, { rt = 4, name = "세모 (초록)" }, { rt = 3, name = "마름모 (보라)" },
	{ rt = 7, name = "가위표 (빨강)" }, { rt = 1, name = "별 (노랑)" }, { rt = 2, name = "동그라미 (주황)" },
	{ rt = 5, name = "달 (은색)" }, { rt = 8, name = "해골 (흰색)" },
}
local RT_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local QUICK = { "모여", "흩어져", "멈춰", "쿨 써요", "탱 교대", "뒤로", "준비되면 풀" }
local PREFIX = "FOAIL"

M.gear = {}      -- [이름] = { ilvl, miss, dur, t, src }
M.history = {}   -- 보낸 경보 문구 (최근 20)

-------------------------------------------------------------------------------
-- 공통
-------------------------------------------------------------------------------
local function Units()
	local t = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do t[#t + 1] = "raid" .. i end
	else
		t[1] = "player"
		for i = 1, GetNumSubgroupMembers() do t[#t + 1] = "party" .. i end
	end
	return t
end

local function NameOf(unit)
	local ok, n = pcall(GetUnitName, unit, true)
	n = ok and plain(n)
	return type(n) == "string" and n ~= "" and n or nil
end

local function ClassOf(unit)
	local ok, _, c = pcall(UnitClass, unit)
	c = ok and plain(c)
	return type(c) == "string" and c or nil
end

local function Colored(name, class)
	return "|cff" .. Ink.ClassHex(class) .. (name:gsub("%-.*$", "")) .. "|r"
end

local function IsLead()
	if IsInRaid() then
		return plain(UnitIsGroupLeader("player")) == true or plain(UnitIsGroupAssistant("player")) == true
	end
	return IsInGroup() and plain(UnitIsGroupLeader("player")) == true
end

local function Chat(msg, chan)
	local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	if not fn then return false end
	return pcall(fn, msg, chan)
end

local function Tip(self, title, lines)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -6)
	GameTooltip:AddLine(title, 1, 1, 1)
	for _, l in ipairs(lines or {}) do Ink.TipLine(GameTooltip, l, C.soft[1], C.soft[2], C.soft[3]) end
	GameTooltip:Show()
end

local function KeyOf(binding)
	local k = GetBindingKey and GetBindingKey(binding)
	return k and GetBindingText and GetBindingText(k, "KEY_") or k
end

-- 둥근 바탕 + 글자(+아이콘) 버튼
local function Pill(parent, w, h, text, icon, col, bgA)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	b.bg = Ink:Round(b, "BACKGROUND", true, false)
	b.bg:SetAllPoints()
	col = col or C.text
	b.baseA = bgA or 0
	b.bg:SetVertexColor(col[1], col[2], col[3], b.baseA)
	local x = 0
	if icon then
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetTexture(Ink.icon(icon))
		b.icon:SetSize(13, 13)
		b.icon:SetVertexColor(col[1], col[2], col[3])
		x = text and 8 or 0
	end
	if text then
		b.label = Ink:Text(b, F.bold, 12, col, "CENTER")
		b.label:SetText(text)
		if icon then
			b.icon:SetPoint("RIGHT", b.label, "LEFT", -5, 0)
			b.label:SetPoint("CENTER", x, 0)
		else
			b.label:SetPoint("CENTER", 0, 0)
		end
	elseif icon then
		b.icon:SetPoint("CENTER")
	end
	b:SetScript("OnEnter", function(self) self.bg:SetVertexColor(col[1], col[2], col[3], math.max(self.baseA, 0.10) + 0.06) end)
	b:HookScript("OnLeave", function(self) self.bg:SetVertexColor(col[1], col[2], col[3], self.baseA); GameTooltip:Hide() end)
	return b
end

-------------------------------------------------------------------------------
-- 공략 자료
-------------------------------------------------------------------------------
function M:Index()
	if self.byKey then return end
	self.byKey, self.byNpc, self.raidOf = {}, {}, {}
	for _, r in ipairs(ns.RaidBossData and ns.RaidBossData.raids or {}) do
		for i, b in ipairs(r.bosses) do
			b.idx = i
			self.byKey[b.key] = b
			self.raidOf[b.key] = r
			if b.npc and b.npc > 0 then self.byNpc[b.npc] = b end
			for _, n in ipairs(b.npcs or {}) do self.byNpc[n] = b end
		end
	end
end

-- 이름 (한국어): 보스 = 게임 자료의 한국어 이름(ko) · 기술 = 게임 주문 이름(ko, 없으면 영어)
--  게임 자료에 한국어가 없는 NPC(가시 의회 넷 등)는 게임에 물어 본 이름 → 못 받으면 영어
local npcNames = {}
local function NpcName(id)
	if type(id) ~= "number" or id <= 0 then return end
	local v = npcNames[id]
	if v then return v end
	local db = Ink.db
	local loc = GetLocale and GetLocale() or "?"
	if db then
		db.npcNames = db.npcNames or {}
		if db.npcNames.loc ~= loc then db.npcNames = { loc = loc } end
		if db.npcNames[id] then npcNames[id] = db.npcNames[id] return db.npcNames[id] end
	end
	if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
		local ok, data = pcall(C_TooltipInfo.GetHyperlink, "unit:Creature-0-0-0-0-" .. id .. "-0000000000")
		local line = ok and type(data) == "table" and type(data.lines) == "table" and data.lines[1]
		local t = type(line) == "table" and type(line.leftText) == "string" and plain(line.leftText) or nil
		if type(t) == "string" and t ~= "" and not issecret(t) and not t:find("Creature%-") and t ~= _G.UNKNOWNOBJECT and t ~= _G.UNKNOWN then
			npcNames[id] = t
			if db then db.npcNames[id] = t end
			return t
		end
	end
end
function M.BossName(b)
	if not b then return "" end
	return b.ko or NpcName(b.npc) or b.en or ""
end
function M.MechName(m)
	if m.npc then local n = NpcName(m.npc); if n then return n end end
	return m.ko or m.name or ""
end
local BossName, MechName = M.BossName, M.MechName

function M:RaidByKey(key)
	for _, r in ipairs(ns.RaidBossData and ns.RaidBossData.raids or {}) do
		if r.key == key then return r end
	end
end

-- 지금 들어와 있는 공격대 (FOA 던전 화면이 알아본 곳 · 오닉시아는 인스턴스 번호로도)
function M:HereRaid()
	local D = Ink.modules.Dungeon
	local key = D and D.hereKey
	if key and self:RaidByKey(key) then return key end
	local ok, name, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
	if ok then
		if plain(id) == 249 then return "onyxia" end
		name = plain(name)
		if type(name) == "string" then
			if name:find("하이잘 정상") or name:find("Hyjal Summit") then return "hyjal" end
			if name:find("지하") or name:find("Barrow") then return "barrow" end
			if name:find("오닉시아") or name:find("Onyxia") then return "onyxia" end
		end
	end
end

function M:BossOfUnit(unit)
	self:Index()
	local ok, guid = pcall(UnitGUID, unit)
	guid = ok and plain(guid)
	if type(guid) ~= "string" then return nil end
	local kind, _, _, _, _, id = strsplit("-", guid)
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return self.byNpc[tonumber(id) or 0]
end

-- 빠른 콜 · 저널이 기본으로 보여 줄 우두머리: 대상 → 저널에서 고른 것
function M:CurrentBoss()
	local b = UnitExists("target") and self:BossOfUnit("target")
	if b then return b end
	local sel = Ink.db.leadSel
	return sel and self.byKey and self.byKey[sel.boss]
end

-------------------------------------------------------------------------------
-- 경보 보내기
-------------------------------------------------------------------------------
function M:Say(msg)
	if type(msg) ~= "string" then return end
	msg = msg:gsub("^%s+", ""):gsub("%s+$", "")
	if msg == "" then return end
	for i = #self.history, 1, -1 do if self.history[i] == msg then table.remove(self.history, i) end end
	table.insert(self.history, msg)
	while #self.history > 20 do table.remove(self.history, 1) end
	local chan
	if IsInRaid() then
		chan = IsLead() and "RAID_WARNING" or "RAID"
	elseif IsInGroup() then
		chan = "PARTY"
	end
	if chan then
		Chat(msg, chan)
	elseif RaidNotice_AddMessage and RaidWarningFrame then
		-- 혼자일 때: 내 화면에만 미리 보기
		RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.28, b = 0 })
	end
end

-------------------------------------------------------------------------------
-- 공대장 줄
-------------------------------------------------------------------------------
local MB, PAD = 30, 5

-- 바닥 징표 버튼 속성: 왼쪽 = 이미 깔려 있으면 지우고 다시 (옮기기) · 오른쪽 = 지우기
--  게임의 바닥 징표 설치는 이미 깔린 번호에는 아무 일도 안 해서 (블리자드 공대 관리자도 지우고 다시 깐다)
--  왼쪽은 보안 매크로 /cwm N + /wm N (한국어 클라이언트에도 있는 명령)
local function SetMarkerAttrs(b, i)
	b:SetAttribute("type1", "macro")
	b:SetAttribute("macrotext1", "/cwm " .. i .. "\n/wm " .. i)
	b:SetAttribute("type2", "worldmarker")
	b:SetAttribute("marker2", i)
	b:SetAttribute("action2", "clear")
end
M.SetMarkerAttrs = SetMarkerAttrs

local function MarkerButton(parent, i)
	local w = WM[i]
	local b = CreateFrame("Button", "FOALeadMark" .. i, parent, "SecureActionButtonTemplate")
	b:SetSize(MB, MB)
	-- 누름 · 뗌 둘 다 받고, 어느 쪽에 실행할지는 누르는 순간의 게임 설정(키 누를 때 실행)으로 블리자드 쪽이 고른다
	b:RegisterForClicks("AnyUp", "AnyDown")
	SetMarkerAttrs(b, i)
	b:SetAttribute("shift-type1", "raidtarget")
	b:SetAttribute("shift-marker1", w.rt)
	b:SetAttribute("shift-action1", "toggle")
	-- unit 은 두지 않는다: 보안 버튼은 unit 이 있는데 그 대상이 없으면 클릭을 통째로 버린다
	--  (예전엔 unit = target 이라 대상이 없으면 바닥 징표가 안 눌렸다). 머리 징표는 unit 이 없으면 알아서 target.
	b.hl = Ink:Round(b, "BACKGROUND", true, false)
	b.hl:SetAllPoints()
	b.hl:SetVertexColor(1, 1, 1, 0)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetTexture(RT_TEX .. w.rt)
	b.icon:SetSize(17, 17)
	b.icon:SetPoint("CENTER", 0, 1)
	b.dot = b:CreateTexture(nil, "OVERLAY")
	b.dot:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
	b.dot:SetSize(10, 2)
	b.dot:SetPoint("BOTTOM", 0, 2)
	b.dot:Hide()
	b:SetScript("OnEnter", function(self)
		self.hl:SetVertexColor(1, 1, 1, 0.08)
		local k = KeyOf("CLICK FOALeadMark" .. i .. ":LeftButton")
		Tip(self, "바닥 징표 · " .. w.name, {
			M.markersOff and "|cffFF8C7E이 지역은 게임이 바닥 징표를 막아 둬요|r" or "왼쪽 클릭: 설치 (바닥을 찍기 · 이미 있으면 옮기기)",
			"오른쪽 클릭: 지우기", "Shift+클릭: 대상 머리 징표",
			k and ("단축키 " .. k) or "단축키: 키 설정 > FOA UI" })
	end)
	b:SetScript("OnLeave", function(self) self.hl:SetVertexColor(1, 1, 1, 0); GameTooltip:Hide() end)
	return b
end

function M:BuildStrip()
	local s = CreateFrame("Frame", "FOALeadStrip", Ink.root)
	s:SetFrameStrata("MEDIUM")
	s:SetHeight(MB + 2 * PAD)
	s.bg = Ink:Round(s, "BACKGROUND", false, false, -8)
	s.bg:SetAllPoints()
	s.bg:SetVertexColor(0.05, 0.055, 0.07, 0.9)
	s.bd = Ink:Round(s, "BORDER", false, true, -8)
	s.bd:SetAllPoints()
	s.bd:SetVertexColor(1, 1, 1, 0.12)
	self.strip = s
	local x = PAD + 2
	s.marks = {}
	for i = 1, 8 do
		local b = MarkerButton(s, i)
		b:SetPoint("LEFT", s, "LEFT", x, 0)
		s.marks[i] = b
		x = x + MB + 1
	end
	-- 모두 지우기 (보안)
	local cl = CreateFrame("Button", "FOALeadMarkClear", s, "SecureActionButtonTemplate")
	cl:SetSize(MB - 4, MB)
	cl:RegisterForClicks("AnyUp", "AnyDown")
	cl:SetAttribute("type1", "worldmarker")
	cl:SetAttribute("action1", "clear")
	cl:SetPoint("LEFT", s, "LEFT", x, 0)
	cl.x = Ink:Text(cl, F.semi, 15, C.muted, "CENTER")
	cl.x:SetPoint("CENTER", 0, 1)
	cl.x:SetText("×")
	cl:SetScript("OnEnter", function(self) self.x:SetTextColor(C.text[1], C.text[2], C.text[3]); Tip(self, "바닥 징표 모두 지우기", {}) end)
	cl:SetScript("OnLeave", function(self) self.x:SetTextColor(C.muted[1], C.muted[2], C.muted[3]); GameTooltip:Hide() end)
	x = x + MB - 4 + 6
	local div = s:CreateTexture(nil, "ARTWORK")
	div:SetColorTexture(1, 1, 1, 0.14)
	div:SetSize(1, 20)
	div:SetPoint("LEFT", s, "LEFT", x, 0)
	x = x + 7

	local rc = Pill(s, 50, MB, "전준", nil, C.green, 0.16)
	rc:SetPoint("LEFT", s, "LEFT", x, 0)
	rc:SetScript("OnClick", function() M:ReadyCheck() end)
	rc:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(C.green[1], C.green[2], C.green[3], 0.26)
		Tip(self, "전투 준비 확인", { "결과는 줄 아래에 요약 (안 됨 · 대기 · 음식 · 영약)" })
	end)
	x = x + 50 + 3
	local pull = Pill(s, 52, MB, "풀 10", nil, C.text, 0.06)
	pull:SetPoint("LEFT", s, "LEFT", x, 0)
	pull:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	pull:SetScript("OnClick", function(_, btn)
		if btn == "RightButton" then M:Pull(0) else M:Pull(IsShiftKeyDown() and 5 or 10) end
	end)
	pull:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0.12)
		Tip(self, "풀 카운트", { "왼쪽 클릭 10초 · Shift 5초", "오른쪽 클릭: 취소" })
	end)
	x = x + 52 + 3
	local warn = Pill(s, 70, MB, "경보", "Megaphone", C.accent, 0.12)
	warn:SetPoint("LEFT", s, "LEFT", x, 0)
	warn:SetScript("OnClick", function() M:ToggleWarn() end)
	warn:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.22)
		local k = KeyOf("CLICK FOALeadWarnKey:LeftButton")
		Tip(self, "공격대 경보", { "입력칸 + 빠른 콜 · Enter 로 보내기", k and ("단축키 " .. k) or "단축키: 키 설정 > FOA UI" })
	end)
	x = x + 70 + 3
	local cp = Pill(s, MB, MB, nil, "Group", C.soft, 0)
	cp:SetPoint("LEFT", s, "LEFT", x, 0)
	cp:SetScript("OnClick", function() M:ToggleComp() end)
	cp:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0.10)
		Tip(self, "공대 구성", { "조 격자 · 버프 커버리지 · 다음 보스에 필요한 것 · 조 자동 배치", "/구성" })
	end)
	x = x + MB + 1
	local cdb = Pill(s, MB, MB, nil, "Timer", C.soft, 0)
	cdb:SetPoint("LEFT", s, "LEFT", x, 0)
	cdb:SetScript("OnClick", function() M:ToggleCD() end)
	cdb:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0.10)
		Tip(self, "공대 쿨", { "공대원이 가진 공생기 · 차단 · 생존기와 남은 시간", "/쿨" })
	end)
	x = x + MB + 1
	local jr = Pill(s, MB, MB, nil, "Journal", C.soft, 0)
	jr:SetPoint("LEFT", s, "LEFT", x, 0)
	jr:SetScript("OnClick", function() M:ToggleJournal() end)
	jr:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0.10)
		Tip(self, "공략 저널", { "보스 단계 · 기술 · 콜 · 우리 공대 배정 · 장비", "/공략" })
	end)
	x = x + MB + PAD + 2
	s:SetWidth(x)
	s.warn = warn

	-- 설치된 바닥 징표 표시 (0.5초마다)
	local t = 0
	s:SetScript("OnUpdate", function(_, el)
		t = t + el
		if t < 0.5 then return end
		t = 0
		-- 바닥 징표를 못 쓰는 곳(게임이 꺼 둔 지역)이면 흐리게
		local okE, en = true, true
		if IsRaidMarkerSystemEnabled then okE, en = pcall(IsRaidMarkerSystemEnabled) end
		M.markersOff = okE and plain(en) == false or nil
		if not IsRaidMarkerActive then return end
		for i, b in ipairs(s.marks) do
			b:SetAlpha(M.markersOff and 0.35 or 1)
			local ok, on = pcall(IsRaidMarkerActive, i)
			b.dot:SetShown(ok and plain(on) == true)
		end
	end)
	s:Hide()
	Ink:Movable("leadStrip", "공대장 줄", s, "center", 960 - x / 2, 12)
end

function M:UpdateVis()
	self.lead = IsLead()
	local s = self.strip
	if not s then return end
	local want = Ink.db.lead ~= false and (self.testing or (IsInGroup() and self.lead))
	if InCombatLockdown() then
		self.pendingVis = (want ~= s:IsShown()) or nil
		return
	end
	self.pendingVis = nil
	s:SetShown(want and true or false)
	self:RingCalls()
	if not want and self.warnPanel then self.warnPanel:Hide() end
end

function M:ReadyCheck()
	if not IsInGroup() then
		print("|cffFFF468FOA|r 전투 준비 확인은 파티 · 공격대에서만 돼요")
		return
	end
	if DoReadyCheck then pcall(DoReadyCheck) end
end

function M:Pull(sec)
	if C_PartyInfo and C_PartyInfo.DoCountdown then
		pcall(C_PartyInfo.DoCountdown, sec)
		return
	end
	-- 카운트 기능이 없는 클라이언트: 공격대 경보로 센다
	self.pullGen = (self.pullGen or 0) + 1
	local gen = self.pullGen
	if sec <= 0 then self:Say("풀 취소"); return end
	self:Say("풀 " .. sec .. "초")
	for k = sec - 1, 1, -1 do
		if k <= 3 or k == 5 then
			C_Timer.After(sec - k, function() if M.pullGen == gen then M:Say(tostring(k)) end end)
		end
	end
	C_Timer.After(sec, function() if M.pullGen == gen then M:Say("풀!") end end)
end

-------------------------------------------------------------------------------
-- 경보 입력칸 + 빠른 콜
-------------------------------------------------------------------------------
local CHIP_H = 26

function M:BuildWarn()
	local p = CreateFrame("Frame", "FOALeadWarn", Ink.root)
	p:SetFrameStrata("DIALOG")
	p:SetWidth(460)
	p:EnableMouse(true)
	p.bg = Ink:Round(p, "BACKGROUND", false, false, -8)
	p.bg:SetAllPoints()
	p.bg:SetVertexColor(0.05, 0.055, 0.07, 0.95)
	p.bd = Ink:Round(p, "BORDER", false, true, -8)
	p.bd:SetAllPoints()
	p.bd:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.35)
	local box = CreateFrame("EditBox", "FOALeadWarnBox", p)
	box:SetHeight(32)
	box:SetPoint("TOPLEFT", 12, -10)
	box:SetPoint("TOPRIGHT", -12, -10)
	box:SetAutoFocus(false)
	box:SetMaxLetters(240)
	box:SetFont(F.semi, Ink:BoostSize(14), "")
	box:SetTextColor(C.text[1], C.text[2], C.text[3])
	box:SetTextInsets(30, 8, 0, 0)
	if box.SetAltArrowKeyMode then box:SetAltArrowKeyMode(false) end
	box.bg = Ink:Round(box, "BACKGROUND", true, false)
	box.bg:SetAllPoints()
	box.bg:SetVertexColor(1, 1, 1, 0.06)
	box.icon = box:CreateTexture(nil, "ARTWORK")
	box.icon:SetTexture(Ink.icon("Megaphone"))
	box.icon:SetSize(15, 15)
	box.icon:SetPoint("LEFT", 9, 0)
	box.icon:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
	box.hint = Ink:Text(box, F.sans, 12, C.muted, "LEFT")
	box.hint:SetPoint("LEFT", 30, 0)
	box:SetScript("OnEnterPressed", function(self)
		local t = self:GetText()
		self:SetText("")
		M:Say(t)
		M:HideWarn()
	end)
	box:SetScript("OnEscapePressed", function() M:HideWarn() end)
	box:SetScript("OnTextChanged", function(self) self.hint:SetShown(self:GetText() == "") end)
	box:SetScript("OnArrowPressed", function(self, key)
		local h = M.history
		if #h == 0 then return end
		if key == "UP" then M.histPos = math.max(1, (M.histPos or (#h + 1)) - 1)
		elseif key == "DOWN" then M.histPos = math.min(#h + 1, (M.histPos or #h) + 1)
		else return end
		self:SetText(h[M.histPos] or "")
		self:SetCursorPosition(#self:GetText())
	end)
	p.box = box
	p.head = Ink:Text(p, F.semi, 11, C.muted, "LEFT")
	p.head:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 2, -10)
	p.chips = {}
	p:Hide()
	self.warnPanel = p
end

local function Chip(p, i)
	local c = p.chips[i]
	if c then return c end
	c = CreateFrame("Button", nil, p)
	c:SetHeight(CHIP_H)
	c.bg = Ink:Round(c, "BACKGROUND", true, false)
	c.bg:SetAllPoints()
	c.label = Ink:Text(c, F.semi, 12, C.text, "CENTER")
	c.label:SetPoint("CENTER", 0, 0)
	c:SetScript("OnClick", function(self)
		if IsShiftKeyDown() then
			local box = M.warnPanel.box
			box:SetText(self.text)
			box:SetFocus()
			box:SetCursorPosition(#self.text)
			return
		end
		M:Say(self.text)
		M:HideWarn()
	end)
	c:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0.14)
		Tip(self, self.text, { "클릭: 바로 보내기", "Shift+클릭: 입력칸에 넣고 고치기" })
	end)
	c:SetScript("OnLeave", function(self) self.bg:SetVertexColor(1, 1, 1, self.boss and 0.07 or 0.04); GameTooltip:Hide() end)
	p.chips[i] = c
	return c
end

function M:LayoutWarn()
	local p = self.warnPanel
	local b = self:CurrentBoss()
	local list = {}
	if b then
		for _, s in ipairs(b.calls or {}) do
			if #s <= 60 then list[#list + 1] = { s, true } end
			if #list >= 6 then break end
		end
	end
	for _, s in ipairs(QUICK) do list[#list + 1] = { s, false } end
	p.head:SetText(b and (BossName(b) .. " 콜 · 클릭 보내기 · Shift+클릭 고치기") or "빠른 콜 · 클릭 보내기 · Shift+클릭 고치기")
	p.box.hint:SetText(IsInRaid() and (IsLead() and "공격대 경보 · Enter 보내기 · Esc 닫기" or "부공대장이 아니라 공격대 채팅으로 보내요")
		or (IsInGroup() and "파티 채팅으로 보내요" or "혼자일 때는 내 화면에만 보여요"))
	local W = p:GetWidth() - 24
	local x, y = 0, 0
	for i, it in ipairs(list) do
		local c = Chip(p, i)
		c.text, c.boss = it[1], it[2]
		c.label:SetText(it[1])
		local w = math.min(W, math.ceil(c.label:GetStringWidth()) + 22)
		c:SetWidth(w)
		c.bg:SetVertexColor(1, 1, 1, c.boss and 0.07 or 0.04)
		local col = c.boss and C.text or C.soft
		c.label:SetTextColor(col[1], col[2], col[3])
		if x > 0 and x + w > W then x = 0; y = y + CHIP_H + 6 end
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", p.head, "BOTTOMLEFT", -2 + x, -8 - y)
		c:Show()
		x = x + w + 6
	end
	for i = #list + 1, #p.chips do p.chips[i]:Hide() end
	p:SetHeight(10 + 32 + 10 + 14 + 8 + y + CHIP_H + 12)
end

function M:ShowWarn()
	if not self.warnPanel then self:BuildWarn() end
	local p = self.warnPanel
	p:ClearAllPoints()
	if self.strip and self.strip:IsShown() then
		p:SetPoint("TOP", self.strip, "BOTTOM", 0, -6)
	else
		p:SetPoint("TOP", UIParent, "TOP", 0, -70)
	end
	self:LayoutWarn()
	p:Show()
	self.histPos = nil
	-- 단축키 글자가 입력칸에 들어가지 않게 다음 화면에서 포커스
	C_Timer.After(0, function() if p:IsShown() then p.box:SetFocus() end end)
end

function M:HideWarn()
	local p = self.warnPanel
	if not p then return end
	p.box:ClearFocus()
	p:Hide()
end

function M:ToggleWarn()
	if self.warnPanel and self.warnPanel:IsShown() then self:HideWarn() else self:ShowWarn() end
end

-------------------------------------------------------------------------------
-- 전투 준비 요약
-------------------------------------------------------------------------------
local FOOD = { "포만감", "Well Fed" }
local ELIX = { "영약", "비약", "플라스크", "Elixir", "Flask" }

local function HasAny(name, keys)
	for _, k in ipairs(keys) do if name:find(k, 1, true) then return true end end
	return false
end

function M:BuildReady()
	local r = CreateFrame("Frame", "FOALeadReady", Ink.root)
	r:SetFrameStrata("MEDIUM")
	r:SetSize(440, 70)
	r.bg = Ink:Round(r, "BACKGROUND", false, false, -8)
	r.bg:SetAllPoints()
	r.bg:SetVertexColor(0.05, 0.055, 0.07, 0.92)
	r.bd = Ink:Round(r, "BORDER", false, true, -8)
	r.bd:SetAllPoints()
	r.bd:SetVertexColor(1, 1, 1, 0.10)
	r.title = Ink:Text(r, F.bold, 15, C.text, "LEFT")
	r.title:SetPoint("TOPLEFT", 14, -11)
	r.left = Ink:Text(r, F.latinB, 13, C.muted, "RIGHT")
	r.left:SetPoint("TOPRIGHT", -14, -12)
	r.line1 = Ink:Text(r, F.sans, 12, C.soft, "LEFT")
	r.line1:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -5)
	r.line1:SetWidth(412)
	r.line1:SetWordWrap(true)
	r.line2 = Ink:Text(r, F.sans, 12, C.muted, "LEFT")
	r.line2:SetPoint("TOPLEFT", r.line1, "BOTTOMLEFT", 0, -3)
	r.bar = Ink:Bar(r, 412, 2, C.green)
	r.bar:SetPoint("BOTTOMLEFT", 14, 7)
	r:Hide()
	self.readyFrame = r
end

function M:RC_Start(timeLeft)
	if Ink.db.leadReady == false or not (IsLead() or Ink.db.leadReadyAll) then return end
	if not self.readyFrame then self:BuildReady() end
	local st = {}
	for _, u in ipairs(Units()) do
		local n = NameOf(u)
		if n then
			local ok, s = pcall(GetReadyCheckStatus, u)
			s = ok and plain(s)
			st[n] = { class = ClassOf(u), s = (s == "ready" or s == "notready") and s or "waiting" }
		end
	end
	local dur = tonumber(plain(timeLeft)) or 35
	self.rc = { st = st, t0 = GetTime(), dur = dur, food = nil }
	C_Timer.After(0.4, function() pcall(M.RC_Buffs, M) end)
	local r = self.readyFrame
	r:ClearAllPoints()
	if self.strip and self.strip:IsShown() then r:SetPoint("TOP", self.strip, "BOTTOM", 0, -6) else r:SetPoint("TOP", UIParent, "TOP", 0, -64) end
	r:SetScript("OnUpdate", function() M:RC_Tick() end)
	r:Show()
	self:RC_Paint()
end

function M:RC_Confirm(unit, ready)
	local rc = self.rc
	if not rc or rc.done then return end
	local n = NameOf(unit)
	if not n or not rc.st[n] then return end
	ready = plain(ready)
	rc.st[n].s = ready == true and "ready" or (ready == false and "notready" or rc.st[n].s)
	self:RC_Paint()
end

function M:RC_Finish()
	local rc = self.rc
	if not rc then return end
	rc.done = GetTime()
	self:RC_Paint()
end

function M:RC_Buffs()
	local rc = self.rc
	if not rc then return end
	local noFood, noElix, unknown = 0, 0, 0
	for _, u in ipairs(Units()) do
		if UnitExists(u) and plain(UnitIsConnected(u)) ~= false then
			local food, elix, hidden = false, false, false
			for i = 1, 40 do
				local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, u, i, "HELPFUL")
				if not ok or not a then break end
				local nm = a.name
				if issecret(nm) then hidden = true break end
				if type(nm) == "string" then
					if HasAny(nm, FOOD) then food = true end
					if HasAny(nm, ELIX) then elix = true end
				end
			end
			if hidden then unknown = unknown + 1
			else
				if not food then noFood = noFood + 1 end
				if not elix then noElix = noElix + 1 end
			end
		end
	end
	rc.food = { noFood, noElix, unknown }
	self:RC_Paint()
end

function M:RC_Tick()
	local rc, r = self.rc, self.readyFrame
	if not rc then r:Hide(); return end
	local now = GetTime()
	if rc.done then
		if now - rc.done > 8 then r:Hide(); r:SetScript("OnUpdate", nil); self.rc = nil end
		return
	end
	local left = math.max(0, rc.dur - (now - rc.t0))
	r.bar:SetValue(left / rc.dur)
	local s = tostring(math.ceil(left))
	if s ~= r.leftTxt then r.leftTxt = s; r.left:SetText(s .. "초") end
end

function M:RC_Paint()
	local rc, r = self.rc, self.readyFrame
	if not (rc and r) then return end
	local ok, no, wait, total = 0, {}, {}, 0
	for n, e in pairs(rc.st) do
		total = total + 1
		if e.s == "ready" then ok = ok + 1
		elseif e.s == "notready" then no[#no + 1] = Colored(n, e.class)
		else wait[#wait + 1] = Colored(n, e.class) end
	end
	table.sort(no); table.sort(wait)
	local col = (ok == total) and "6FD39A" or "FFF468"
	r.title:SetText(string.format("전투 준비 |cff%s%d/%d|r%s", col, ok, total, rc.done and "  · 끝" or ""))
	local parts = {}
	if #no > 0 then parts[#parts + 1] = "|cffFF8C7E안 됨|r " .. table.concat(no, " · ") end
	if #wait > 0 then parts[#parts + 1] = (rc.done and "|cffB4B8BF응답 없음|r " or "|cffB4B8BF대기|r ") .. table.concat(wait, " · ") end
	if #parts == 0 then parts[1] = "|cff6FD39A모두 준비됨|r" end
	r.line1:SetText(table.concat(parts, "   "))
	local f = rc.food
	if f then
		local t = { "음식 없음 " .. f[1], "영약 없음 " .. f[2] }
		if f[3] > 0 then t[#t + 1] = "확인 못함 " .. f[3] end
		r.line2:SetText(table.concat(t, " · "))
	else
		r.line2:SetText("버프 확인 중…")
	end
	if rc.done then r.left:SetText(""); r.bar:SetValue(0) end
	r:SetHeight(math.max(70, 11 + 18 + 5 + (r.line1:GetStringHeight() or 14) + 3 + 14 + 14))
end

-------------------------------------------------------------------------------
-- 공대원 템렙 · 마부 · 내구도
-------------------------------------------------------------------------------
local ENCH_SLOTS = { 15, 5, 9, 10, 8, 16 } -- 망토 가슴 손목 손 발 주무기 (+ 보조 손이 무기 · 방패면 17)

local function ItemLevelOf(link)
	if not link then return nil end
	if C_Item and C_Item.GetDetailedItemLevelInfo then
		local ok, l = pcall(C_Item.GetDetailedItemLevelInfo, link)
		if ok and type(l) == "number" and l > 0 then return l end
	end
	local ok, _, _, _, l = pcall(C_Item.GetItemInfo, link)
	return ok and type(l) == "number" and l or nil
end

local function GearScan(unit)
	local sum, n, miss = 0, 0, 0
	local mhLvl, twoH = nil, false
	for slot = 1, 18 do
		if slot ~= 4 then
			local link = GetInventoryItemLink(unit, slot)
			if link then
				local l = ItemLevelOf(link)
				if l then sum = sum + l; n = n + 1 end
				if slot == 16 then
					mhLvl = l
					local _, _, _, loc = C_Item.GetItemInfoInstant(link)
					twoH = loc == "INVTYPE_2HWEAPON"
				end
			end
		end
	end
	if twoH and mhLvl and not GetInventoryItemLink(unit, 17) then sum = sum + mhLvl; n = n + 1 end
	local slots = { unpack(ENCH_SLOTS) }
	local oh = GetInventoryItemLink(unit, 17)
	if oh then
		local _, _, _, loc, _, cls, sub = C_Item.GetItemInfoInstant(oh)
		if cls == 2 or loc == "INVTYPE_SHIELD" then slots[#slots + 1] = 17 end
	end
	for _, slot in ipairs(slots) do
		local link = GetInventoryItemLink(unit, slot)
		if link then
			local e = link:match("item:%d+:(%d*)")
			if not e or e == "" or e == "0" then miss = miss + 1 end
		end
	end
	return n > 0 and (sum / math.max(n, 16)) or nil, miss
end

function M:MyGear()
	local ilvl
	if GetAverageItemLevel then
		local ok, _, eq = pcall(GetAverageItemLevel)
		if ok and type(eq) == "number" and eq > 0 then ilvl = eq end
	end
	local calc, miss = GearScan("player")
	ilvl = ilvl or calc
	local dur = 100
	for slot = 1, 18 do
		local cur, mx = GetInventoryItemDurability(slot)
		if cur and mx and mx > 0 then dur = math.min(dur, math.floor(cur / mx * 100 + 0.5)) end
	end
	return ilvl, miss, dur
end

local function Channel()
	if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
end

function M:SendGear(force)
	if Ink.db.leadIlvl == false or InCombatLockdown() then return end
	local ch = Channel()
	if not ch or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
	local ilvl, miss, dur = self:MyGear()
	if not ilvl then return end
	local msg = string.format("i:%d:%d:%d", math.floor(ilvl * 10 + 0.5), miss or 0, dur or 100)
	local now = GetTime()
	if not force and msg == self.lastSent and now - (self.lastSentAt or 0) < 120 then return end
	self.lastSent, self.lastSentAt = msg, now
	pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, ch)
	local me = NameOf("player")
	if me then self.gear[me] = { ilvl = ilvl, miss = miss, dur = dur, t = now, src = "FOA" } end
end

function M:OnComm(msg, sender)
	if issecret(msg) or issecret(sender) or type(msg) ~= "string" or type(sender) ~= "string" then return end
	local name = Ambiguate and Ambiguate(sender, "none") or sender
	if msg == "q" then
		if GetTime() - (self.lastAnswer or 0) > 10 then
			self.lastAnswer = GetTime()
			C_Timer.After(math.random() * 2, function() M:SendGear(true) end)
		end
		return
	end
	local a, b, c = msg:match("^i:(%d+):(%d+):(%d+)$")
	if a then
		self.gear[name] = { ilvl = tonumber(a) / 10, miss = tonumber(b), dur = tonumber(c), t = GetTime(), src = "FOA" }
		self:GearChanged()
	end
end

function M:AskGear()
	local ch = Channel()
	if not ch or InCombatLockdown() or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
	if GetTime() - (self.lastAsk or 0) < 15 then return end
	self.lastAsk = GetTime()
	pcall(C_ChatInfo.SendAddonMessage, PREFIX, "q", ch)
end

function M:GearOf(unit)
	local n = NameOf(unit)
	return n and self.gear[n]
end

function M:GearChanged()
	if self.gearQueued then return end
	self.gearQueued = true
	C_Timer.After(0.5, function()
		M.gearQueued = nil
		local G = Ink.modules.Group
		if G and G.QueueRefresh then G:QueueRefresh() end
		if M.journal and M.journal:IsShown() and M.tab == "gear" then M:PaintSide() end
	end)
end

-- 살펴보기: FOA 를 안 쓰는 공대원 (전투 밖 · 가까이 · 블리자드 살펴보기 창이 닫혀 있을 때만)
function M:QueueInspect(force)
	if Ink.db.leadIlvl == false then return end
	self.inspQ = {}
	local now = GetTime()
	for _, u in ipairs(Units()) do
		local n = NameOf(u)
		if n and not UnitIsUnit(u, "player") then
			local g = self.gear[n]
			if force or not g or (g.src ~= "FOA" and now - g.t > 600) then self.inspQ[#self.inspQ + 1] = u end
		end
	end
	self:RunInspect()
end

function M:RunInspect()
	if self.inspecting or InCombatLockdown() then return end
	if InspectFrame and InspectFrame:IsShown() then return end
	if (ns.GroupInspectBusy and ns.GroupInspectBusy()) or (ns.GSInspectBusy and ns.GSInspectBusy()) then
		C_Timer.After(2, function() M:RunInspect() end)
		return
	end
	while self.inspQ and #self.inspQ > 0 do
		local u = table.remove(self.inspQ, 1)
		if UnitExists(u) and plain(UnitIsConnected(u)) and plain(UnitIsVisible(u)) and CanInspect(u) then
			local ok, guid = pcall(UnitGUID, u)
			guid = ok and plain(guid)
			if guid then
				self.inspecting = guid
				NotifyInspect(u)
				C_Timer.After(2.5, function()
					if M.inspecting == guid then M.inspecting = nil; M:RunInspect() end
				end)
				return
			end
		end
	end
end

function M:OnInspectReady(guid)
	guid = plain(guid)
	if not guid then return end
	for _, u in ipairs(Units()) do
		local ok, g = pcall(UnitGUID, u)
		if ok and plain(g) == guid then
			local n = NameOf(u)
			local ilvl
			if C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel then
				local ok2, l = pcall(C_PaperDollInfo.GetInspectItemLevel, u)
				l = ok2 and plain(l)
				if type(l) == "number" and l > 0 then ilvl = l end
			end
			local calc, miss = GearScan(u)
			ilvl = ilvl or calc
			if n and ilvl then
				local old = self.gear[n]
				if not (old and old.src == "FOA" and GetTime() - old.t < 600) then
					self.gear[n] = { ilvl = ilvl, miss = miss, t = GetTime(), src = "살펴봄" }
					self:GearChanged()
				end
			end
			break
		end
	end
	if self.inspecting == guid then
		self.inspecting = nil
		if ClearInspectPlayer and not (InspectFrame and InspectFrame:IsShown()) then pcall(ClearInspectPlayer) end
		C_Timer.After(1.2, function() M:RunInspect() end)
	end
end

ns.LeadInspectBusy = function() return M.inspecting ~= nil end

-- 공대 칸 왼쪽 아래 템렙 (Group.lua 가 칸을 그릴 때 부른다) · 전투 밖 · 공대장/부공대장일 때
function ns.LeadPaintILvl(f, u)
	local fs = f.ilvl
	if not fs then return end
	local show = Ink.db.leadIlvl ~= false and IsInRaid() and (M.lead or Ink.db.leadIlvlAll) and not InCombatLockdown()
	if show and f.cdIcons and f.cdIcons[1] and f.cdIcons[1]:IsShown() then show = false end
	local g = show and u and M:GearOf(u)
	if not (g and g.ilvl) then fs:Hide(); return end
	fs:SetText(string.format("%.1f", g.ilvl))
	local min = Ink.db.leadIlvlMin or 0
	local col = (min > 0 and g.ilvl < min) and C.red or C.muted
	fs:SetTextColor(col[1], col[2], col[3])
	fs:Show()
end

-------------------------------------------------------------------------------
-- 툴팁: 공대원 템렙 · 보스 핵심 콜
-------------------------------------------------------------------------------
local function OnUnitTip(tt)
	if tt ~= GameTooltip or (tt.IsForbidden and tt:IsForbidden()) then return end
	local ok, _, unit = pcall(tt.GetUnit, tt)
	unit = ok and plain(unit)
	if not unit then return end
	if plain(UnitIsPlayer(unit)) then
		if Ink.db.leadIlvl == false or not IsInGroup() then return end
		local g = M:GearOf(unit)
		if not (g and g.ilvl) then return end
		local min = Ink.db.leadIlvlMin or 0
		local low = min > 0 and g.ilvl < min
		local t = string.format("평균 템렙 |cff%s%.1f|r", low and "FF8C7E" or "F3F2EE", g.ilvl)
		if g.miss and g.miss > 0 then t = t .. string.format(" · |cffE3C07A마부 빠짐 %d|r", g.miss) end
		if g.dur and g.dur < 100 then t = t .. string.format(" · 내구도 %d%%", g.dur) end
		tt:AddLine(t, C.soft[1], C.soft[2], C.soft[3])
		tt:AddLine(g.src == "FOA" and "FOA 공유" or "살펴봄", C.muted[1], C.muted[2], C.muted[3])
		tt:Show()
		return
	end
	if Ink.db.leadTip == false then return end
	local b = M:BossOfUnit(unit)
	if not b then return end
	tt:AddLine(" ")
	local head = "공략"
	if b.tanks then head = head .. " · 탱 " .. b.tanks end
	if b.healers then head = head .. " · 힐 " .. b.healers end
	tt:AddLine(head, C.accent[1], C.accent[2], C.accent[3])
	for i = 1, math.min(3, #(b.calls or {})) do
		Ink.TipLine(tt, "· " .. b.calls[i], C.text[1], C.text[2], C.text[3])
	end
	tt:AddLine("/공략 · 공략 저널", C.muted[1], C.muted[2], C.muted[3])
	tt:Show()
end

-------------------------------------------------------------------------------
-- 공략 저널
-------------------------------------------------------------------------------
local JW, JH, NAV_W, SIDE_W = 1040, 640, 220, 300
local MAIN_W = JW - NAV_W - SIDE_W - 24

local TAGS = {
	tank = { "탱", C.tank }, disp = { "해제", C.green }, int = { "차단", C.red },
	risk = { "위험", C.red }, add = { "쫄", C.orange }, all = { "기술", C.soft },
}

-- 이름표 · 글자 묶음 (다시 그릴 때 재사용)
local function Pool(parent, make)
	local p = { parent = parent, list = {}, n = 0 }
	function p:Get()
		self.n = self.n + 1
		local o = self.list[self.n]
		if not o then o = make(self.parent); self.list[self.n] = o end
		o:Show()
		return o
	end
	function p:Reset()
		for i = 1, #self.list do self.list[i]:Hide() end
		self.n = 0
	end
	return p
end

local function Scroll(parent, w, h)
	local sf = CreateFrame("ScrollFrame", nil, parent)
	sf:SetSize(w, h)
	local child = CreateFrame("Frame", nil, sf)
	child:SetSize(w, h)
	sf:SetScrollChild(child)
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", function(self, d)
		local range = math.max(0, child:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - d * 48)))
	end)
	sf.child = child
	return sf
end

local function NewText(parent)
	local t = Ink:Text(parent, F.sans, 12, C.soft, "LEFT")
	return t
end

local function NewChip(parent)
	local c = CreateFrame("Frame", nil, parent)
	c:SetSize(36, 18)
	c.bg = Ink:Round(c, "BACKGROUND", true, false)
	c.bg:SetAllPoints()
	c.t = Ink:Text(c, F.bold, 10, C.text, "CENTER")
	c.t:SetPoint("CENTER", 0, 0)
	return c
end

local function NewSend(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(26, 22)
	b.bg = Ink:Round(b, "BACKGROUND", true, false)
	b.bg:SetAllPoints()
	b.bg:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.10)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetTexture(Ink.icon("Megaphone"))
	b.icon:SetSize(13, 13)
	b.icon:SetPoint("CENTER")
	b.icon:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
	b:SetScript("OnClick", function(self) M:Say(self.text) end)
	b:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.24)
		Tip(self, "경보로 보내기", { self.text })
	end)
	b:SetScript("OnLeave", function(self) self.bg:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.10); GameTooltip:Hide() end)
	return b
end

local function NewNav(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(NAV_W - 24, 24)
	b.hl = Ink:Round(b, "BACKGROUND", true, false)
	b.hl:SetAllPoints()
	b.hl:SetVertexColor(1, 1, 1, 0)
	b.dot = b:CreateTexture(nil, "ARTWORK")
	b.dot:SetTexture(Ink.tex.disc or Ink.tex.white)
	b.dot:SetSize(6, 6)
	b.dot:SetPoint("LEFT", 9, 0)
	b.t = Ink:Text(b, F.semi, 12, C.text, "LEFT")
	b.t:SetPoint("LEFT", 22, 0)
	b.t:SetWidth(NAV_W - 56)
	b:SetScript("OnClick", function(self)
		if self.boss then M:Select(self.raid, self.boss) end
	end)
	b:SetScript("OnEnter", function(self) if not self.sel then self.hl:SetVertexColor(1, 1, 1, 0.05) end end)
	b:SetScript("OnLeave", function(self) if not self.sel then self.hl:SetVertexColor(1, 1, 1, 0) end end)
	return b
end

function M:BuildJournal()
	local f = CreateFrame("Frame", "FOALeadJournal", UIParent)
	f:SetSize(JW, JH)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:Hide()
	f.bg = Ink:Round(f, "BACKGROUND", false, false, -8)
	f.bg:SetAllPoints()
	f.bg:SetVertexColor(0.035, 0.04, 0.052, 0.97)
	f.bd = Ink:Round(f, "BORDER", false, true, -8)
	f.bd:SetAllPoints()
	f.bd:SetVertexColor(1, 1, 1, 0.08)
	f.navBg = f:CreateTexture(nil, "BACKGROUND", nil, -6)
	f.navBg:SetColorTexture(1, 1, 1, 0.025)
	f.navBg:SetPoint("TOPLEFT", 1, -1)
	f.navBg:SetPoint("BOTTOMLEFT", 1, 1)
	f.navBg:SetWidth(NAV_W)
	f.sideBg = f:CreateTexture(nil, "BACKGROUND", nil, -6)
	f.sideBg:SetColorTexture(1, 1, 1, 0.025)
	f.sideBg:SetPoint("TOPRIGHT", -1, -1)
	f.sideBg:SetPoint("BOTTOMRIGHT", -1, 1)
	f.sideBg:SetWidth(SIDE_W)
	if UISpecialFrames then table.insert(UISpecialFrames, "FOALeadJournal") end
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) self:StartMoving() end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local s = self:GetEffectiveScale()
		Ink.db.leadJournalPos = { math.floor(self:GetLeft() * s + 0.5), math.floor(self:GetTop() * s + 0.5) }
	end)
	f.close = CreateFrame("Button", nil, f)
	f.close:SetSize(26, 26)
	f.close:SetPoint("TOPRIGHT", -10, -10)
	f.close.x = Ink:Text(f.close, F.semi, 15, C.muted, "CENTER")
	f.close.x:SetPoint("CENTER", 0, 1)
	f.close.x:SetText("×")
	f.close:SetScript("OnClick", function() f:Hide() end)

	-- 왼쪽: 제목 · 공격대 탭 · 우두머리 목록
	f.brand = Ink:Text(f, F.bold, 11, C.gold, "LEFT")
	f.brand:SetPoint("TOPLEFT", 16, -18)
	f.brand:SetText("공략 저널")
	f.tabs = {}
	local tx = 12
	for i, r in ipairs(ns.RaidBossData and ns.RaidBossData.raids or {}) do
		local label = ({ hyjal = "하이잘", onyxia = "오닉시아", barrow = "지하굴" })[r.key] or r.ko
		local b = Pill(f, 64, 26, label, nil, C.text, 0)
		b:SetPoint("TOPLEFT", tx, -40)
		b.key = r.key
		b:SetScript("OnClick", function(self)
			local first = self.key and M:RaidByKey(self.key)
			local sel = Ink.db.leadSelBy and Ink.db.leadSelBy[self.key]
			M:Select(self.key, sel or (first and first.bosses[1].key))
		end)
		f.tabs[i] = b
		tx = tx + 66
	end
	f.nav = Pool(f, NewNav)
	f.navHead = Pool(f, function(p) return Ink:Text(p, F.semi, 10, C.muted, "LEFT") end)
	f.foot = Ink:Text(f, F.sans, 10, C.muted, "LEFT")
	f.foot:SetPoint("BOTTOMLEFT", 16, 14)
	f.foot:SetWidth(NAV_W - 24)
	f.foot:SetWordWrap(true)

	-- 가운데: 우두머리 (스크롤)
	local main = Scroll(f, MAIN_W, JH - 40)
	main:SetPoint("TOPLEFT", NAV_W + 12, -20)
	f.main = main
	local mc = main.child
	mc:SetWidth(MAIN_W)
	f.eyebrow = Ink:Text(mc, F.semi, 11, C.gold, "LEFT")
	f.eyebrow:SetPoint("TOPLEFT", 12, -6)
	f.title = Ink:Text(mc, F.bold, 28, C.text, "LEFT")
	f.title:SetPoint("TOPLEFT", f.eyebrow, "BOTTOMLEFT", 0, -6)
	f.meta = Ink:Text(mc, F.sans, 12, C.soft, "LEFT")
	f.meta:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
	f.mTexts = Pool(mc, NewText)
	f.mChips = Pool(mc, NewChip)
	f.mSends = Pool(mc, NewSend)

	-- 오른쪽: 배정 · 장비
	f.sideTabs = {}
	local st = { { "assign", "우리 공대 배정" }, { "gear", "장비" } }
	local sx = JW - SIDE_W + 12
	for i, t in ipairs(st) do
		local w = i == 1 and 118 or 60
		local b = Pill(f, w, 26, t[2], nil, C.text, 0)
		b:SetPoint("TOPLEFT", sx, -40)
		b.key = t[1]
		b:SetScript("OnClick", function(self) M.tab = self.key; M:PaintSide() end)
		f.sideTabs[i] = b
		sx = sx + w + 4
	end
	local side = Scroll(f, SIDE_W - 24, JH - 40 - 76 - 50)
	side:SetPoint("TOPLEFT", JW - SIDE_W + 12, -76)
	f.side = side
	side.child:SetWidth(SIDE_W - 24)
	f.sTexts = Pool(side.child, NewText)
	f.sBars = Pool(side.child, function(p)
		local b = Ink:Bar(p, 80, 4, C.gold)
		return b
	end)
	f.sideBtn = Pill(f, SIDE_W - 24, 30, "공대 채팅에 알리기", nil, C.text, 0.06)
	f.sideBtn:SetPoint("BOTTOMLEFT", JW - SIDE_W + 12, 14)
	f.sideBtn:SetScript("OnClick", function() if M.tab == "gear" then M:QueueInspect(true); M:AskGear() else M:Announce() end end)
	-- 장비 기준 템렙
	f.minLabel = Ink:Text(f, F.sans, 11, C.muted, "LEFT")
	f.minLabel:SetPoint("BOTTOMLEFT", f.sideBtn, "TOPLEFT", 0, 12)
	f.minDown = Pill(f, 24, 22, "−", nil, C.text, 0.08)
	f.minUp = Pill(f, 24, 22, "+", nil, C.text, 0.08)
	f.minUp:SetPoint("BOTTOMRIGHT", f.sideBtn, "TOPRIGHT", 0, 8)
	f.minDown:SetPoint("RIGHT", f.minUp, "LEFT", -4, 0)
	local function Step(d)
		local v = Ink.db.leadIlvlMin or 0
		if v <= 0 then v = 58 else v = v + d end
		if v < 40 then v = 0 end
		Ink.db.leadIlvlMin = v
		M:PaintSide()
		M:GearChanged()
	end
	f.minDown:SetScript("OnClick", function() Step(-0.5) end)
	f.minUp:SetScript("OnClick", function() Step(0.5) end)
	self.journal = f
end

function M:PlaceJournal()
	local f, p = self.journal, Ink.db.leadJournalPos
	f:ClearAllPoints()
	if p then
		local s = f:GetEffectiveScale()
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1] / s, p[2] / s)
	else
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	end
end

function M:ToggleJournal()
	if self.journal and self.journal:IsShown() then self.journal:Hide(); return end
	self:Index()
	if not self.journal then self:BuildJournal() end
	self:PlaceJournal()
	local b = UnitExists("target") and self:BossOfUnit("target")
	local raid = (b and self.raidOf[b.key].key) or self:HereRaid() or (Ink.db.leadSel and Ink.db.leadSel.raid) or "hyjal"
	local boss = (b and b.key) or (Ink.db.leadSelBy and Ink.db.leadSelBy[raid])
	local r = self:RaidByKey(raid)
	if not (boss and self.byKey[boss] and self.raidOf[boss] == r) then boss = r and r.bosses[1].key end
	self.tab = self.tab or "assign"
	self.journal:Show()
	self:Select(raid, boss)
	if IsInGroup() then self:AskGear(); self:QueueInspect() end
end

function M:Select(raid, boss)
	Ink.db.leadSel = { raid = raid, boss = boss }
	Ink.db.leadSelBy = Ink.db.leadSelBy or {}
	Ink.db.leadSelBy[raid] = boss
	self:PaintNav()
	self:PaintMain()
	self:PaintSide()
end

local function WingName(w)
	if not w then return "" end
	w = w:gsub(" %(.-%)", "")
	return (w:match("^(.-) · ") or w)
end

function M:PaintNav()
	local f, sel = self.journal, Ink.db.leadSel
	local r = self:RaidByKey(sel.raid)
	for _, t in ipairs(f.tabs) do
		local on = t.key == sel.raid
		t.baseA = on and 0.12 or 0
		t.bg:SetVertexColor(1, 1, 1, t.baseA)
		local col = on and C.text or C.soft
		t.label:SetTextColor(col[1], col[2], col[3])
	end
	f.nav:Reset()
	f.navHead:Reset()
	local y, lastWing = 76, nil
	for _, b in ipairs(r and r.bosses or {}) do
		local wing = WingName(b.wing)
		if wing ~= "" and wing ~= lastWing then
			local h = f.navHead:Get()
			h:SetText(wing)
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -(y + 6))
			y = y + 22
			lastWing = wing
		end
		local n = f.nav:Get()
		n.raid, n.boss = r.key, b.key
		n:ClearAllPoints()
		n:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -y)
		n.t:SetText(BossName(b))
		n.sel = b.key == sel.boss
		n.hl:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], n.sel and 0.12 or 0)
		local col = n.sel and C.accent or C.text
		n.t:SetTextColor(col[1], col[2], col[3])
		n.dot:SetVertexColor(col[1], col[2], col[3], n.sel and 1 or 0.35)
		y = y + 25
	end
	f.foot:SetText(r and r.layout and r.layout:gsub(" → ", "\n→ ") or "")
end

function M:PaintMain()
	local f, sel = self.journal, Ink.db.leadSel
	local b = self.byKey[sel.boss]
	local r = self.raidOf[sel.boss]
	if not b then return end
	local mc = f.main.child
	f.mTexts:Reset(); f.mChips:Reset(); f.mSends:Reset()
	local eb = r.ko
	if b.wing then eb = eb .. " · " .. b.wing end
	if b.order then eb = eb .. " · " .. b.order .. "번째" end
	f.eyebrow:SetText(eb)
	f.title:SetText(BossName(b))
	local meta = {}
	if b.enc and b.enc ~= BossName(b) then meta[#meta + 1] = "전투 이름 " .. b.enc end
	if b.tanks then meta[#meta + 1] = "탱 " .. b.tanks end
	if b.healers then meta[#meta + 1] = "힐 " .. b.healers end
	local TIER = { head = "머리", shoulders = "어깨", chest = "가슴", hands = "손", legs = "다리", feet = "발" }
	if b.tier then meta[#meta + 1] = (TIER[b.tier] or b.tier) .. " 티어 징표" end
	if b.health then meta[#meta + 1] = "체력 " .. b.health end
	f.meta:SetText(table.concat(meta, " · "))
	local W = MAIN_W - 24
	local y = 6 + 14 + 6 + 32 + 6 + 16 + 18

	local function Head(text)
		local t = f.mTexts:Get()
		t:SetFont(F.bold, Ink:BoostSize(13), "")
		t:SetTextColor(C.text[1], C.text[2], C.text[3])
		t:SetWordWrap(false)
		t:SetWidth(W)
		t:SetText(text)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", mc, "TOPLEFT", 12, -y)
		y = y + 24
	end
	local function Para(text, x, w, col, font, size)
		local t = f.mTexts:Get()
		t:SetFont(font or F.sans, Ink:BoostSize(size or 12), "")
		col = col or C.soft
		t:SetTextColor(col[1], col[2], col[3])
		t:SetWidth(w)
		t:SetWordWrap(true)
		t:SetText(text)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", mc, "TOPLEFT", x, -y)
		return t, math.ceil(t:GetStringHeight() or 14)
	end

	if b.phases and #b.phases > 0 then
		Head("단계")
		for _, p in ipairs(b.phases) do
			local at = p.at and (p.at .. "%") or "·"
			local t1 = Para(at, 12, 44, C.accent, F.latinB, 13)
			local _, h = Para(p.what, 60, W - 48)
			y = y + math.max(h, 16) + 7
		end
		y = y + 10
	end
	if b.mech and #b.mech > 0 then
		Head("기술")
		for _, m in ipairs(b.mech) do
			local tg = TAGS[m.tag] or TAGS.all
			local c = f.mChips:Get()
			c.t:SetText(tg[1])
			c.t:SetTextColor(tg[2][1], tg[2][2], tg[2][3])
			c.bg:SetVertexColor(tg[2][1], tg[2][2], tg[2][3], 0.16)
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", mc, "TOPLEFT", 12, -(y + 1))
			local name = MechName(m)
			if m.target then name = name .. "  |cff8E939B" .. m.target .. "|r" end
			local _, h1 = Para(name, 58, W - 46, C.text, F.semi, 13)
			y = y + h1 + 3
			local _, h2 = Para(m.what, 58, W - 46)
			y = y + h2 + 10
		end
		y = y + 8
	end
	if b.calls and #b.calls > 0 then
		Head("공대장 콜 · 누르면 경보")
		for _, s in ipairs(b.calls) do
			local sb = f.mSends:Get()
			sb.text = s
			sb:ClearAllPoints()
			sb:SetPoint("TOPLEFT", mc, "TOPLEFT", 12, -(y - 2))
			local _, h = Para(s, 48, W - 36, C.text)
			y = y + math.max(h, 18) + 9
		end
	end
	mc:SetHeight(y + 16)
	f.main:SetVerticalScroll(0)
end

-------------------------------------------------------------------------------
-- 우리 공대 배정 (지금 공대원으로 자동)
-------------------------------------------------------------------------------
local DISPEL = {
	Magic = { "PRIEST", "PALADIN" }, Curse = { "MAGE", "DRUID" },
	Poison = { "DRUID", "SHAMAN", "PALADIN" }, Disease = { "PRIEST", "PALADIN", "SHAMAN" },
}
local DISPEL_KO = { Magic = "마법", Curse = "저주", Poison = "독", Disease = "질병" }
local INTERRUPT = { ROGUE = 1, WARRIOR = 2, SHAMAN = 3, MAGE = 4 }

function M:Roster()
	local list = {}
	for _, u in ipairs(Units()) do
		local n = NameOf(u)
		if n then
			local role = plain(UnitGroupRolesAssigned(u))
			if (role == nil or role == "NONE") and GetPartyAssignment then
				local ok, mt = pcall(GetPartyAssignment, "MAINTANK", u)
				if ok and plain(mt) then role = "TANK" end
			end
			local _, race = UnitRace(u)
			list[#list + 1] = { unit = u, name = n, class = ClassOf(u), role = role, race = plain(race) }
		end
	end
	return list
end

local function Names(list, max)
	local t = {}
	for i = 1, math.min(#list, max or 3) do t[i] = Colored(list[i].name, list[i].class) end
	return table.concat(t, " · ")
end

local function Plain(list, max)
	local t = {}
	for i = 1, math.min(#list, max or 3) do t[i] = (list[i].name:gsub("%-.*$", "")) end
	return table.concat(t, " · ")
end

function M:Assign(b)
	local ro = self:Roster()
	local rows = {}
	local function Pick(fn, sortHealFirst)
		local out = {}
		for _, p in ipairs(ro) do if fn(p) then out[#out + 1] = p end end
		if sortHealFirst then
			table.sort(out, function(a, c)
				local ah, ch = a.role == "HEALER" and 0 or 1, c.role == "HEALER" and 0 or 1
				if ah ~= ch then return ah < ch end
				return a.name < c.name
			end)
		end
		return out
	end
	local function Add(what, list, max, missing)
		if #list > 0 then
			rows[#rows + 1] = { what = what, who = Names(list, max), plain = Plain(list, max) }
		else
			rows[#rows + 1] = { what = what, who = "|cffFF8C7E" .. (missing or "없음 · 준비 필요") .. "|r", plain = missing or "없음", miss = true }
		end
	end
	-- 탱커
	if (b.tanks or 0) >= 2 or b.swap then
		local tanks = Pick(function(p) return p.role == "TANK" end)
		local what = "탱커 교대"
		local sw = b.swap and b.swap[1]
		if sw and sw.debuff then
			what = what .. " · " .. sw.debuff .. ((sw.at == 1 and " 걸릴 때마다") or (sw.at and (" " .. sw.at .. "중첩")) or "")
		end
		if #tanks >= 2 then
			rows[#rows + 1] = { what = what, who = Colored(tanks[1].name, tanks[1].class) .. " ↔ " .. Colored(tanks[2].name, tanks[2].class),
				plain = (tanks[1].name:gsub("%-.*$", "")) .. " ↔ " .. (tanks[2].name:gsub("%-.*$", "")) }
		else
			Add(what, tanks, 2, "탱커 역할을 정해 주세요")
		end
	end
	-- 해제
	local seen = {}
	for _, d in ipairs(b.dispels or {}) do
		for ty in (d.type or ""):gmatch("[A-Za-z]+") do
			if DISPEL[ty] and not seen[ty] then
				seen[ty] = true
				local cls = {}
				for _, c in ipairs(DISPEL[ty]) do cls[c] = true end
				Add((DISPEL_KO[ty] or ty) .. " 해제 · " .. d.what, Pick(function(p) return cls[p.class] end, true), 3)
			end
		end
	end
	-- 차단
	for _, s in ipairs(b.interrupts or {}) do
		local list = Pick(function(p) return INTERRUPT[p.class] ~= nil end)
		table.sort(list, function(a, c) return INTERRUPT[a.class] < INTERRUPT[c.class] end)
		Add("차단 순서 · " .. s, list, 3)
	end
	-- 글자로 찾는 것: 공포 · 저항 · 마법흡수
	local text = {}
	for _, m in ipairs(b.mech or {}) do text[#text + 1] = MechName(m) .. " " .. m.what end
	for _, s in ipairs(b.calls or {}) do text[#text + 1] = s end
	local all = table.concat(text, " ")
	if all:find("공포") then
		local list = Pick(function(p) return p.class == "SHAMAN" or (p.class == "PRIEST" and p.race == "Dwarf") end)
		Add("공포 대비 · 진동의 토템 · 공포의 수호물", list, 3, "주술사 · 드워프 사제 없음")
	end
	if all:find("마법흡수") then
		Add("마법흡수 토템 · 탱커 조", Pick(function(p) return p.class == "SHAMAN" end), 2, "주술사 없음")
	end
	local RES = { { "자연 저항", { SHAMAN = 1, HUNTER = 1 } }, { "암흑 저항", { PRIEST = 1, PALADIN = 1 } },
		{ "화염 저항", { SHAMAN = 1, PALADIN = 1 } }, { "냉기 저항", { SHAMAN = 1, PALADIN = 1 } } }
	for _, rs in ipairs(RES) do
		if all:find(rs[1]) then Add(rs[1], Pick(function(p) return rs[2][p.class] end), 2) end
	end
	return rows
end

function M:PaintSide()
	local f = self.journal
	if not (f and f:IsShown()) then return end
	local tab = self.tab or "assign"
	for _, t in ipairs(f.sideTabs) do
		local on = t.key == tab
		t.baseA = on and 0.12 or 0
		t.bg:SetVertexColor(1, 1, 1, t.baseA)
		local col = on and C.text or C.soft
		t.label:SetTextColor(col[1], col[2], col[3])
	end
	f.sTexts:Reset()
	f.sBars:Reset()
	local sc = f.side.child
	local W = SIDE_W - 24
	local y = 4
	local function T(text, x, w, col, font, size, wrap)
		local t = f.sTexts:Get()
		t:SetFont(font or F.sans, Ink:BoostSize(size or 12), "")
		col = col or C.soft
		t:SetTextColor(col[1], col[2], col[3])
		t:SetWidth(w)
		t:SetWordWrap(wrap and true or false)
		t:SetJustifyH("LEFT")
		t:SetText(text)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", sc, "TOPLEFT", x, -y)
		return t, math.ceil(t:GetStringHeight() or 14)
	end
	local showMin = tab == "gear"
	f.minLabel:SetShown(showMin); f.minUp:SetShown(showMin); f.minDown:SetShown(showMin)
	if tab == "assign" then
		f.sideBtn.label:SetText("공대 채팅에 알리기")
		local b = self.byKey[Ink.db.leadSel.boss]
		if not IsInGroup() then
			local _, h = T("파티나 공격대에 들어가면 지금 공대원으로 배정을 채워요.", 0, W, C.muted, nil, 12, true)
			y = y + h + 12
		end
		local rows = b and self:Assign(b) or {}
		self.lastRows = rows
		for _, r in ipairs(rows) do
			local _, h1 = T(r.what, 0, W, C.muted, F.semi, 11, true)
			y = y + h1 + 3
			local _, h2 = T(r.who, 0, W, C.text, F.semi, 13, true)
			y = y + h2 + 12
		end
		if #rows == 0 then
			local _, h = T("이 우두머리는 따로 맡길 역할이 적어요. 단계와 콜을 확인하세요.", 0, W, C.muted, nil, 12, true)
			y = y + h
		end
	else
		f.sideBtn.label:SetText("다시 살펴보기")
		local min = Ink.db.leadIlvlMin or 0
		f.minLabel:SetText(min > 0 and string.format("기준 템렙 |cffF3F2EE%.1f|r", min) or "기준 템렙 · 끔 (+ 로 켜기)")
		local ro = self:Roster()
		local list, sum, n, low, unk = {}, 0, 0, 0, 0
		for _, p in ipairs(ro) do
			local g = self.gear[p.name]
			list[#list + 1] = { p = p, g = g }
			if g and g.ilvl then sum = sum + g.ilvl; n = n + 1; if min > 0 and g.ilvl < min then low = low + 1 end else unk = unk + 1 end
		end
		table.sort(list, function(a, c)
			local ai, ci = a.g and a.g.ilvl or 999, c.g and c.g.ilvl or 999
			if ai ~= ci then return ai < ci end
			return a.p.name < c.p.name
		end)
		local head = n > 0 and string.format("평균 |cffF3F2EE%.1f|r · %d명", sum / n, #ro) or (#ro > 0 and (#ro .. "명 · 아직 모름") or "파티나 공격대에 들어가면 보여요")
		if low > 0 then head = head .. string.format(" · |cffFF8C7E미달 %d|r", low) end
		if unk > 0 and n > 0 then head = head .. " · 모름 " .. unk end
		local _, h0 = T(head, 0, W, C.soft, F.semi, 12, true)
		y = y + h0 + 10
		for _, e in ipairs(list) do
			local g = e.g
			local isLow = g and g.ilvl and min > 0 and g.ilvl < min
			T(Colored(e.p.name, e.p.class), 0, 86, C.text, F.semi, 12)
			local bar = f.sBars:Get()
			bar:ClearAllPoints()
			bar:SetPoint("TOPLEFT", sc, "TOPLEFT", 90, -(y + 6))
			bar:SetWidth(W - 90 - 96)
			local pct = g and g.ilvl and math.max(0, math.min(1, (g.ilvl - 50) / 18)) or 0
			bar:SetValue(pct)
			local bc = isLow and C.red or C.gold
			bar:SetStatusBarColor(bc[1], bc[2], bc[3], 1)
			local num = g and g.ilvl and string.format("%.1f", g.ilvl) or "—"
			local t2 = T(num, W - 92, 34, isLow and C.red or (g and C.text or C.muted), F.latinB, 12)
			t2:SetJustifyH("RIGHT")
			local flag = ""
			if g and g.miss and g.miss > 0 then flag = "|cffE3C07A마부 " .. g.miss .. "|r " end
			flag = flag .. "|cff8E939B" .. (g and (g.src == "FOA" and "FOA" or "살펴봄") or "멀리") .. "|r"
			T(flag, W - 54, 54, C.muted, F.sans, 10)
			y = y + 22
		end
	end
	sc:SetHeight(y + 8)
	f.side:SetVerticalScroll(0)
end

function M:Announce()
	local b = self.byKey[Ink.db.leadSel.boss]
	local rows = self.lastRows
	if not (b and rows and #rows > 0) then return end
	local chan = IsInRaid() and "RAID" or (IsInGroup() and "PARTY") or nil
	local lines = { "[FOA] " .. BossName(b) .. " 배정" }
	for _, r in ipairs(rows) do lines[#lines + 1] = r.what .. ": " .. r.plain end
	for i, l in ipairs(lines) do
		C_Timer.After((i - 1) * 0.3, function()
			if chan then Chat(l, chan) else print("|cffFFF468FOA|r " .. l) end
		end)
	end
end

-------------------------------------------------------------------------------
-- 공대 구성 도우미 (시안 B)
--  조 격자 (끌어서 옮기기 · 다른 사람 위에 놓으면 맞바꾸기 · 오른쪽 클릭 역할 바꾸기)
--  조 머리에 그 조에만 걸리는 버프 (포에버는 외침 · 공격용 토템 · 저항 오라가 공대 전체에 닿고,
--   헌신의 오라 · 마나샘 · 진동/마법흡수 토템 · 피의 서약은 같은 조에만)
--  오른쪽: 버프 커버리지 · 다음 보스에 필요한 것 · 조 자동 배치 · 요약 알리기
-------------------------------------------------------------------------------
local CW, CH, CSIDE = 1072, 600, 320
local GW, ROW_H = 170, 24

local GROUP_BUFF = {
	PALADIN = "오라", SHAMAN = "조 토템", WARLOCK = "피의 서약",
}
local COVER = {
	{ "전투의 외침 · 방어구 가르기", { WARRIOR = 1 } },
	{ "인내의 기원", { PRIEST = 1 } },
	{ "야생의 선물 · 환생", { DRUID = 1 } },
	{ "신비한 총명함", { MAGE = 1 } },
	{ "축복", { PALADIN = 1 }, true },
	{ "질풍 · 대지 토템", { SHAMAN = 1 } },
	{ "공기 토템 두 개 (주술사 2)", { SHAMAN = 2 } },
	{ "원소 · 무모함의 저주 (흑마 2)", { WARLOCK = 2 } },
	{ "생명석", { WARLOCK = 1 } },
	{ "사냥꾼의 징표", { HUNTER = 1 } },
	{ "약점 노출", { ROGUE = 1 } },
}
local ROLE_TXT = { TANK = { "탱", C.tank }, HEALER = { "힐", C.green }, DAMAGER = { "딜", C.dps } }
local CASTER = { MAGE = true, WARLOCK = true }

local function RaidRoster()
	local list = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local ok, n, _, sub = pcall(GetRaidRosterInfo, i)
			n, sub = ok and plain(n), ok and plain(sub)
			if type(n) == "string" then
				local u = "raid" .. i
				local name = NameOf(u) or (Ambiguate and Ambiguate(n, "none")) or n
				local role = plain(UnitGroupRolesAssigned(u))
				list[#list + 1] = { idx = i, unit = u, name = name, class = ClassOf(u), group = sub or 1, role = role ~= "NONE" and role or nil }
			end
		end
	elseif IsInGroup() then
		for k, u in ipairs(Units()) do
			local n = NameOf(u)
			if n then
				local role = plain(UnitGroupRolesAssigned(u))
				list[#list + 1] = { idx = k, unit = u, name = n, class = ClassOf(u), group = 1, role = role ~= "NONE" and role or nil }
			end
		end
	end
	return list
end

-- 자동 배치 계획: 탱커 + 성기사 · 주술사 하나씩 (헌신 · 진동 · 마법흡수) → 근접 → 힐러 (주술사 먼저, 마나샘)
--  → 마법사 · 흑마 (흑마가 앞, 피의 서약) → 사냥꾼 · 나머지. 다섯 명씩 1조부터 채운다.
function M:PlanGroups(list)
	local used, order = {}, {}
	local function take(fn, max)
		local n = 0
		for _, p in ipairs(list) do
			if not used[p] and fn(p) and (not max or n < max) then used[p] = true; order[#order + 1] = p; n = n + 1 end
		end
	end
	take(function(p) return p.role == "TANK" end, 2)
	take(function(p) return p.class == "PALADIN" and p.role ~= "HEALER" end, 1)
	take(function(p) return p.class == "SHAMAN" and p.role ~= "HEALER" end, 1)
	take(function(p) return p.role == "TANK" end)
	take(function(p) return p.role ~= "HEALER" and (p.class == "WARRIOR" or p.class == "ROGUE" or p.class == "PALADIN" or p.class == "SHAMAN") end)
	-- 힐러: 조마다 주술사 힐러가 앞에 오게
	local heal, shamans = {}, {}
	for _, p in ipairs(list) do
		if not used[p] and p.role == "HEALER" then
			if p.class == "SHAMAN" then shamans[#shamans + 1] = p else heal[#heal + 1] = p end
		end
	end
	while #heal + #shamans > 0 do
		if #shamans > 0 then local p = table.remove(shamans, 1); used[p] = true; order[#order + 1] = p end
		for _ = 1, 4 do
			if #heal > 0 then local p = table.remove(heal, 1); used[p] = true; order[#order + 1] = p
			elseif #shamans > 0 then local p = table.remove(shamans, 1); used[p] = true; order[#order + 1] = p end
		end
	end
	local warlocks, casters = {}, {}
	for _, p in ipairs(list) do
		if not used[p] and CASTER[p.class] then
			if p.class == "WARLOCK" then warlocks[#warlocks + 1] = p else casters[#casters + 1] = p end
		end
	end
	while #warlocks + #casters > 0 do
		if #warlocks > 0 then local p = table.remove(warlocks, 1); used[p] = true; order[#order + 1] = p end
		for _ = 1, 4 do
			if #casters > 0 then local p = table.remove(casters, 1); used[p] = true; order[#order + 1] = p
			elseif #warlocks > 0 then local p = table.remove(warlocks, 1); used[p] = true; order[#order + 1] = p end
		end
	end
	take(function() return true end)
	local plan = {}
	for i, p in ipairs(order) do plan[p.name] = math.min(8, math.floor((i - 1) / 5) + 1) end
	return plan
end

function M:ApplyPlan(plan)
	if InCombatLockdown() then print("|cffFFF468FOA|r 전투 중에는 조를 못 바꿔요"); return end
	if not (IsInRaid() and IsLead()) then print("|cffFFF468FOA|r 조 배치는 공대장 · 부공대장만 할 수 있어요"); return end
	self.applying = { plan = plan, steps = 0, skip = {} }
	self:ApplyStep()
end

function M:ApplyStep()
	local ap = self.applying
	if not ap then return end
	ap.steps = ap.steps + 1
	if ap.steps > 90 or InCombatLockdown() or not IsInRaid() then self.applying = nil; return end
	local list = RaidRoster()
	local cur, count = {}, {}
	for _, p in ipairs(list) do cur[p.name] = p; count[p.group] = (count[p.group] or 0) + 1 end
	for _, p in ipairs(list) do
		local want = ap.plan[p.name]
		if want and want ~= p.group and not ap.skip[p.name] then
			if (count[want] or 0) < 5 then
				pcall(SetRaidSubgroup, p.idx, want)
			else
				local partner
				for _, q in ipairs(list) do
					if q.group == want and ap.plan[q.name] ~= want then partner = q; break end
				end
				if partner then pcall(SwapRaidSubgroup, p.idx, partner.idx) else ap.skip[p.name] = true end
			end
			C_Timer.After(0.35, function() M:ApplyStep() end)
			return
		end
	end
	self.applying = nil
	print("|cffFFF468FOA|r 조 배치를 마쳤어요")
end

local function NewMember(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(GW - 16, ROW_H)
	b:RegisterForDrag("LeftButton")
	b:RegisterForClicks("RightButtonUp")
	b.hl = Ink:Round(b, "BACKGROUND", true, false)
	b.hl:SetAllPoints()
	b.hl:SetVertexColor(1, 1, 1, 0)
	b.role = Ink:Text(b, F.bold, 10, C.soft, "CENTER")
	b.role:SetPoint("LEFT", 2, 0)
	b.role:SetWidth(16)
	b.name = Ink:Text(b, F.semi, 12, C.text, "LEFT")
	b.name:SetPoint("LEFT", 22, 0)
	b.name:SetWidth(82)
	b.ilvl = Ink:Text(b, F.latinB, 11, C.muted, "RIGHT")
	b.ilvl:SetPoint("RIGHT", -4, 0)
	b:SetScript("OnEnter", function(self)
		self.hl:SetVertexColor(1, 1, 1, 0.07)
		Tip(self, self.p.name:gsub("%-.*$", ""), { "끌어서 다른 조로 · 사람 위에 놓으면 맞바꾸기", "오른쪽 클릭: 역할 바꾸기 (탱 → 힐 → 딜)" })
	end)
	b:SetScript("OnLeave", function(self) self.hl:SetVertexColor(1, 1, 1, 0); GameTooltip:Hide() end)
	b:SetScript("OnClick", function(self, btn)
		if btn ~= "RightButton" or not UnitSetRole then return end
		local nxt = ({ TANK = "HEALER", HEALER = "DAMAGER", DAMAGER = "TANK" })[self.p.role or "DAMAGER"] or "TANK"
		pcall(UnitSetRole, self.p.unit, nxt)
		C_Timer.After(0.4, function() M:PaintComp() end)
	end)
	b:SetScript("OnDragStart", function(self)
		if InCombatLockdown() or not IsLead() then return end
		M.dragging = self
		self:SetAlpha(0.45)
	end)
	b:SetScript("OnDragStop", function(self)
		self:SetAlpha(1)
		if M.dragging ~= self then return end
		M.dragging = nil
		M:DropMember(self.p)
	end)
	return b
end

function M:DropMember(p)
	local f = self.comp
	if not (f and IsInRaid()) or InCombatLockdown() then return end
	for _, row in ipairs(f.members.list) do
		if row:IsShown() and row.p ~= p and MouseIsOver(row) then
			pcall(SwapRaidSubgroup, p.idx, row.p.idx)
			C_Timer.After(0.4, function() M:PaintComp() end)
			return
		end
	end
	for g, box in ipairs(f.boxes) do
		if box:IsShown() and MouseIsOver(box) and g ~= p.group then
			if (box.count or 0) < 5 then pcall(SetRaidSubgroup, p.idx, g) end
			C_Timer.After(0.4, function() M:PaintComp() end)
			return
		end
	end
end

function M:BuildComp()
	local f = CreateFrame("Frame", "FOALeadComp", UIParent)
	f:SetSize(CW, CH)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:Hide()
	f.bg = Ink:Round(f, "BACKGROUND", false, false, -8)
	f.bg:SetAllPoints()
	f.bg:SetVertexColor(0.035, 0.04, 0.052, 0.97)
	f.bd = Ink:Round(f, "BORDER", false, true, -8)
	f.bd:SetAllPoints()
	f.bd:SetVertexColor(1, 1, 1, 0.08)
	if UISpecialFrames then table.insert(UISpecialFrames, "FOALeadComp") end
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) self:StartMoving() end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local s = self:GetEffectiveScale()
		Ink.db.leadCompPos = { math.floor(self:GetLeft() * s + 0.5), math.floor(self:GetTop() * s + 0.5) }
	end)
	f.close = CreateFrame("Button", nil, f)
	f.close:SetSize(26, 26)
	f.close:SetPoint("TOPRIGHT", -10, -10)
	f.close.x = Ink:Text(f.close, F.semi, 15, C.muted, "CENTER")
	f.close.x:SetPoint("CENTER", 0, 1)
	f.close.x:SetText("×")
	f.close:SetScript("OnClick", function() f:Hide() end)
	f.title = Ink:Text(f, F.bold, 22, C.text, "LEFT")
	f.title:SetPoint("TOPLEFT", 20, -18)
	f.title:SetText("공대 구성")
	f.sub = Ink:Text(f, F.sans, 12, C.soft, "LEFT")
	f.sub:SetPoint("LEFT", f.title, "RIGHT", 12, -1)
	f.auto = Pill(f, 112, 32, "조 자동 배치", nil, C.accent, 0.16)
	f.auto:SetPoint("TOPRIGHT", -46, -14)
	f.auto:SetScript("OnClick", function()
		local plan = M:PlanGroups(RaidRoster())
		M:ApplyPlan(plan)
	end)
	f.auto:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.26)
		Tip(self, "조 자동 배치", { "1조: 탱커 + 성기사 · 주술사 (헌신의 오라 · 진동 · 마법흡수)", "힐러 조: 주술사 힐러 먼저 (마나샘)", "마법 조: 흑마법사 먼저 (피의 서약)", "공대장 · 부공대장 · 전투 밖에서만" })
	end)
	f.tell = Pill(f, 104, 32, "공대에 알리기", nil, C.text, 0.06)
	f.tell:SetPoint("RIGHT", f.auto, "LEFT", -8, 0)
	f.tell:SetScript("OnClick", function() M:AnnounceComp() end)
	f.chips = Ink:Text(f, F.semi, 12, C.soft, "LEFT")
	f.chips:SetPoint("TOPLEFT", 20, -56)
	f.boxes = {}
	for g = 1, 8 do
		local box = CreateFrame("Frame", nil, f)
		box:SetSize(GW, 30 + 5 * ROW_H + 10)
		local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
		box:SetPoint("TOPLEFT", 20 + col * (GW + 10), -86 - row * (30 + 5 * ROW_H + 10 + 12))
		box.bg = Ink:Round(box, "BACKGROUND", false, false)
		box.bg:SetAllPoints()
		box.bg:SetVertexColor(1, 1, 1, 0.035)
		box.bd = Ink:Round(box, "BORDER", false, true)
		box.bd:SetAllPoints()
		box.bd:SetVertexColor(1, 1, 1, 0.07)
		box.head = Ink:Text(box, F.latinB, 13, C.text, "LEFT")
		box.head:SetPoint("TOPLEFT", 10, -8)
		box.buff = Ink:Text(box, F.semi, 10, C.gold, "LEFT")
		box.buff:SetPoint("LEFT", box.head, "RIGHT", 8, 0)
		box.buff:SetWidth(GW - 40)
		f.boxes[g] = box
	end
	f.members = Pool(f, NewMember)
	-- 오른쪽
	f.side = CreateFrame("Frame", nil, f)
	f.side:SetPoint("TOPRIGHT", -20, -86)
	f.side:SetSize(CSIDE - 20, CH - 86 - 20)
	f.sTexts = Pool(f.side, NewText)
	f.foot = Ink:Text(f, F.sans, 11, C.muted, "LEFT")
	f.foot:SetPoint("BOTTOMLEFT", 20, 16)
	f.foot:SetText("이름을 끌어 조를 옮겨요 · 사람 위에 놓으면 맞바꿔요 · 오른쪽 클릭 역할 · 전투 중에는 잠겨요")
	self.comp = f
end

function M:ToggleComp()
	if self.comp and self.comp:IsShown() then self.comp:Hide(); return end
	self:Index()
	if not self.comp then self:BuildComp() end
	local f, p = self.comp, Ink.db.leadCompPos
	f:ClearAllPoints()
	if p then
		local s = f:GetEffectiveScale()
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1] / s, p[2] / s)
	else
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	end
	f:Show()
	self:PaintComp()
	if IsInGroup() then self:AskGear(); self:QueueInspect() end
end

function M:CompBoss()
	local b = self:CurrentBoss()
	if b then return b end
	local here = self:HereRaid()
	local r = here and self:RaidByKey(here)
	return r and r.bosses[1]
end

function M:PaintComp()
	local f = self.comp
	if not (f and f:IsShown()) then return end
	local list = RaidRoster()
	local byGroup, classN, roleN, sum, n = {}, {}, { TANK = 0, HEALER = 0, DAMAGER = 0 }, 0, 0
	for _, p in ipairs(list) do
		byGroup[p.group] = byGroup[p.group] or {}
		table.insert(byGroup[p.group], p)
		if p.class then classN[p.class] = (classN[p.class] or 0) + 1 end
		if p.role then roleN[p.role] = (roleN[p.role] or 0) + 1 end
		local g = self.gear[p.name]
		if g and g.ilvl then sum = sum + g.ilvl; n = n + 1 end
	end
	local b = self:CompBoss()
	f.sub:SetText(#list > 0 and (#list .. "명" .. (b and (" · 다음 " .. BossName(b)) or "")) or "파티나 공격대에 들어가면 채워져요")
	local chips = string.format("|cff%s탱 %d|r   |cff%s힐 %d|r   |cff%s딜 %d|r", "A7C3FF", roleN.TANK, "8BE0B0", roleN.HEALER, "FFAAA2", roleN.DAMAGER)
	local unknown = #list - roleN.TANK - roleN.HEALER - roleN.DAMAGER
	if unknown > 0 then chips = chips .. string.format("   |cff8E939B역할 없음 %d|r", unknown) end
	if n > 0 then chips = chips .. string.format("   평균 템렙 |cffF3F2EE%.1f|r", sum / n) end
	f.chips:SetText(chips)
	-- 조
	f.members:Reset()
	local groups = IsInRaid() and math.max(2, math.min(8, math.ceil(math.max(#list, 1) / 5))) or 1
	for g = 1, 8 do if byGroup[g] and g > groups then groups = g end end
	local min = Ink.db.leadIlvlMin or 0
	for g = 1, 8 do
		local box = f.boxes[g]
		local mem = byGroup[g] or {}
		box:SetShown(g <= groups)
		box.count = #mem
		box.head:SetText(g .. "조")
		local seen, buffs = {}, {}
		for _, p in ipairs(mem) do
			local gb = p.class and GROUP_BUFF[p.class]
			if gb and not seen[gb] then seen[gb] = true; buffs[#buffs + 1] = gb end
		end
		box.buff:SetText(table.concat(buffs, " · "))
		table.sort(mem, function(a, c)
			local o = { TANK = 1, HEALER = 2, DAMAGER = 3 }
			local ao, co = o[a.role or ""] or 4, o[c.role or ""] or 4
			if ao ~= co then return ao < co end
			return a.name < c.name
		end)
		for i, p in ipairs(mem) do
			local row = f.members:Get()
			row.p = p
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -30 - (i - 1) * ROW_H)
			local rt = ROLE_TXT[p.role or ""] or { "·", C.muted }
			row.role:SetText(rt[1])
			row.role:SetTextColor(rt[2][1], rt[2][2], rt[2][3])
			row.name:SetText(Colored(p.name, p.class))
			local gr = self.gear[p.name]
			local low = gr and gr.ilvl and min > 0 and gr.ilvl < min
			row.ilvl:SetText(gr and gr.ilvl and string.format("%.1f", gr.ilvl) or "")
			local ic = low and C.red or C.muted
			row.ilvl:SetTextColor(ic[1], ic[2], ic[3])
		end
	end
	-- 오른쪽
	f.sTexts:Reset()
	local W = CSIDE - 20
	local y = 0
	local function T(text, col, font, size)
		local t = f.sTexts:Get()
		t:SetFont(font or F.sans, Ink:BoostSize(size or 12), "")
		col = col or C.soft
		t:SetTextColor(col[1], col[2], col[3])
		t:SetWidth(W)
		t:SetWordWrap(true)
		t:SetText(text)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", f.side, "TOPLEFT", 0, -y)
		y = y + math.ceil(t:GetStringHeight() or 14) + 6
	end
	local have, total = 0, #COVER
	local lines = {}
	self.compMissing = {}
	for _, c in ipairs(COVER) do
		local ok = true
		for cls, need in pairs(c[2]) do if (classN[cls] or 0) < need then ok = false end end
		if ok then have = have + 1 else self.compMissing[#self.compMissing + 1] = c[1] end
		local label = c[1]
		if c[3] and ok then label = label .. " " .. (classN.PALADIN or 0) .. "개" end
		lines[#lines + 1] = Ink.Mark(ok and "yes" or "no", 12) .. " " .. (ok and label or ("|cffFFB8AE" .. label .. "|r"))
	end
	T(string.format("버프 커버리지 · %d/%d", have, total), C.text, F.bold, 13)
	T(table.concat(lines, "\n"), C.soft, F.sans, 12)
	y = y + 8
	self.compNeeds = {}
	if b then
		T(BossName(b) .. "에 필요한 것", C.accent, F.bold, 13)
		local need = {}
		if b.tanks then
			local ok = roleN.TANK >= b.tanks
			need[#need + 1] = (ok and (Ink.Mark("yes", 12) .. " ") or "|cffE3C07A!|r  ") .. "탱커 " .. b.tanks .. "명 · 지금 " .. roleN.TANK
			if not ok then self.compNeeds[#self.compNeeds + 1] = "탱커 " .. b.tanks .. "명 (지금 " .. roleN.TANK .. ")" end
		end
		if b.healers then
			local ok = roleN.HEALER >= b.healers
			need[#need + 1] = (ok and (Ink.Mark("yes", 12) .. " ") or "|cffE3C07A!|r  ") .. "힐러 " .. b.healers .. "명 · 지금 " .. roleN.HEALER
			if not ok then self.compNeeds[#self.compNeeds + 1] = "힐러 " .. b.healers .. "명 (지금 " .. roleN.HEALER .. ")" end
		end
		for _, r in ipairs(self:Assign(b)) do
			if r.miss then
				need[#need + 1] = Ink.Mark("no", 12) .. " " .. r.what
				self.compNeeds[#self.compNeeds + 1] = r.what
			end
		end
		if #need == 0 then need[1] = Ink.Mark("yes", 12) .. " 맡길 역할이 다 있어요" end
		T(table.concat(need, "\n"), C.soft, F.sans, 12)
		y = y + 8
	end
	T("포에버는 외침 · 공격용 토템 · 저항 오라가 공대 전체에 닿아요.\n조를 가르는 건 같은 조에만 걸리는 버프예요.\n· 헌신의 오라 · 진동 · 마법흡수 토템 → 탱커 조\n· 마나샘 토템 → 힐러 조\n· 피의 서약 → 흑마법사 조", C.muted, F.sans, 11)
end

function M:AnnounceComp()
	local list = RaidRoster()
	if #list == 0 then return end
	local roleN = { TANK = 0, HEALER = 0, DAMAGER = 0 }
	for _, p in ipairs(list) do if p.role then roleN[p.role] = roleN[p.role] + 1 end end
	local lines = { string.format("[FOA] 구성 %d명 · 탱 %d · 힐 %d · 딜 %d", #list, roleN.TANK, roleN.HEALER, roleN.DAMAGER) }
	if self.compMissing and #self.compMissing > 0 then lines[#lines + 1] = "빠진 버프: " .. table.concat(self.compMissing, " · ") end
	local b = self:CompBoss()
	if b and self.compNeeds and #self.compNeeds > 0 then lines[#lines + 1] = BossName(b) .. " 준비 필요: " .. table.concat(self.compNeeds, " · ") end
	local chan = IsInRaid() and "RAID" or (IsInGroup() and "PARTY") or nil
	for i, l in ipairs(lines) do
		C_Timer.After((i - 1) * 0.3, function()
			if chan then Chat(l, chan) else print("|cffFFF468FOA|r " .. l) end
		end)
	end
end

-------------------------------------------------------------------------------
-- 공대 쿨 (공대원이 가진 공생기 · 차단 · 생존기와 대기 시간)
--  자료는 Group.lua 의 차단 · 생존기 쿨 추적 (ns.CDOverview):
--   FOA 쓰는 사람 = 가진 기술 목록 + 쓴 순간 남은 시간을 알려 줘서 정확 (전투 중에도)
--   나머지 = 직업 기본 기술 + 한 번이라도 본 기술 · 시전이 보일 때만 (포에버는 전투 중 남의 시전을 감출 수 있다)
--  기술마다 한 줄: 아이콘 · 이름 · 가진 사람 칩 (✓ 준비 / 남은 시간)
-------------------------------------------------------------------------------
local CDW = 400
local CD_TABS = { { "raid", "공생기" }, { "int", "차단" }, { "def", "생존기" } }

local function FmtCD(s)
	s = math.max(0, math.floor(s + 0.5))
	if s >= 3600 then return string.format("%d시간", math.floor(s / 3600 + 0.5)) end
	if s >= 60 then return string.format("%d:%02d", math.floor(s / 60), s % 60) end
	return s .. "초"
end

local function NewCDRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetSize(CDW - 28, 26)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(22, 22)
	r.icon:SetPoint("TOPLEFT", 0, -2)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = Ink:Text(r, F.semi, 12, C.text, "LEFT")
	r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, -1)
	r.name:SetWidth(CDW - 80)
	return r
end

local function NewCDChip(parent)
	local c = CreateFrame("Frame", nil, parent)
	c:SetHeight(20)
	c:EnableMouse(true)
	c.bg = Ink:Round(c, "BACKGROUND", true, false)
	c.bg:SetAllPoints()
	c.t = Ink:Text(c, F.semi, 11, C.text, "LEFT")
	c.t:SetPoint("LEFT", 7, 0)
	c:SetScript("OnEnter", function(self)
		if not self.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		for i, l in ipairs(self.tip) do
			if i == 1 then GameTooltip:AddLine(l, 1, 1, 1) else Ink.TipLine(GameTooltip, l, C.soft[1], C.soft[2], C.soft[3]) end
		end
		GameTooltip:Show()
	end)
	c:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return c
end

function M:BuildCD()
	local f = CreateFrame("Frame", "FOALeadCD", UIParent)
	f:SetSize(CDW, 200)
	f:SetFrameStrata("MEDIUM")
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:Hide()
	f.bg = Ink:Round(f, "BACKGROUND", false, false, -8)
	f.bg:SetAllPoints()
	f.bg:SetVertexColor(0.05, 0.055, 0.07, 0.92)
	f.bd = Ink:Round(f, "BORDER", false, true, -8)
	f.bd:SetAllPoints()
	f.bd:SetVertexColor(1, 1, 1, 0.10)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) self:StartMoving() end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local sc = self:GetEffectiveScale()
		Ink.db.leadCDPos = { math.floor(self:GetLeft() * sc + 0.5), math.floor(self:GetTop() * sc + 0.5) }
	end)
	f.title = Ink:Text(f, F.bold, 15, C.text, "LEFT")
	f.title:SetPoint("TOPLEFT", 14, -12)
	f.title:SetText("공대 쿨")
	f.sum = Ink:Text(f, F.sans, 11, C.muted, "LEFT")
	f.sum:SetPoint("LEFT", f.title, "RIGHT", 8, -1)
	f.close = CreateFrame("Button", nil, f)
	f.close:SetSize(24, 24)
	f.close:SetPoint("TOPRIGHT", -8, -8)
	f.close.x = Ink:Text(f.close, F.semi, 15, C.muted, "CENTER")
	f.close.x:SetPoint("CENTER", 0, 1)
	f.close.x:SetText("×")
	f.close:SetScript("OnClick", function() f:Hide() end)
	f.tell = Pill(f, 52, 24, "알리기", nil, C.text, 0.06)
	f.tell:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
	f.tell:SetScript("OnClick", function() M:AnnounceCD() end)
	f.tell:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0.12)
		Tip(self, "공대 채팅에 알리기", { "지금 탭의 준비된 기술과 대기 중인 기술" })
	end)
	f.tabs = {}
	local x = 14
	for i, t in ipairs(CD_TABS) do
		local b = Pill(f, 58, 24, t[2], nil, C.text, 0)
		b:SetPoint("TOPLEFT", x, -38)
		b.key = t[1]
		b:SetScript("OnClick", function(self) Ink.db.leadCDTab = self.key; M:PaintCD(true) end)
		f.tabs[i] = b
		x = x + 60
	end
	f.rows = Pool(f, NewCDRow)
	f.chips = Pool(f, NewCDChip)
	f.empty = Ink:Text(f, F.sans, 12, C.muted, "LEFT")
	f.empty:SetWidth(CDW - 28)
	f.empty:SetWordWrap(true)
	f.foot = Ink:Text(f, F.sans, 10, C.muted, "LEFT")
	f.foot:SetWidth(CDW - 28)
	f.foot:SetWordWrap(true)
	f.foot:SetText("FOA 쓰는 사람: 가진 기술 · 남은 시간이 정확해요\n나머지: 전투 중 사용은 게임이 감춰요 · ? = 준비됐는지 모름\n방벽 · 회피처럼 버프가 붙는 생존기는 버프로 확인해요")
	local t = 0
	f:SetScript("OnUpdate", function(_, el)
		t = t + el
		if t < 0.5 then return end
		t = 0
		M:PaintCD()
	end)
	self.cdFrame = f
end

function M:ToggleCD()
	if self.cdFrame and self.cdFrame:IsShown() then self.cdFrame:Hide(); return end
	if not ns.CDOverview then print("|cffFFF468FOA|r 설정에서 \"차단 · 생존기 쿨\"을 켜 주세요"); return end
	if not self.cdFrame then self:BuildCD() end
	local f, p = self.cdFrame, Ink.db.leadCDPos
	f:ClearAllPoints()
	if p then
		local sc = f:GetEffectiveScale()
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1] / sc, p[2] / sc)
	else
		f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -260, -220)
	end
	f:Show()
	self:PaintCD(true)
end

-- 지금 탭의 기술별 목록: { e, who = { { name, class, st, src, told } } }
function M:CDGroups(cat)
	local members = ns.CDOverview and ns.CDOverview() or {}
	local by, order = {}, {}
	for _, m in ipairs(members) do
		for _, it in ipairs(m.list) do
			if it.e.cat == cat then
				local g = by[it.e.name]
				if not g then g = { e = it.e, who = {} }; by[it.e.name] = g; order[#order + 1] = g end
				g.who[#g.who + 1] = { name = m.name, class = m.class, st = it.st, src = it.src, told = m.told }
			end
		end
	end
	table.sort(order, function(a, b)
		if a.e.cls ~= b.e.cls then return a.e.cls < b.e.cls end
		return a.e.ord < b.e.ord
	end)
	return order, #members
end

function M:PaintCD(force)
	local f = self.cdFrame
	if not (f and f:IsShown()) then return end
	local cat = Ink.db.leadCDTab or "raid"
	for _, b in ipairs(f.tabs) do
		local on = b.key == cat
		b.baseA = on and 0.12 or 0
		b.bg:SetVertexColor(1, 1, 1, b.baseA)
		local col = on and C.text or C.soft
		b.label:SetTextColor(col[1], col[2], col[3])
	end
	local groups, nMembers = self:CDGroups(cat)
	f.rows:Reset()
	f.chips:Reset()
	local now = GetTime()
	local y = 72
	local ready, wait, unk = 0, 0, 0
	for _, g in ipairs(groups) do
		local r = f.rows:Get()
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -y)
		r.icon:SetTexture(ns.CDSpellIcon and ns.CDSpellIcon(g.e.id) or 134400)
		r.name:SetText(g.e.name or "?")
		table.sort(g.who, function(a, b)
			local ar, br = a.st and 1 or 0, b.st and 1 or 0
			if ar ~= br then return ar < br end
			return a.name < b.name
		end)
		local x, cy = 30, 20
		local W = CDW - 28
		for _, w in ipairs(g.who) do
			local c = f.chips:Get()
			local txt = Colored(w.name, w.class)
			local tip = { (w.name:gsub("%-.*$", "")) .. " · " .. (g.e.name or "") }
			if w.st then
				local rem = w.st.start + w.st.dur - now
				txt = txt .. "  |cffB4B8BF" .. FmtCD(rem) .. "|r"
				c.bg:SetVertexColor(1, 1, 1, 0.05)
				wait = wait + 1
				local SRC = { guess = "적 시전이 끊긴 순간으로 추정", seen = "시전을 직접 확인", aura = "버프로 확인", comm = "그 사람의 FOA 가 알려 줌", self = "내가 씀", demo = "예시" }
				tip[#tip + 1] = "남은 시간 " .. FmtCD(rem) .. " · " .. (SRC[w.src] or "")
			elseif not w.told then
				-- FOA 를 안 쓰는 사람: 전투 중 사용은 감춰져서 준비됐다고 단정하지 않는다
				txt = txt .. "  |cff8E939B?|r"
				c.bg:SetVertexColor(1, 1, 1, 0.03)
				unk = unk + 1
				tip[#tip + 1] = "준비됐는지 모름 (추정)"
				tip[#tip + 1] = "FOA 를 안 써서 전투 중에 쓴 건 안 보여요"
			else
				txt = txt .. "  |cff6FD39A준비|r"
				c.bg:SetVertexColor(C.green[1], C.green[2], C.green[3], 0.12)
				ready = ready + 1
				tip[#tip + 1] = "준비됨"
			end
			tip[#tip + 1] = w.told and "가진 기술: FOA 가 알려 줌" or "가진 기술: 직업 기본 · 본 적 있음 (특성 기술은 써야 보여요)"
			c.tip = tip
			c.t:SetText(txt)
			local cw = math.ceil(c.t:GetStringWidth()) + 14
			c:SetWidth(cw)
			if x + cw > W and x > 30 then x = 30; cy = cy + 23 end
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", r, "TOPLEFT", x, -cy)
			x = x + cw + 5
		end
		r:SetHeight(cy + 22)
		y = y + cy + 22 + 8
	end
	f.sum:SetText(#groups > 0 and (string.format("준비 %d · 대기 %d", ready, wait) .. (unk > 0 and string.format(" · 모름 %d", unk) or "")) or "")
	f.empty:ClearAllPoints()
	f.empty:SetPoint("TOPLEFT", 14, -y)
	if #groups == 0 then
		f.empty:SetText(nMembers <= 1 and "파티나 공격대에 들어가면 공대원이 가진 기술이 보여요." or "이 종류의 기술을 가진 공대원이 없어요.")
		f.empty:Show()
		y = y + math.ceil(f.empty:GetStringHeight() or 14) + 10
	else
		f.empty:Hide()
	end
	f.foot:ClearAllPoints()
	f.foot:SetPoint("TOPLEFT", 14, -(y + 2))
	y = y + math.ceil(f.foot:GetStringHeight() or 24) + 16
	f:SetHeight(y)
end

function M:AnnounceCD()
	local cat = Ink.db.leadCDTab or "raid"
	local groups = self:CDGroups(cat)
	if #groups == 0 then return end
	local now = GetTime()
	local rdy, wt = {}, {}
	for _, g in ipairs(groups) do
		local a, b = {}, {}
		for _, w in ipairs(g.who) do
			local n = (w.name:gsub("%-.*$", ""))
			if w.st then b[#b + 1] = n .. " " .. FmtCD(w.st.start + w.st.dur - now) else a[#a + 1] = n .. (w.told and "" or "?") end
		end
		if #a > 0 then rdy[#rdy + 1] = g.e.name .. "(" .. table.concat(a, ", ") .. ")" end
		if #b > 0 then wt[#wt + 1] = g.e.name .. "(" .. table.concat(b, ", ") .. ")" end
	end
	local label = ({ raid = "공생기", int = "차단", def = "생존기" })[cat]
	local lines = {}
	if #rdy > 0 then lines[#lines + 1] = "[FOA] 준비된 " .. label .. ": " .. table.concat(rdy, " · ") end
	if #wt > 0 then lines[#lines + 1] = "[FOA] 대기 중 " .. label .. ": " .. table.concat(wt, " · ") end
	local chan = IsInRaid() and "RAID" or (IsInGroup() and "PARTY") or nil
	for i, l in ipairs(lines) do
		C_Timer.After((i - 1) * 0.3, function()
			if chan then Chat(l, chan) else print("|cffFFF468FOA|r " .. l) end
		end)
	end
end

-------------------------------------------------------------------------------
-- 원형 퀵메뉴 (시안 C)
--  단축키(키 설정 › FOA UI › 공대장: 원형 메뉴) → 커서 자리에 원이 열리고, 누르면 실행 · 원이 닫힌다
--   바깥 8: 바닥 징표 (왼쪽 설치 · 오른쪽 지우기) · 안쪽 6: 빠른 콜 · 가운데: 전투 준비
--  원 · 버튼 모두 보안 버튼(SecureHandler)이라 전투 중에도 열고 쓸 수 있다.
--  다시 단축키 · 아래 × 로 닫기. 빠른 콜 글은 전투 밖에서 권한에 맞춰 (공격대 경보 / 공격대 / 파티) 바뀐다.
-------------------------------------------------------------------------------
local RING_SIZE, RING_R, RING_Q = 300, 112, 62
local RING_ORDER = { 8, 4, 1, 7, 2, 3, 6, 5 } -- 위부터 시계 방향: 해골 · 가위표 · 네모 · 달 · 세모 · 마름모 · 동그라미 · 별

function M:BuildRing()
	local keyDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")
	local ring = CreateFrame("Frame", "FOALeadRing", UIParent, "SecureHandlerBaseTemplate")
	ring:SetSize(RING_SIZE, RING_SIZE)
	ring:SetFrameStrata("DIALOG")
	ring:SetPoint("CENTER")
	ring:Hide()
	local disc = Ink.tex.disc or Ink.tex.white
	ring.bg = ring:CreateTexture(nil, "BACKGROUND", nil, -8)
	ring.bg:SetTexture(disc)
	ring.bg:SetAllPoints()
	ring.bg:SetVertexColor(0.05, 0.055, 0.07, 0.88)
	ring.mid = ring:CreateTexture(nil, "BACKGROUND", nil, -7)
	ring.mid:SetTexture(disc)
	ring.mid:SetSize((RING_Q + 40) * 2, (RING_Q + 40) * 2)
	ring.mid:SetPoint("CENTER")
	ring.mid:SetVertexColor(1, 1, 1, 0.045)
	ring.label = Ink:Text(ring, F.bold, 14, C.text, "CENTER")
	ring.label:SetPoint("TOP", ring, "BOTTOM", 0, -10)
	ring.hint = Ink:Text(ring, F.sans, 11, C.muted, "CENTER")
	ring.hint:SetPoint("TOP", ring.label, "BOTTOM", 0, -4)
	ring.hint:SetText("누르면 실행 · 다시 단축키나 × 로 닫기")
	self.ring = ring

	local function Hover(b, text)
		b:SetScript("OnEnter", function(self)
			self.hl:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.22)
			ring.label:SetText(self.tipText or text)
		end)
		b:SetScript("OnLeave", function(self)
			self.hl:SetVertexColor(1, 1, 1, self.baseA or 0.06)
			ring.label:SetText("")
		end)
	end
	local function Secure(name, w, h, x, y, round)
		local b = CreateFrame("Button", name, ring, "SecureActionButtonTemplate")
		b:SetSize(w, h)
		b:SetPoint("CENTER", ring, "CENTER", x, y)
		b:RegisterForClicks(keyDown and "AnyDown" or "AnyUp")
		-- 실행 시점을 등록과 묶어 둔다 (나중에 게임 설정을 바꿔도 원이 먼저 닫혀 클릭이 사라지지 않게)
		b:SetAttribute("useOnKeyDown", keyDown and true or false)
		if round then
			b.hl = b:CreateTexture(nil, "BACKGROUND")
			b.hl:SetTexture(disc)
			b.hl:SetAllPoints()
		else
			b.hl = Ink:Round(b, "BACKGROUND", true, false)
			b.hl:SetAllPoints()
		end
		b.baseA = 0.06
		b.hl:SetVertexColor(1, 1, 1, b.baseA)
		-- 누른 뒤 원 닫기 (보안 처리라 전투 중에도)
		ring:WrapScript(b, "OnClick", "return nil, true", "owner:Hide()")
		return b
	end
	-- 바닥 징표 8
	for i, wm in ipairs(RING_ORDER) do
		local a = math.rad(90 - (i - 1) * 45)
		local b = Secure("FOALeadRingM" .. i, 50, 50, math.cos(a) * RING_R, math.sin(a) * RING_R, true)
		SetMarkerAttrs(b, wm)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetTexture(RT_TEX .. WM[wm].rt)
		b.icon:SetSize(24, 24)
		b.icon:SetPoint("CENTER")
		Hover(b, "바닥 징표 · " .. WM[wm].name .. "  (오른쪽 클릭 지우기)")
	end
	-- 빠른 콜 6
	ring.calls = {}
	local CALLS = { "모여", "흩어져", "멈춰", "쿨 써요", "탱 교대", "뒤로" }
	for i, t in ipairs(CALLS) do
		local a = math.rad(90 - (i - 1) * 60)
		local b = Secure("FOALeadRingQ" .. i, 58, 26, math.cos(a) * RING_Q, math.sin(a) * RING_Q, false)
		b:SetAttribute("type", "macro")
		b.text = t
		b.label = Ink:Text(b, F.bold, 12, C.text, "CENTER")
		b.label:SetPoint("CENTER", 0, 0)
		b.label:SetText(t)
		Hover(b, t)
		ring.calls[i] = b
	end
	-- 가운데: 전투 준비
	local c = Secure("FOALeadRingReady", 70, 70, 0, 0, true)
	c:SetAttribute("type", "macro")
	c:SetAttribute("macrotext", "/readycheck")
	c.baseA = 0.12
	c.hl:SetVertexColor(C.green[1], C.green[2], C.green[3], 0.14)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetTexture(Ink.icon("Check"))
	c.icon:SetSize(18, 18)
	c.icon:SetPoint("CENTER", 0, 7)
	c.icon:SetVertexColor(C.green[1], C.green[2], C.green[3])
	c.t = Ink:Text(c, F.bold, 12, C.green, "CENTER")
	c.t:SetPoint("CENTER", 0, -11)
	c.t:SetText("전준")
	Hover(c, "전투 준비 확인")
	-- 닫기 (보안: 원 숨기기)
	local x = CreateFrame("Button", "FOALeadRingClose", ring, "SecureHandlerClickTemplate")
	x:SetSize(26, 26)
	x:SetPoint("BOTTOM", ring, "BOTTOM", 0, 6)
	x:SetFrameRef("ring", ring)
	x:SetAttribute("_onclick", [[ self:GetFrameRef("ring"):Hide() ]])
	x.t = Ink:Text(x, F.semi, 16, C.muted, "CENTER")
	x.t:SetPoint("CENTER", 0, 1)
	x.t:SetText("×")
	-- 단축키: 커서 자리에 열기 / 닫기
	local key = CreateFrame("Button", "FOALeadRingKey", UIParent, "SecureHandlerClickTemplate")
	key:SetFrameRef("ring", ring)
	key:SetAttribute("_onclick", [[
		local ring = self:GetFrameRef("ring")
		if ring:IsShown() then ring:Hide() return end
		ring:ClearAllPoints()
		ring:SetPoint("CENTER", "$cursor")
		ring:Show()
	]])
	self:RingCalls()
end

-- 빠른 콜 글 (전투 밖에서만 바꿀 수 있다)
function M:RingCalls()
	local ring = self.ring
	if not ring or InCombatLockdown() then return end
	local cmd = IsInRaid() and (IsLead() and "/rw " or "/ra ") or (IsInGroup() and "/p " or "/rw ")
	for _, b in ipairs(ring.calls) do b:SetAttribute("macrotext", cmd .. b.text) end
end

-------------------------------------------------------------------------------
-- 단축키 버튼 (키 설정 › FOA UI)
-------------------------------------------------------------------------------
local function KeyButton(name, fn)
	local b = CreateFrame("Button", name, UIParent)
	b:Hide()
	b:SetScript("OnClick", fn)
	return b
end

_G["BINDING_NAME_CLICK FOALeadWarnKey:LeftButton"] = "공대장: 경보 입력"
_G["BINDING_NAME_CLICK FOALeadJournalKey:LeftButton"] = "공대장: 공략 저널"
_G["BINDING_NAME_CLICK FOALeadCompKey:LeftButton"] = "공대장: 공대 구성"
_G["BINDING_NAME_CLICK FOALeadCDKey:LeftButton"] = "공대장: 공대 쿨"
_G["BINDING_NAME_CLICK FOALeadRingKey:LeftButton"] = "공대장: 원형 메뉴 (커서 자리에 열기)"
_G["BINDING_NAME_CLICK FOALeadReadyKey:LeftButton"] = "공대장: 전투 준비 확인"
_G["BINDING_NAME_CLICK FOALeadPullKey:LeftButton"] = "공대장: 풀 카운트 10초"
_G["BINDING_NAME_CLICK FOALeadMarkClear:LeftButton"] = "공대장: 바닥 징표 모두 지우기"
for i, w in ipairs(WM) do
	_G["BINDING_NAME_CLICK FOALeadMark" .. i .. ":LeftButton"] = "공대장: 바닥 징표 " .. w.name
end

-------------------------------------------------------------------------------
function M:Init()
	self:Index()
	KeyButton("FOALeadWarnKey", function() M:ToggleWarn() end)
	KeyButton("FOALeadJournalKey", function() M:ToggleJournal() end)
	KeyButton("FOALeadReadyKey", function() M:ReadyCheck() end)
	KeyButton("FOALeadPullKey", function() M:Pull(10) end)
	SLASH_FOALEAD1 = "/공략"
	SLASH_FOALEAD2 = "/foaj"
	SlashCmdList.FOALEAD = function() M:ToggleJournal() end
	SLASH_FOALEADCD1 = "/쿨"
	SLASH_FOALEADCD2 = "/공대쿨"
	SlashCmdList.FOALEADCD = function() M:ToggleCD() end
	KeyButton("FOALeadCDKey", function() M:ToggleCD() end)
	SLASH_FOALEADCOMP1 = "/구성"
	SlashCmdList.FOALEADCOMP = function() M:ToggleComp() end
	KeyButton("FOALeadCompKey", function() M:ToggleComp() end)
	SLASH_FOALEADBAR1 = "/공대장"
	SlashCmdList.FOALEADBAR = function()
		M.testing = not M.testing
		M:UpdateVis()
		print("|cffFFF468FOA|r 공대장 줄 " .. (M.testing and "미리 보기 켬 (혼자여도 보임 · 다시 /공대장 으로 끔)" or "미리 보기 끔"))
	end
	if Ink.db.lead ~= false then
		self:BuildStrip()
		if Ink.db.leadRing ~= false then pcall(self.BuildRing, self) end
	end
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
	if TooltipDataProcessor and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt) pcall(OnUnitTip, tt) end)
	end
	local e = CreateFrame("Frame")
	for _, n in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
		"READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "CHAT_MSG_ADDON", "INSPECT_READY",
		"PLAYER_EQUIPMENT_CHANGED", "UPDATE_INVENTORY_DURABILITY" }) do
		pcall(e.RegisterEvent, e, n)
	end
	local rosterQ, equipQ = false, false
	e:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
		if event == "READY_CHECK" then
			pcall(M.RC_Start, M, a2)
		elseif event == "READY_CHECK_CONFIRM" then
			pcall(M.RC_Confirm, M, a1, a2)
		elseif event == "READY_CHECK_FINISHED" then
			pcall(M.RC_Finish, M)
		elseif event == "CHAT_MSG_ADDON" then
			if not issecret(a1) and a1 == PREFIX then pcall(M.OnComm, M, a2, a4) end
		elseif event == "INSPECT_READY" then
			pcall(M.OnInspectReady, M, a1)
		elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UPDATE_INVENTORY_DURABILITY" then
			if not equipQ then
				equipQ = true
				C_Timer.After(5, function() equipQ = false; M:SendGear() end)
			end
		elseif event == "PLAYER_REGEN_ENABLED" then
			if M.pendingVis then M:UpdateVis() end
			M:RunInspect()
		else
			M:UpdateVis()
			if not rosterQ then
				rosterQ = true
				C_Timer.After(3, function()
					rosterQ = false
					if IsInGroup() then
						M:SendGear()
						if M.lead then M:AskGear(); M:QueueInspect() end
					end
				end)
			end
		end
	end)
end
