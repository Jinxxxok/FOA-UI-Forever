-- FOA UI · 보스 알림 (DBM / BigWigs 같은 역할)
--  12.x 부터 보스 패턴 정보는 블리자드가 직접 내려 준다 (C_EncounterTimeline / C_EncounterWarnings).
--  그 데이터를 FOA 디자인으로 보여 준다.
--   · 패턴 타이머 막대: 다음에 올 기술이 가까운 순서대로 (아이콘 · 이름 · 남은 시간 · 얇은 진행 막대)
--   · 경고 문구: 화면 위쪽 가운데 유리 띠 (치명적인 기술은 붉은 테두리 · 빛, 남은 초 · 진행 줄, 시전 대상 칩)
--  블리자드 기본 타이머/경고 창은 숨긴다. 기술 이름·아이콘은 비공개 값이라 그대로 위젯에 넘긴다.
--  0.77.0: 포에버 새 공격대(하이잘 정상 · 지하굴)는 블리자드 타임라인이 비어 있어 막대가 안 떴다
--   → BossTimers.lua(보스별 시간 자료) + BossScript.lua(엔진)가 전투 시작부터 직접 시간을 재고 보스 시전으로 맞춘다.

local _, ns = ...
local Ink = ns.Ink
local M = Ink:Module("Boss")
local F, C = Ink.font, Ink.c
local plain = Ink.plain

local BAR_W, BAR_H, BAR_GAP, MAX_BARS = 270, 30, 6, 7

local TL = C_EncounterTimeline
local WR = C_EncounterWarnings

-------------------------------------------------------------------------------
-- 타이머 막대
--  [아이콘] [ 이름 ················ 12.3 ]   ← 막대 전체가 남은 시간만큼 옅게 채워지고
--                                             채움 끝에 밝은 빛 줄기(스파크)
--  5초 이하: 시간 빨강 + 테두리 빛 깜빡임 + 살짝 커짐 / 0초: "지금"
-------------------------------------------------------------------------------
local function NewBar(parent)
	local b = CreateFrame("Frame", nil, parent)
	b:SetSize(BAR_W, BAR_H)

	-- 아이콘 (둥근 사각 + 기술 색 테두리)
	b.ic = CreateFrame("Frame", nil, b)
	b.ic:SetSize(BAR_H, BAR_H)
	b.ic:SetPoint("LEFT")
	b.ic.bg = Ink:Round(b.ic, "BACKGROUND", true, false, -8)
	b.ic.bg:SetAllPoints()
	b.ic.bg:SetVertexColor(0, 0, 0, 0.7)
	b.icon = b.ic:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 2, -2)
	b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local m = b.ic:CreateMaskTexture()
	m:SetTexture(Ink.tex.round4, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	m:SetAllPoints(b.icon)
	b.icon:AddMaskTexture(m)
	b.ic.bd = Ink:Round(b.ic, "OVERLAY", true, true)
	b.ic.bd:SetAllPoints()

	-- 몸통
	b.body = CreateFrame("Frame", nil, b)
	b.body:SetPoint("TOPLEFT", b.ic, "TOPRIGHT", 5, 0)
	b.body:SetPoint("BOTTOMRIGHT")
	b.bg = Ink:Round(b.body, "BACKGROUND", true, false, -8)
	b.bg:SetAllPoints()
	b.bg:SetVertexColor(0.035, 0.04, 0.052, 0.88)
	b.glow = b.body:CreateTexture(nil, "BACKGROUND", nil, -8)
	b.glow:SetTexture(Ink.tex.glow)
	b.glow:SetPoint("TOPLEFT", -16, 14)
	b.glow:SetPoint("BOTTOMRIGHT", 16, -14)
	b.glow:SetVertexColor(C.red[1], C.red[2], C.red[3])
	b.glow:SetAlpha(0)

	b.bar = CreateFrame("StatusBar", nil, b.body)
	b.bar:SetPoint("TOPLEFT", 1, -1)
	b.bar:SetPoint("BOTTOMRIGHT", -1, 1)
	b.bar:SetStatusBarTexture(Ink.tex.white)
	b.bar:SetMinMaxValues(0, 1)
	b.bar:SetValue(1)
	b.spark = b.bar:CreateTexture(nil, "OVERLAY")
	b.spark:SetTexture(Ink.tex.glow)
	b.spark:SetBlendMode("ADD")
	b.spark:SetSize(14, BAR_H + 6)
	b.spark:SetPoint("CENTER", b.bar:GetStatusBarTexture(), "RIGHT", 0, 0)
	b.edge = b.bar:CreateTexture(nil, "OVERLAY", nil, 1)
	b.edge:SetWidth(2)
	b.edge:SetPoint("TOPRIGHT", b.bar:GetStatusBarTexture(), "TOPRIGHT")
	b.edge:SetPoint("BOTTOMRIGHT", b.bar:GetStatusBarTexture(), "BOTTOMRIGHT")
	b.edge:SetColorTexture(1, 1, 1, 0.9)
	b.bd = Ink:Round(b.body, "BORDER", true, true, -8)
	b.bd:SetAllPoints()
	b.bd:SetVertexColor(1, 1, 1, 0.07)

	b.text = CreateFrame("Frame", nil, b.body)
	b.text:SetAllPoints()
	b.text:SetFrameLevel(b.bar:GetFrameLevel() + 2)
	b.name = Ink:Text(b.text, F.semi, 12, C.text, "LEFT")
	b.name:SetPoint("LEFT", 10, 0)
	b.name:SetWidth(BAR_W - BAR_H - 70)
	b.time = Ink:Text(b.text, F.latinB, 14, C.text, "RIGHT")
	b.time:SetPoint("RIGHT", -10, 0)
	b:Hide()
	return b
end

local function SetColor(b, r, g, bl)
	b.bar:SetStatusBarColor(r, g, bl, 0.24)
	b.spark:SetVertexColor(r, g, bl, 0.9)
	b.ic.bd:SetVertexColor(r, g, bl, 0.9)
end

local function TimeText(sec)
	sec = plain(sec)
	if not sec then return "" end
	if sec <= 0.05 then return "0.0" end
	if sec < 10 then return string.format("%.1f", sec) end
	if sec < 60 then return string.format("%d", sec) end
	return string.format("%d:%02d", math.floor(sec / 60), math.floor(sec % 60))
end

-- 남은 시간에 따른 강조 (5초 이하)
local function Urgency(b, rem)
	local soon = rem and rem <= 5
	local c = soon and C.red or C.text
	b.time:SetTextColor(c[1], c[2], c[3])
	if soon then
		local pulse = 0.5 + 0.5 * math.sin(GetTime() * 9)
		b.glow:SetAlpha(0.18 + 0.22 * pulse)
		b.bd:SetVertexColor(C.red[1], C.red[2], C.red[3], 0.35 + 0.3 * pulse)
	else
		b.glow:SetAlpha(0)
		b.bd:SetVertexColor(1, 1, 1, 0.07)
	end
end

-- BossScript.lua (FOA 보스 타이머) 가 같은 막대를 쓴다
M.BarSetColor, M.BarTimeText, M.BarUrgency, M.MAX_BARS = SetColor, TimeText, Urgency, MAX_BARS

function M:BuildBars()
	local f = CreateFrame("Frame", "FOABossBars", Ink.root)
	f:SetSize(BAR_W, MAX_BARS * (BAR_H + BAR_GAP))
	self.barFrame = f
	-- 머리글
	f.title = Ink:Text(f, F.semi, 11, C.muted, "LEFT")
	f.title:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 2, 6)
	f.title:SetText("보스 패턴")
	f.accent = f:CreateTexture(nil, "ARTWORK")
	f.accent:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.95)
	f.accent:SetSize(16, 2)
	f.accent:SetPoint("BOTTOMLEFT", f.title, "TOPLEFT", 0, 3)
	f.title:Hide()
	f.accent:Hide()
	f.headerOn = false
	self.bars = {}
	for i = 1, MAX_BARS do
		local b = NewBar(f)
		b:SetPoint("TOPLEFT", 0, -(i - 1) * (BAR_H + BAR_GAP))
		self.bars[i] = b
	end
	Ink:Movable("bossBars", "보스 타이머", f, "center", 1240, 330)
end

-- 테스트용 가짜 패턴 (이름, 아이콘, 주기, 색)
local FAKE = {
	{ "어둠의 심연", 136201, 9, C.red },
	{ "공허 일격", 136222, 14, C.orange },
	{ "화염 폭풍", 135807, 21, C.orange },
	{ "그림자 사슬", 136122, 30, C.mana },
	{ "분노의 포효", 132117, 45, C.soft },
}

-- "보스 패턴" 머리글은 막대가 하나라도 있을 때만
function M:Header(on)
	local f = self.barFrame
	if not f or f.headerOn == on then return end
	f.headerOn = on
	f.title:SetShown(on)
	f.accent:SetShown(on)
end

function M:PaintFake()
	local now = GetTime()
	self.fakeStart = self.fakeStart or now
	local list = {}
	for i, d in ipairs(FAKE) do
		local period = d[3] + 2
		local t = (now - self.fakeStart + i * 1.7) % period
		list[#list + 1] = { d = d, rem = d[3] - t }
	end
	table.sort(list, function(a, b) return a.rem < b.rem end)
	for i = 1, MAX_BARS do
		local b, e = self.bars[i], list[i]
		if e then
			local d = e.d
			b.icon:SetTexture(d[2])
			b.name:SetText(d[1])
			SetColor(b, d[4][1], d[4][2], d[4][3])
			b.bar:SetMinMaxValues(0, d[3])
			b.bar:SetValue(math.max(0, e.rem))
			b.time:SetText(TimeText(math.max(0, e.rem)))
			Urgency(b, e.rem)
			b:Show()
		else
			b:Hide()
		end
	end
	self:Header(#list > 0)
end

function M:UpdateBars(full)
	if not self.bars then return end
	if self.testing then return self:PaintFake() end
	-- 0.77.0: FOA 보스 타이머 자료가 있는 전투(포에버 공격대)는 FOA 막대 (블리자드 타임라인은 이 보스들에 비어 있다)
	if self.ScriptActive and self:ScriptActive() then
		self.scriptBars = true
		return self:PaintScript()
	end
	if self.scriptBars then
		self.scriptBars = nil
		full = true
		for _, b in ipairs(self.bars) do b.sid, b.sck, b.stxt = nil, nil, nil end
	end
	local ok, list = pcall(TL.GetSortedEventList, MAX_BARS, nil, true, true)
	if not ok or type(list) ~= "table" then list = {} end
	for i = 1, MAX_BARS do
		local b = self.bars[i]
		local id = list[i]
		if id then
			if full or b.id ~= id then
				b.id = id
				local okI, info = pcall(TL.GetEventInfo, id)
				if okI and info then
					b.icon:SetTexture(info.iconFileID)
					b.name:SetText(info.spellName or "")
				end
				local okT, dur = pcall(TL.GetEventTimer, id)
				if okT and dur and b.bar.SetTimerDuration then
					pcall(b.bar.SetTimerDuration, b.bar, dur, Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate)
				end
				SetColor(b, C.orange[1], C.orange[2], C.orange[3])
				local okC, col = pcall(TL.GetEventColor, id)
				if okC and col then
					pcall(function()
						local r, g, bl = col:GetRGB()
						SetColor(b, r, g, bl)
					end)
				end
			end
			local okR, rem = pcall(TL.GetEventTimeRemaining, id)
			rem = okR and plain(rem) or nil
			b.time:SetText(TimeText(rem))
			Urgency(b, rem)
			b:Show()
		else
			b.id = nil
			b:Hide()
		end
	end
	self:Header(list[1] ~= nil)
end

-------------------------------------------------------------------------------
-- 경고 문구 (A안 · 유리 띠, 0.66.61)
--  ┌──────────────────────────────────────────────┐
--  │ [아이콘]  깊은 숨결                        4.2 │  ← 어두운 반투명 띠 · 둥근 모서리 · 1px 테두리
--  │           옆으로 피하세요 · 머리 앞 일직선      │     오른쪽 남은 초 · 아래 얇은 진행 줄이 줄어든다
--  │  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
--  └──────────────────────────────────────────────┘
--  · 치명적: 붉은 테두리 + 바깥 붉은 빛 + 큰 띠(아이콘 40 · 제목 21) · 초와 진행 줄 빨강
--  · 나를 노림: 붉은 테두리 · 대상 칩 붉게 + "나" 표시 · 초와 진행 줄 빨강
--  · 보통: 흰 10% 테두리 · 초와 진행 줄 금색
--  치명적 · 나 여부는 전투 중 비공개 참/거짓일 수 있어 빨강 층을 따로 두고 SetAlphaFromBoolean 으로 켠다
--  새 경고가 맨 위, 아래로 8 간격으로 쌓인다 (최대 3줄)
-------------------------------------------------------------------------------
-- 0.73.1: 띠를 줄였다 (480 · 60/48 → 400 · 50/40) · 기본 자리는 화면 가운데 (예전엔 폭을 줄이며 x 를 안 고쳐 왼쪽으로 110 치우쳤다)
local WARN_W, WARN_GAP = 400, 6
local WARN_H_BIG, WARN_H = 50, 40
local RED = { 1, 0.42, 0.37 }            -- FF6B5E
local RED_TXT = { 1, 0.55, 0.49 }        -- FF8C7E (남은 초)
local RED_SUB = { 1, 0.72, 0.68 }        -- FFB8AE (치명적 설명 줄)

-- 참/거짓(비공개일 수 있음)으로 투명도: 공개 값이면 그냥, 비공개면 SetAlphaFromBoolean
local function BoolAlpha(r, v, on, off)
	if v == nil then r:SetAlpha(off); return end
	local pv = plain(v)
	if pv ~= nil then r:SetAlpha(pv and on or off); return end
	if r.SetAlphaFromBoolean then
		pcall(r.SetAlphaFromBoolean, r, v, on, off)
	else
		r:SetAlpha(off)
	end
end

local function NewWarn(parent)
	local w = CreateFrame("Frame", nil, parent)
	w:SetSize(WARN_W, WARN_H)
	w.h = WARN_H

	-- 바깥 붉은 빛 (치명적)
	w.glow = w:CreateTexture(nil, "BACKGROUND", nil, -8)
	w.glow:SetTexture(Ink.tex.glow)
	w.glow:SetPoint("TOPLEFT", -34, 26)
	w.glow:SetPoint("BOTTOMRIGHT", 34, -26)
	w.glow:SetVertexColor(RED[1], RED[2], RED[3])
	w.glow:SetAlpha(0)
	-- 띠 바탕: 보통(푸른 검정 78%) 위에 치명적이면 붉은 검정 86%
	w.bg = Ink:Round(w, "BACKGROUND", false, false, -7)
	w.bg:SetAllPoints()
	w.bg:SetVertexColor(12 / 255, 13 / 255, 17 / 255, 0.78)
	w.bgR = Ink:Round(w, "BACKGROUND", false, false, -6)
	w.bgR:SetAllPoints()
	w.bgR:SetVertexColor(16 / 255, 10 / 255, 10 / 255, 0.9)
	w.bgR:SetAlpha(0)
	-- 테두리: 흰 10% · 치명적 붉은 80% · 나를 노림 붉은 65%
	w.edge = Ink:Round(w, "BORDER", false, true)
	w.edge:SetAllPoints()
	w.edge:SetVertexColor(1, 1, 1, 0.10)
	w.edgeD = Ink:Round(w, "BORDER", false, true, 1)
	w.edgeD:SetAllPoints()
	w.edgeD:SetVertexColor(RED[1], RED[2], RED[3], 0.8)
	w.edgeD:SetAlpha(0)
	w.edgeM = Ink:Round(w, "BORDER", false, true, 2)
	w.edgeM:SetAllPoints()
	w.edgeM:SetVertexColor(RED[1], RED[2], RED[3], 0.65)
	w.edgeM:SetAlpha(0)

	-- 아이콘 (둥근 마스크)
	w.icon = w:CreateTexture(nil, "ARTWORK")
	w.icon:SetSize(26, 26)
	w.icon:SetPoint("LEFT", 9, 1)
	w.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local m = w:CreateMaskTexture()
	m:SetTexture(Ink.tex.mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	m:SetAllPoints(w.icon)
	w.icon:AddMaskTexture(m)

	-- 남은 초 (금색 · 빨강 층 둘: 치명적 / 나)
	w.time = Ink:Text(w, F.latinB, 16, C.gold, "RIGHT")
	w.time:SetPoint("RIGHT", -13, 1)
	w.time:SetWidth(50)
	w.timeD = Ink:Text(w, F.latinB, 16, RED_TXT, "RIGHT")
	w.timeD:SetAllPoints(w.time)
	w.timeM = Ink:Text(w, F.latinB, 16, RED_TXT, "RIGHT")
	w.timeM:SetAllPoints(w.time)
	w.timeD:SetAlpha(0); w.timeM:SetAlpha(0)

	-- 제목 · 설명 줄
	w.text = Ink:Text(w, F.bold, 15, C.text, "LEFT")
	w.text:SetShadowOffset(1, -1)
	w.tag = Ink:Text(w, F.semi, 11, C.gold, "LEFT")
	w.tag:Hide()

	-- 대상 칩: ( 대상  이름 ) 나
	local chip = CreateFrame("Frame", nil, w)
	chip:SetSize(10, 20)
	chip.bg = Ink:Round(chip, "BACKGROUND", true)
	chip.bg:SetVertexColor(1, 1, 1, 0.07)
	chip.bgR = Ink:Round(chip, "BACKGROUND", true, false, 1)
	chip.bgR:SetVertexColor(RED[1], RED[2], RED[3], 0.18)
	chip.bgR:SetAlpha(0)
	chip.lbl = Ink:Text(chip, F.semi, 11, C.soft, "LEFT")
	chip.lbl:SetText("대상")
	chip.lbl:SetPoint("LEFT", chip, "LEFT", 8, 0)
	chip.name = Ink:Text(chip, F.bold, 13, C.text, "LEFT")
	chip.name:SetPoint("LEFT", chip.lbl, "RIGHT", 6, 0)
	chip.bg:SetPoint("TOPLEFT", chip, "TOPLEFT", 0, 0)
	chip.bg:SetPoint("BOTTOMLEFT", chip, "BOTTOMLEFT", 0, 0)
	chip.bg:SetPoint("RIGHT", chip.name, "RIGHT", 9, 0)
	chip.bgR:SetAllPoints(chip.bg)
	-- "나": 빨간 작은 딱지 (칩 바로 오른쪽)
	chip.me = Ink:Round(chip, "ARTWORK", true)
	chip.me:SetVertexColor(RED[1], RED[2], RED[3], 1)
	chip.me:SetSize(22, 16)
	chip.me:SetPoint("LEFT", chip.bg, "RIGHT", 5, 0)
	chip.meT = Ink:Text(chip, F.bold, 11, { 0.1, 0.06, 0.04 }, "CENTER")
	chip.meT:SetText("나")
	chip.meT:SetShadowOffset(0, 0)
	chip.meT:SetPoint("CENTER", chip.me, "CENTER", 0, 0)
	chip.me:SetAlpha(0); chip.meT:SetAlpha(0)
	chip:Hide()
	w.chip = chip
	-- 옛 이름 (다른 곳에서 w.who 를 본다)
	w.who = chip.name

	-- 진행 줄: 띠 아래 안쪽 (모서리 둥근 곳은 피해 좌우 10 안쪽) · 금색 / 빨강 층 · 비례 축소 애니메이션
	local bar = CreateFrame("Frame", nil, w)
	bar:SetPoint("BOTTOMLEFT", 10, 4)
	bar:SetPoint("BOTTOMRIGHT", -10, 4)
	bar:SetHeight(2)
	bar.track = bar:CreateTexture(nil, "ARTWORK")
	bar.track:SetAllPoints()
	bar.track:SetColorTexture(1, 1, 1, 0.08)
	local fill = CreateFrame("Frame", nil, bar)
	fill:SetAllPoints()
	fill.g = fill:CreateTexture(nil, "ARTWORK", nil, 1)
	fill.g:SetAllPoints()
	fill.g:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
	fill.d = fill:CreateTexture(nil, "ARTWORK", nil, 2)
	fill.d:SetAllPoints()
	fill.d:SetColorTexture(RED[1], RED[2], RED[3], 1)
	fill.m = fill:CreateTexture(nil, "ARTWORK", nil, 3)
	fill.m:SetAllPoints()
	fill.m:SetColorTexture(RED[1], RED[2], RED[3], 1)
	fill.d:SetAlpha(0); fill.m:SetAlpha(0)
	local dg = fill:CreateAnimationGroup()
	local sc = dg:CreateAnimation("Scale")
	sc:SetOrigin("LEFT", 0, 0)
	sc:SetScaleFrom(1, 1)
	sc:SetScaleTo(0.002, 1)
	dg:SetScript("OnFinished", function() fill:SetAlpha(0) end)
	fill.drain, fill.drainScale = dg, sc
	bar.fill = fill
	w.bar = bar
	w.line = bar -- FX.AttachBossWarn: 나타날 때 진행 줄이 가운데서 펼쳐진다

	local ag = w:CreateAnimationGroup()
	local s1 = ag:CreateAnimation("Scale")
	s1:SetScaleFrom(1.08, 1.08)
	s1:SetScaleTo(1, 1)
	s1:SetDuration(0.16)
	s1:SetSmoothing("OUT")
	local a1 = ag:CreateAnimation("Alpha")
	a1:SetFromAlpha(0)
	a1:SetToAlpha(1)
	a1:SetDuration(0.14)
	w.pop = ag
	if ns.FX then pcall(ns.FX.AttachBossWarn, w) end
	w:Hide()
	return w
end

-- 크기(큰 띠 / 보통)와 아이콘 · 제목 · 설명 줄 자리
local function WarnLayout(w, big, hasTag, noIcon)
	local h = big and WARN_H_BIG or WARN_H
	w.h = h
	w:SetHeight(h)
	local isz = big and 32 or 26
	if noIcon then w.icon:SetSize(1, isz) else w.icon:SetSize(isz, isz) end
	w.icon:SetShown(not noIcon)
	local tsz = Ink:BoostSize(big and 18 or 15)
	w.text:SetFont(F.bold, tsz, "")
	local nsz = Ink:BoostSize(big and 20 or 16)
	for _, t in ipairs({ w.time, w.timeD, w.timeM }) do t:SetFont(F.latinB, nsz, "") end
	w.bar:SetHeight(big and 3 or 2)
	local gap = noIcon and 4 or 10
	w.text:ClearAllPoints()
	w.tag:ClearAllPoints()
	if hasTag then
		w.text:SetPoint("BOTTOMLEFT", w.icon, "RIGHT", gap, 0)
		w.tag:SetPoint("TOPLEFT", w.icon, "RIGHT", gap, -2)
		w.tag:SetPoint("RIGHT", w.time, "LEFT", -10, 0)
	else
		w.text:SetPoint("LEFT", w.icon, "RIGHT", gap, 0)
	end
	w.text:SetPoint("RIGHT", w.time, "LEFT", -10, 0)
end

function M:BuildWarnings()
	local f = CreateFrame("Frame", "FOABossWarnings", Ink.root)
	f:SetSize(WARN_W, WARN_H_BIG + 2 * (WARN_H + WARN_GAP))
	f:SetFrameStrata("HIGH")
	self.warnFrame = f
	self.warns = {}
	for i = 1, 3 do
		local w = NewWarn(f)
		w:SetPoint("TOP", 0, -(i - 1) * (WARN_H + WARN_GAP))
		self.warns[i] = w
	end
	self.warnIdx = 0
	Ink:Movable("bossWarn", "보스 경고", f, "center", 960 - WARN_W / 2, 220)
end

-------------------------------------------------------------------------------
-- 보스 디버프 대상 (DBM 의 "징표 대상: A, B" 같은 것)
--  보스 전투 중 공격대원에게 붙은, 게임이 "전투 중 공격대 창에 보여 줄" 해로운 효과(HARMFUL|RAID_IN_COMBAT)를
--  누가 걸렸는지 아이콘 · 이름 · 남은 시간으로 경고 띠 오른쪽에. 나면 붉은 테두리.
--  전투 중 오라 정보는 비공개라 무슨 기술인지 골라내지는 못하고 아이콘을 그대로 보여 준다 (달 징표 · 암영 징표처럼 아이콘으로 구분)
--  게임이 아예 숨기는 효과(개인 오라)는 애드온에 안 보여서 여기 안 나온다
-------------------------------------------------------------------------------
local DEB_ROWS, DEB_W, DEB_H = 8, 190, 22
function M:BuildDebuffs()
	local f = CreateFrame("Frame", "FOABossDebuffs", Ink.root)
	f:SetSize(DEB_W, 18 + DEB_ROWS * (DEB_H + 3))
	f:SetFrameStrata("HIGH")
	f.head = Ink:Text(f, F.semi, 11, C.gold, "LEFT")
	f.head:SetPoint("TOPLEFT", 4, 0)
	f.rows = {}
	for i = 1, DEB_ROWS do
		local r = CreateFrame("Frame", nil, f)
		r:SetSize(DEB_W, DEB_H)
		r:SetPoint("TOPLEFT", 0, -16 - (i - 1) * (DEB_H + 3))
		r.bg = Ink:Round(r, "BACKGROUND", true, false)
		r.bg:SetAllPoints()
		r.bg:SetVertexColor(12 / 255, 13 / 255, 17 / 255, 0.82)
		r.me = Ink:Round(r, "BORDER", true, true)
		r.me:SetAllPoints()
		r.me:SetVertexColor(RED[1], RED[2], RED[3], 0.85)
		r.me:SetAlpha(0)
		r.icons = {}
		for j = 1, 2 do
			local ic = r:CreateTexture(nil, "ARTWORK")
			ic:SetSize(DEB_H - 4, DEB_H - 4)
			ic:SetPoint("LEFT", 2 + (j - 1) * (DEB_H - 2), 0)
			ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			r.icons[j] = ic
		end
		r.cd = CreateFrame("Cooldown", nil, r, "CooldownFrameTemplate")
		r.cd:SetAllPoints(r.icons[1])
		if r.cd.SetHideCountdownNumbers then r.cd:SetHideCountdownNumbers(true) end
		if r.cd.SetDrawEdge then r.cd:SetDrawEdge(false) end
		r.name = Ink:Text(r, F.semi, 12, C.text, "LEFT")
		r.name:SetPoint("LEFT", r.icons[1], "RIGHT", 6, 0)
		r.name:SetPoint("RIGHT", -6, 0)
		r.name:SetWordWrap(false)
		r:Hide()
		f.rows[i] = r
	end
	f:Hide()
	Ink:Movable("bossDebuffs", "디버프 대상", f, "center", 960 + WARN_W / 2 + 12, 220)
	self.debFrame = f
end

local function GroupUnits()
	local t = {}
	if IsInRaid() then
		for i = 1, (GetNumGroupMembers() or 0) do t[#t + 1] = "raid" .. i end
	else
		t[1] = "player"
		for i = 1, 4 do t[#t + 1] = "party" .. i end
	end
	return t
end

function M:PaintDebuffRow(r, unit, list)
	for j = 1, 2 do
		local d, ic = list[j], r.icons[j]
		if d then pcall(ic.SetTexture, ic, d.icon); ic:Show() else ic:Hide() end
	end
	r.name:ClearAllPoints()
	r.name:SetPoint("LEFT", list[2] and r.icons[2] or r.icons[1], "RIGHT", 6, 0)
	r.name:SetPoint("RIGHT", -6, 0)
	local id = list[1] and list[1].auraInstanceID
	local dur = id and C_UnitAuras and C_UnitAuras.GetAuraDuration and select(2, pcall(C_UnitAuras.GetAuraDuration, unit, id))
	if type(dur) ~= "nil" and r.cd.SetCooldownFromDurationObject and pcall(r.cd.SetCooldownFromDurationObject, r.cd, dur) then
		r.cd:Show()
	else
		r.cd:Hide()
	end
	pcall(r.name.SetText, r.name, (UnitName(unit)))
	local okC, _, cls = pcall(UnitClass, unit)
	local cc = okC and plain(cls) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
	if cc then r.name:SetTextColor(cc.r, cc.g, cc.b) else r.name:SetTextColor(C.text[1], C.text[2], C.text[3]) end
	local okM, me = pcall(UnitIsUnit, unit, "player")
	BoolAlpha(r.me, okM and me or nil, 1, 0)
	r:Show()
end

function M:ScanDebuffs()
	local f = self.debFrame
	if not f then return end
	if self.testing then return end
	if not self.inEncounter or Ink.db.bossDebuffs == false or not ns.ReadAuras then f:Hide(); return end
	local n = 0
	for _, u in ipairs(GroupUnits()) do
		if n >= DEB_ROWS then break end
		if UnitExists(u) then
			local list = ns.ReadAuras(u, "HARMFUL|RAID_IN_COMBAT", 2)
			if type(list) == "table" and list[1] then
				n = n + 1
				pcall(self.PaintDebuffRow, self, f.rows[n], u, list)
			end
		end
	end
	for i = n + 1, DEB_ROWS do f.rows[i]:Hide() end
	f.head:SetText("디버프 대상 · " .. n .. "명")
	f:SetShown(n > 0)
end

-- 편집 모드 미리 보기
function M:FakeDebuffs(on)
	local f = self.debFrame
	if not f then return end
	if not on then f:Hide(); return end
	local _, cls = UnitClass("player")
	local names = { { UnitName("player"), cls, true }, { "새법사", "MAGE" }, { "달빛아래", "DRUID" } }
	for i, r in ipairs(f.rows) do
		local x = names[i]
		if x then
			r.icons[1]:SetTexture(136096); r.icons[1]:Show(); r.icons[2]:Hide()
			r.cd:Hide()
			r.name:SetText(x[1])
			local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[x[2]]
			if cc then r.name:SetTextColor(cc.r, cc.g, cc.b) end
			r.me:SetAlpha(x[3] and 1 or 0)
			r:Show()
		else
			r:Hide()
		end
	end
	f.head:SetText("디버프 대상 · 3명")
	f:Show()
end

-- 보이는 경고를 새것부터 위에서 아래로 쌓는다
function M:LayoutWarnings()
	local list = {}
	for _, w in ipairs(self.warns or {}) do
		if w:IsShown() then list[#list + 1] = w end
	end
	table.sort(list, function(a, b) return (a.shownAt or 0) > (b.shownAt or 0) end)
	local y = 0
	for _, w in ipairs(list) do
		w:ClearAllPoints()
		w:SetPoint("TOP", self.warnFrame, "TOP", 0, -y)
		y = y + (w.h or WARN_H) + WARN_GAP
	end
end

-- 대상 칩: 이름(비공개여도 그대로) · 직업 색 · 나 여부(비공개 참/거짓 가능)
function M:SetWarnWho(w, name, cls, me)
	local chip = w.chip
	pcall(chip.name.SetText, chip.name, name)
	local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
	if cc then chip.name:SetTextColor(cc.r, cc.g, cc.b) else chip.name:SetTextColor(C.text[1], C.text[2], C.text[3]) end
	if not chip:IsShown() then
		-- 제목은 글자 길이만큼, 칩이 바로 뒤에
		w.text:ClearAllPoints()
		if w.tag:IsShown() then
			w.text:SetPoint("BOTTOMLEFT", w.icon, "RIGHT", 12, 0)
			chip:SetPoint("LEFT", w.text, "RIGHT", 10, 0)
		else
			w.text:SetPoint("LEFT", w.icon, "RIGHT", 12, 0)
			chip:ClearAllPoints()
			chip:SetPoint("LEFT", w.text, "RIGHT", 10, 0)
		end
		chip:Show()
	end
	for _, r in ipairs({ chip.bgR, chip.me, chip.meT, w.edgeM, w.timeM, w.bar.fill.m }) do BoolAlpha(r, me, 1, 0) end
end

function M:ShowWarning(info, text)
	self.warnIdx = self.warnIdx % #self.warns + 1
	local w = self.warns[self.warnIdx]
	if w.whoTicker then w.whoTicker:Cancel(); w.whoTicker = nil end
	local big = plain(info.isDeadly) == true
	w.chip:Hide()
	w.chip:ClearAllPoints()
	local hasTag = info.tag ~= nil
	WarnLayout(w, big, hasTag, info.noIcon)
	w.text:SetText(text)
	if info.color then
		pcall(function() w.text:SetTextColor(info.color:GetRGB()) end)
	else
		w.text:SetTextColor(C.text[1], C.text[2], C.text[3])
	end
	if not info.noIcon then w.icon:SetTexture(info.iconFileID) end
	if hasTag then
		w.tag:SetText(info.tag)
		local tc = big and RED_SUB or C.gold
		w.tag:SetTextColor(tc[1], tc[2], tc[3])
		w.tag:Show()
		if info.tagBool ~= nil then BoolAlpha(w.tag, info.tagBool, 0, 1) else w.tag:SetAlpha(1) end
	else
		w.tag:Hide()
	end
	-- 치명적: 붉은 바탕 · 테두리 · 빛 · 초 · 진행 줄 (비공개 참/거짓이면 SetAlphaFromBoolean)
	BoolAlpha(w.glow, info.isDeadly, 0.42, 0)
	for _, r in ipairs({ w.bgR, w.edgeD, w.timeD, w.bar.fill.d }) do BoolAlpha(r, info.isDeadly, 1, 0) end
	for _, r in ipairs({ w.edgeM, w.timeM, w.bar.fill.m }) do r:SetAlpha(0) end
	local dur = plain(info.duration)
	if not dur or dur <= 0 then dur = 3.5 end
	w.dur = dur
	w.until_ = GetTime() + dur
	w.shownAt = GetTime()
	w.timeTxt = nil
	self:PaintWarnTime(w, dur)
	local fill = w.bar.fill
	fill.drain:Stop()
	fill:SetAlpha(1)
	fill.drainScale:SetDuration(dur)
	fill.drain:Play()
	w:SetAlpha(1)
	w:Show()
	w.pop:Stop()
	w.pop:Play()
	self:LayoutWarnings()
end

function M:PaintWarnTime(w, left)
	local s = left >= 10 and tostring(math.floor(left + 0.5)) or string.format("%.1f", math.max(0, left))
	if s == w.timeTxt then return end
	w.timeTxt = s
	w.time:SetText(s); w.timeD:SetText(s); w.timeM:SetText(s)
end

function M:OnWarning(info)
	if not info then return end
	-- 문구에 시전자 / 대상 이름이 들어간다
	local ok, text = pcall(string.format, info.text, info.casterName or "", info.targetName or "")
	if not ok then text = info.text end
	self:ShowWarning(info, text)
	if plain(info.shouldPlaySound) and WR.PlaySound then pcall(WR.PlaySound, info.severity) end
end

function M:TickWarnings()
	local now = GetTime()
	local gone = false
	for _, w in ipairs(self.warns or {}) do
		if w:IsShown() and w.until_ then
			local left = w.until_ - now
			if left <= 0 then
				w:Hide()
				if w.whoTicker then w.whoTicker:Cancel(); w.whoTicker = nil end
				gone = true
			else
				self:PaintWarnTime(w, left)
				if left < 0.4 then w:SetAlpha(left / 0.4) end
			end
		end
	end
	if gone then self:LayoutWarnings() end
end

-------------------------------------------------------------------------------
-- 테스트 모드
-------------------------------------------------------------------------------
local SAMPLES = {
	{ "흩어지세요! 화염 폭풍", 135807, false },
	{ "화염구", 135812, false, nil, true },           -- 대상 칩 (나)
	{ "곧 전멸기: 어둠의 심연", 136201, true },
	{ "깊은 숨결", 135808, true, "옆으로 피하세요 · 머리 앞 일직선" },
	{ "탱커 교대: 공허 일격", 136222, false, "차단하세요" },
}
function M:SetTest(on)
	self.testing = on
	if not self.bars then return end
	if on then
		pcall(M.FakeDebuffs, M, true)
		M.fakeStart = GetTime()
		local i = 0
		Ink:Loop("bossTest", function()
			if not M.testNext or GetTime() >= M.testNext then
				M.testNext = GetTime() + 1.6
				i = i % #SAMPLES + 1
				local s = SAMPLES[i]
				M:ShowWarning({ iconFileID = s[2], isDeadly = s[3], duration = 3.5, tag = s[4] }, s[1])
				if s[5] then
					local w = M.warns[M.warnIdx]
					local _, cls = UnitClass("player")
					pcall(M.SetWarnWho, M, w, UnitName("player"), cls, true)
				end
			end
		end)
	else
		Ink:Loop("bossTest", nil)
		M.testNext = nil
		pcall(M.FakeDebuffs, M, false)
		-- 테스트 경고 문구도 바로 치운다
		for _, w in ipairs(self.warns or {}) do w.pop:Stop(); w:Hide() end
	end
	self:UpdateBars(true)
end

-------------------------------------------------------------------------------
function M:HideBlizzard()
	-- 블리자드 타이머 화면은 "없음"으로, 경고 문구는 숨김 (소리는 FOA 쪽에서 낸다)
	if EncounterTimeline and EncounterTimeline.SetAttribute and Enum.EncounterTimelineViewType then
		pcall(EncounterTimeline.SetAttribute, EncounterTimeline, "overrideViewType", Enum.EncounterTimelineViewType.None)
	end
	if TL and TL.SetViewType and Enum.EncounterTimelineViewType then
		pcall(TL.SetViewType, Enum.EncounterTimelineViewType.None)
	end
	if WR and WR.SetWarningsShown then pcall(WR.SetWarningsShown, false) end
end

-------------------------------------------------------------------------------
-- 블리자드 보스 정보가 없는 던전 (포에버 옛 던전 등)
--  블리자드 타임라인 · 경고가 하나도 안 오면 FOA 가 직접:
--   · 보스가 기술을 시전하면 기술 이름 + 아이콘을 크게 (차단할 수 있으면 "차단하세요")
--   · 보스 감정 표현(광폭화 · 도망 등) 문구
--   · 보스 전투 시작 알림
--  보스 판정: 보스 프레임(boss1~5) · 해골 레벨 · 지금 던전의 보스 목록(FOA 전리품 자료)
-------------------------------------------------------------------------------
local BOSS_TOKENS = { boss1 = true, boss2 = true, boss3 = true, boss4 = true, boss5 = true }

function M:IsBossUnit(unit)
	if not unit then return false end
	if BOSS_TOKENS[unit] then return UnitExists(unit) end
	if not UnitExists(unit) or not plain(UnitCanAttack("player", unit)) then return false end
	local inInst = IsInInstance()
	if not inInst then return false end
	if plain(UnitLevel(unit)) == -1 then return true end
	if plain(UnitClassification(unit)) == "worldboss" then return true end
	local D = Ink.modules.Dungeon
	if D and D.IsHereBoss then
		local ok, yes = pcall(D.IsHereBoss, D, unit)
		if ok and yes then
			self:RememberBoss(unit)
			return true
		end
	end
	-- 전투 중엔 GUID 가 비공개일 수 있어서, 전투 전에 알아 둔 보스 이름으로도 본다
	local okN, nm = pcall(UnitName, unit)
	nm = okN and plain(nm)
	return nm ~= nil and self.bossNames ~= nil and self.bossNames[nm] == true
end

function M:RememberBoss(unit)
	local okN, nm = pcall(UnitName, unit)
	nm = okN and plain(nm)
	if type(nm) == "string" then
		self.bossNames = self.bossNames or {}
		self.bossNames[nm] = true
	end
end

-- 전투 밖에서 보스를 보면(이름표 · 대상) 이름을 기억해 둔다
function M:ScanBoss(unit)
	if InCombatLockdown() or not unit or not UnitExists(unit) then return end
	local D = Ink.modules.Dungeon
	if D and D.IsHereBoss then
		local ok, yes = pcall(D.IsHereBoss, D, unit)
		if ok and yes then self:RememberBoss(unit) end
	end
end

function M:FallbackOn()
	if Ink.db.bossMod == false then return false end
	-- 블리자드가 이번 전투에 패턴 정보를 주고 있으면 그쪽만
	return not self.blizzActive
end

-- 보스 타이머를 만들 수 있는지 조사: 포에버가 전투 중 보스 기술 번호 · 이름을 감추는지 조용히 기록 (Ink.db.bossProbe)
--  감추지 않으면 → 기술별 사용 간격을 배워서 "다음 패턴까지 N초" 막대를 만들 수 있다
function M:Probe(unit, spellID, name)
	local p = Ink.db.bossProbe
	if type(p) ~= "table" or p.v ~= 1 then
		p = { v = 1, plainID = 0, secretID = 0, plainName = 0, secretName = 0, list = {} }
		Ink.db.bossProbe = p
	end
	local isSecret = issecretvalue or function() return false end
	local sidS, nameS = isSecret(spellID), isSecret(name)
	if sidS then p.secretID = p.secretID + 1 else p.plainID = p.plainID + 1 end
	if nameS then p.secretName = p.secretName + 1 else p.plainName = p.plainName + 1 end
	if #p.list >= 300 then return end
	local okB, bn = pcall(UnitName, unit)
	if not okB or isSecret(bn) or type(bn) ~= "string" then bn = "?" end
	local zone = GetRealZoneText and GetRealZoneText() or ""
	p.list[#p.list + 1] = string.format("%s|%s|%.1f|%s|%s|%s|%s", date("%m-%d %H:%M:%S"), zone,
		GetTime() - (self.pullAt or GetTime()), bn, sidS and "S" or tostring(spellID), nameS and "S" or tostring(name), unit)
end

function M:OnBossCast(unit, channel, spellID)
	if not self:FallbackOn() or not self:IsBossUnit(unit) then return end
	-- FOA 보스 타이머가 이 시전을 알아보면 그 경고(할 일 문구)만 · 모르는 시전이면 아래 일반 경고
	if self.ScriptCastStart then
		local okS, took = pcall(self.ScriptCastStart, self, unit, channel)
		if okS and took then return end
	end
	local now = GetTime()
	if now - (self.lastCastAt or 0) < 0.3 then return end -- 같은 시전이 boss1 · 대상 · 이름표로 겹쳐 오는 것
	self.lastCastAt = now
	local fn = channel and UnitChannelInfo or UnitCastingInfo
	local ok, name, _, tex, startMS, endMS, _, _, notInt = pcall(fn, unit)
	if channel and ok then
		-- 정신 집중은 돌려주는 순서가 한 칸 다르다 (castID 가 없다)
		local r = { pcall(UnitChannelInfo, unit) }
		name, tex, startMS, endMS, notInt = r[2], r[4], r[5], r[6], r[8]
	end
	if not ok then return end
	if not (issecretvalue and issecretvalue(name)) and name == nil then return end
	pcall(self.Probe, self, unit, spellID, name)
	local dur = 3
	pcall(function()
		local d = (endMS - startMS) / 1000
		if d > 0 then dur = math.min(8, d + 0.6) end
	end)
	self:ShowWarning({ iconFileID = tex, duration = dur, tag = "차단하세요", tagBool = notInt }, name)
	if Ink.db.bossTarget ~= false then pcall(self.FollowCastTarget, self, self.warns[self.warnIdx], unit, dur) end
	if Ink.db.bossSound ~= false and now - (self.lastSoundAt or 0) > 1.5 then
		self.lastSoundAt = now
		pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
	end
end

-- 보스 시전 대상: 시전하는 동안 0.1초마다 보스의 대상을 경고 띠의 대상 칩에 ("대상  이름" · 나면 붉게 + "나")
--  오닉시아 2단계 화염구처럼 무작위로 고른 사람에게 쏘는 기술은 시전 중에 보스가 그 사람을 대상으로 잡는다
--  (DBM 의 보스 대상 훑기와 같은 방법) · 대상 이름 · 직업은 전투 중 비공개 값일 수 있어 그대로 글자에 넘긴다
--  내가 대상이면 띠 테두리 · 칩 · 남은 초 · 진행 줄이 붉게 (비공개 참/거짓이라 SetAlphaFromBoolean) · 알 수 있으면 경고음
function M:FollowCastTarget(w, unit, dur)
	if not (w and unit) then return end
	local tu = unit .. "target"
	local soundDone = false
	local function Tick()
		if not w:IsShown() then
			if w.whoTicker then w.whoTicker:Cancel(); w.whoTicker = nil end
			return
		end
		local okE, ex = pcall(UnitExists, tu)
		if not (okE and ex) then return end
		local okN, nm = pcall(UnitName, tu)
		if not okN or nm == nil then return end
		-- 직업 색 (알 수 있을 때만)
		local okC, _, cls = pcall(UnitClass, tu)
		cls = okC and plain(cls) or nil
		local okM, me = pcall(UnitIsUnit, tu, "player")
		if not okM then me = nil end
		M:SetWarnWho(w, nm, cls, me)
		if not soundDone and plain(me) == true then
			soundDone = true
			pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
		end
	end
	Tick()
	local n = math.max(1, math.floor((dur or 3) / 0.1))
	w.whoTicker = C_Timer.NewTicker(0.1, Tick, n)
end

function M:OnBossEmote(text, who)
	if not self:FallbackOn() or type(text) ~= "string" then return end
	local secret = issecretvalue and issecretvalue(text)
	local ok, msg = pcall(string.format, text, who or "")
	if not ok then msg = text end
	if not (issecretvalue and issecretvalue(msg)) then
		msg = msg:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	elseif secret then
		msg = text -- 비공개 문구는 고치지 못하니 그대로 글자에 넘긴다
	end
	self:ShowWarning({ duration = 4, isDeadly = true, noIcon = true }, msg)
	pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
end

-------------------------------------------------------------------------------
-- 오닉시아 깊은 숨결: "오닉시아가 숨을 크게 들이쉽니다..." 감정 표현이 뜨는 그 순간 큰 경고 + 경고음 두 번
--  이 문구는 보스 감정 표현(RAID_BOSS_EMOTE)이 아니라 몬스터 감정 표현(CHAT_MSG_MONSTER_EMOTE)으로 와서
--  예전엔 FOA 가 못 들었다. 문구가 공개면 글자로 알아보고, 전투 중 비공개로 오면
--  오닉시아의 둥지 안 · 전투 중 몬스터 감정 표현은 숨결뿐이라 그것으로 본다.
--  조사 기록: Ink.db.bossProbe.emote = { [이벤트] = { 공개, 비공개 } } · 공개 문구 견본 10개 (emoteText)
-------------------------------------------------------------------------------
local BREATH_KEYS = { "숨을 크게 들이", "깊은 숨", "deep breath" }

local function InOnyxia()
	local ok, name, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
	if not ok then return false end
	id = plain(id)
	if id == 249 then return true end
	name = plain(name)
	return type(name) == "string" and (name:find("오닉시아", 1, true) or name:find("Onyxia", 1, true)) and true or false
end
M.InOnyxia = InOnyxia

function M:EmoteProbe(event, text, secret)
	local p = Ink.db.bossProbe
	if type(p) ~= "table" then return end
	p.emote = p.emote or {}
	local t = p.emote[event]
	if not t then t = { 0, 0 }; p.emote[event] = t end
	t[secret and 2 or 1] = t[secret and 2 or 1] + 1
	if not secret and type(text) == "string" and IsInInstance() then
		p.emoteText = p.emoteText or {}
		if #p.emoteText < 10 then
			p.emoteText[#p.emoteText + 1] = date("%m-%d %H:%M") .. "|" .. (GetRealZoneText and GetRealZoneText() or "") .. "|" .. event .. "|" .. text
		end
	end
end

-- 화면 가장자리 주황빛 세 번 (깊은 숨결 · 저체력 테두리와 같은 그림)
function M:EdgePulse()
	local v = self.edge
	if not v then
		v = CreateFrame("Frame", nil, UIParent)
		v:SetAllPoints()
		v:SetFrameStrata("BACKGROUND")
		v:SetFrameLevel(1)
		v:EnableMouse(false)
		v.tex = v:CreateTexture(nil, "BACKGROUND")
		v.tex:SetAllPoints()
		v.tex:SetTexture("Interface\\AddOns\\FOA_UI\\Media\\Textures\\Vignette")
		v.tex:SetVertexColor(1, 0.45, 0.12, 1)
		v:SetAlpha(0)
		local ag = v:CreateAnimationGroup()
		for i = 1, 3 do
			local a = ag:CreateAnimation("Alpha")
			a:SetFromAlpha(0); a:SetToAlpha(0.95); a:SetDuration(0.2); a:SetOrder(i * 2 - 1); a:SetSmoothing("OUT")
			local b = ag:CreateAnimation("Alpha")
			b:SetFromAlpha(0.95); b:SetToAlpha(0); b:SetDuration(0.5); b:SetOrder(i * 2); b:SetSmoothing("IN")
		end
		ag:SetScript("OnFinished", function() v:SetAlpha(0); v:Hide() end)
		v.ag = ag
		self.edge = v
	end
	v:Show()
	v.ag:Stop()
	v.ag:Play()
end

function M:BreathAlert()
	local now = GetTime()
	if now - (self.lastBreathAt or 0) < 4 then return end -- 같은 문구가 여러 알림으로 겹쳐 온다
	self.lastBreathAt = now
	local icon = 135808
	pcall(function() icon = C_Spell.GetSpellTexture(17086) or icon end)
	self:ShowWarning({ iconFileID = icon, isDeadly = true, duration = 5, tag = "옆으로 피하세요 · 머리 앞 일직선" }, "깊은 숨결")
	pcall(self.EdgePulse, self)
	local snd = (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959
	pcall(PlaySound, snd, "Master")
	C_Timer.After(0.45, function() pcall(PlaySound, snd, "Master") end)
end

function M:OnEmote(event, text, who)
	if Ink.db.bossMod == false or Ink.db.bossBreath == false then
		if event ~= "CHAT_MSG_MONSTER_EMOTE" then self:OnBossEmote(text, who) end
		return
	end
	local secret = issecretvalue and issecretvalue(text) or false
	pcall(self.EmoteProbe, self, event, text, secret)
	local breath = false
	if secret then
		breath = InCombatLockdown() and InOnyxia()
	elseif type(text) == "string" then
		local low = text:lower()
		for _, k in ipairs(BREATH_KEYS) do
			if low:find(k, 1, true) then breath = true break end
		end
	end
	if breath then return self:BreathAlert() end
	-- 그 밖의 몬스터 감정 표현은 일반 몹도 많이 쓰니 보스 감정 표현만 경고로
	if event ~= "CHAT_MSG_MONSTER_EMOTE" then self:OnBossEmote(text, who) end
end

function M:InitFallback(e)
	for _, ev in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "RAID_BOSS_EMOTE",
		"CHAT_MSG_RAID_BOSS_EMOTE", "CHAT_MSG_MONSTER_EMOTE", "ENCOUNTER_START", "ENCOUNTER_END", "ENCOUNTER_WARNING",
		"ENCOUNTER_TIMELINE_EVENT_ADDED", "PLAYER_ENTERING_WORLD", "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED",
		"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CHAT_MSG_MONSTER_YELL",
		"UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
		pcall(e.RegisterEvent, e, ev)
	end
end

function M:FallbackEvent(event, a1, a2, a3, a4, a5)
	if event == "UNIT_SPELLCAST_START" then
		self:OnBossCast(a1, false, a3)
	elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
		self:OnBossCast(a1, true, a3)
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED"
		or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
		-- FOA 보스 타이머: 보스 시전이 몇 초 걸렸는지 (기술 번호가 비공개라 길이로 알아본다)
		local S = self.S
		if S and S.on and a1 and S.cast[a1] then self:ScriptCastEnd(event, a1) end
	elseif event == "CHAT_MSG_MONSTER_YELL" then
		if self.S and self.S.on then self:ScriptYell() end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if self.ScriptAuraSounds and not self.auraSoundsDone then pcall(self.ScriptAuraSounds, self) end
	elseif event == "PLAYER_REGEN_DISABLED" then
		self.pullAt = GetTime()
	elseif event == "RAID_BOSS_EMOTE" or event == "CHAT_MSG_RAID_BOSS_EMOTE" or event == "CHAT_MSG_MONSTER_EMOTE" then
		-- 몬스터 감정 표현은 전투 밖에서도 흔해서, 인스턴스 안에서만 본다
		if event == "CHAT_MSG_MONSTER_EMOTE" and not IsInInstance() then return end
		if event ~= "CHAT_MSG_MONSTER_EMOTE" then
			local now = GetTime()
			if now - (self.lastEmoteAt or 0) < 0.5 then return end -- 두 알림이 같이 온다 (숨결은 BreathAlert 가 따로 거른다)
			self.lastEmoteAt = now
		end
		self:OnEmote(event, a1, a2)
	elseif event == "ENCOUNTER_WARNING" or event == "ENCOUNTER_TIMELINE_EVENT_ADDED" then
		if self.LogCount then self:LogCount(event == "ENCOUNTER_WARNING" and "wr" or "tl") end
		-- FOA 보스 타이머가 맡은 전투면 블리자드 자료가 와도 FOA 쪽을 그대로 (포에버에선 비어 있거나 일부뿐)
		if not (self.ScriptActive and self:ScriptActive()) then self.blizzActive = true end
	elseif event == "ENCOUNTER_START" then
		self.blizzActive = nil
		self.pullAt = GetTime()
		self.inEncounter = true
		self.debDirty = true
		if self.LogStart then pcall(self.LogStart, self, a1, a2) end
		if self.ScriptStart then pcall(self.ScriptStart, self, a1, a2) end
		if self:FallbackOn() and type(a2) == "string" then
			self:ShowWarning({ duration = 2.5, noIcon = true, tag = "보스 전투 시작" }, a2)
		end
	elseif event == "NAME_PLATE_UNIT_ADDED" then
		self:ScanBoss(a1)
	elseif event == "PLAYER_TARGET_CHANGED" then
		self:ScanBoss("target")
	elseif event == "ENCOUNTER_END" then
		self.blizzActive = nil
		self.inEncounter = nil
		if self.LogEnd then pcall(self.LogEnd, self, a5) end
		if self.ScriptStop then self:ScriptStop() end
		if self.debFrame and not self.testing then self.debFrame:Hide() end
	elseif event == "PLAYER_ENTERING_WORLD" then
		self.blizzActive = nil
		self.bossNames = nil
		self.inEncounter = nil
		if self.LogEnd then pcall(self.LogEnd, self, nil) end
		if self.ScriptStop then self:ScriptStop() end
		if self.debFrame and not self.testing then self.debFrame:Hide() end
	end
end

function M:Init()
	if Ink.db.bossMod == false then
		if WR and WR.SetWarningsShown then pcall(WR.SetWarningsShown, true) end
		return
	end
	if not TL or not WR then
		-- 블리자드 보스 기능이 없는 클라이언트: 경고 문구만 FOA 가 직접
		self:BuildWarnings()
		self:BuildDebuffs()
		local e = CreateFrame("Frame")
		self:InitFallback(e)
		e:SetScript("OnEvent", function(_, event, ...) pcall(M.FallbackEvent, M, event, ...) end)
		e:SetScript("OnUpdate", function()
			if M.ScriptTick then pcall(M.ScriptTick, M) end
			M:TickWarnings()
		end)
		return
	end
	-- 보스 타임라인 / 경고 기능 켜기
	for _, cv in ipairs({ "encounterTimelineEnabled", "encounterWarningsEnabled" }) do
		if C_CVar and C_CVar.GetCVar and C_CVar.GetCVar(cv) == "0" then pcall(C_CVar.SetCVar, cv, "1") end
	end
	self:BuildBars()
	self:BuildWarnings()
	self:BuildDebuffs()
	self:HideBlizzard()

	local e = CreateFrame("Frame")
	for _, ev in ipairs({ "ENCOUNTER_TIMELINE_EVENT_ADDED", "ENCOUNTER_TIMELINE_EVENT_REMOVED",
		"ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED", "ENCOUNTER_TIMELINE_EVENT_TRACK_CHANGED",
		"ENCOUNTER_TIMELINE_EVENT_COLOR_CHANGED", "ENCOUNTER_TIMELINE_VIEW_ACTIVATED",
		"ENCOUNTER_WARNING", "PLAYER_ENTERING_WORLD", "ENCOUNTER_START", "ENCOUNTER_END", "UNIT_AURA" }) do
		pcall(e.RegisterEvent, e, ev)
	end
	self:InitFallback(e)
	e:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
		if event == "UNIT_AURA" then
			if M.inEncounter then M.debDirty = true end
			return
		end
		pcall(M.FallbackEvent, M, event, a1, a2, a3, a4, a5)
		if event:find("^UNIT_SPELLCAST") or event:find("EMOTE") or event == "CHAT_MSG_MONSTER_YELL"
			or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then return end
		if event == "ENCOUNTER_WARNING" then
			pcall(M.OnWarning, M, a1)
		elseif event == "PLAYER_ENTERING_WORLD" or event == "ENCOUNTER_TIMELINE_VIEW_ACTIVATED" then
			M:HideBlizzard()
			M:UpdateBars(true)
		else
			M.dirty = true
		end
	end)
	-- 남은 시간은 0.1초마다, 순서·내용은 바뀌었을 때만 다시
	-- 테스트 막대는 매 프레임(부드럽게), 실제 막대는 엔진이 채움을 움직이니 글자만 0.1초마다
	local t = 0
	e:SetScript("OnUpdate", function(_, el)
		if M.testing then M:PaintFake() elseif M.scriptBars then M:PaintScript() end
		t = t + el
		if t < 0.1 then return end
		t = 0
		if M.ScriptTick then pcall(M.ScriptTick, M) end
		if M.debDirty then M.debDirty = nil; pcall(M.ScanDebuffs, M) end
		if not M.testing then
			M:UpdateBars(M.dirty)
			M.dirty = nil
		end
		M:TickWarnings()
	end)
	Ink.ProfFrame(e, "보스 경보")
	if self.ScriptAuraSounds then pcall(self.ScriptAuraSounds, self) end
end
