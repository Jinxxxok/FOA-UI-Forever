-- InkUI · 파티 / 레이드 프레임 (+ 테스트 모드 예시)

local _, ns = ...
local Ink = ns.Ink
local M = Ink:Module("Group")
local F, C = Ink.font, Ink.c
local safe, plain = Ink.safe, Ink.plain

Ink.dispel[0] = { 1, 1, 1, 0.16 } -- 종류 없는 디버프 테두리

local P_W, P_H, P_GAP = 240, 66, 12
local BUFF_SIZE, BUFF_MAX = 15, 6
local BUFF_X = P_W - BUFF_MAX * (BUFF_SIZE + 3) + 3
local R_W, R_H, R_GAP, R_COLGAP = 66, 38, 3, 4

-------------------------------------------------------------------------------
-- 공용
-------------------------------------------------------------------------------
local ROLE = {
	TANK = { tex = Ink.tex.roleTank, col = C.tank, label = "탱커" },
	HEALER = { tex = Ink.tex.roleHealer, col = C.healer, label = "힐러" },
	DAMAGER = { tex = Ink.tex.roleDps, col = C.dps, label = "딜러" },
}

local function RoleIcon(parent, size)
	local t = parent:CreateTexture(nil, "OVERLAY")
	t:SetSize(size, size)
	t:Hide()
	return t
end

local function SetRole(t, role, onlyTankHealer)
	local r = ROLE[role or ""]
	if not r or (onlyTankHealer and role == "DAMAGER") then
		t:Hide()
		return
	end
	t:SetTexture(r.tex)
	t:SetVertexColor(r.col[1], r.col[2], r.col[3])
	t:Show()
end

-- 파티장 왕관: 이름 글자 바로 뒤에 금색 작은 왕관 (Lucide crown · 채운 모양)
local function Crown(parent, size)
	local t = parent:CreateTexture(nil, "OVERLAY")
	t:SetTexture(Ink.icon("Crown"))
	t:SetSize(size, size)
	t:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
	t:Hide()
	return t
end
local function IsLeader(u)
	if not (u and UnitIsGroupLeader) then return false end
	local ok, v = pcall(UnitIsGroupLeader, u)
	return ok and plain(v) == true
end
-- 이름 글자 폭을 재서 그 뒤에 (칸 폭을 넘으면 칸 끝에)
local function PlaceCrown(t, name, maxW, on, dy)
	if not on then t:Hide() return end
	local w = math.min(name:GetStringWidth() or 0, maxW)
	t:ClearAllPoints()
	t:SetPoint("LEFT", name, "LEFT", w + 4, dy or 1)
	t:Show()
end
M.IsLeader = IsLeader
-- 레이드 칸은 이름 칸이 좁아서 왼쪽 위 모서리에 배지처럼
local function CornerCrown(f, on)
	local t = f.crown
	if not t then return end
	if not on then t:Hide() return end
	t:ClearAllPoints()
	t:SetPoint("CENTER", f.top, "TOPLEFT", 2, -1)
	t:Show()
end

-- 해제 가능한 디버프가 있으면 그 종류 색을 돌려준다 (플레이어가 해제할 수 있는 것만)
local function DispelColor(unit)
	if not (C_UnitAuras and C_UnitAuras.GetAuraSlots and C_UnitAuras.GetAuraDispelTypeColor) then return end
	local curve = ns.DispelCurve()
	if not curve then return end
	local ok, col = pcall(function()
		local slots = { C_UnitAuras.GetAuraSlots(unit, "HARMFUL|RAID", 1) }
		if #slots < 2 then return nil end
		local data = C_UnitAuras.GetAuraDataBySlot(unit, slots[2])
		if not data then return nil end
		return C_UnitAuras.GetAuraDispelTypeColor(unit, data.auraInstanceID, curve)
	end)
	if ok then return col end
end

-------------------------------------------------------------------------------
-- 파티 멤버 칸 (시안 04-1)
-------------------------------------------------------------------------------
-------------------------------------------------------------------------------
-- 내가 잡은 대상 표시 (누구를 힐하고 있는지): 노란 테두리 + 아주 옅은 노란 바탕
--  "이 칸이 내 대상인가"가 비공개 값이어도 SetAlphaFromBoolean 으로 보이기/숨기기
-------------------------------------------------------------------------------
local function TargetMark(f, raid)
	if f.tgt then return f.tgt end
	local t = CreateFrame("Frame", nil, f)
	if raid then
		t:SetPoint("TOPLEFT", -1, 1)
		t:SetPoint("BOTTOMRIGHT", 1, -1)
	else
		t:SetPoint("TOPLEFT", -9, 6)
		t:SetPoint("BOTTOMRIGHT", 9, -2)
	end
	t:SetFrameLevel(f:GetFrameLevel() + (raid and 8 or 1))
	t:EnableMouse(false)
	local a = C.accent
	t.fill = Ink:Round(t, "BACKGROUND", raid, false)
	t.fill:SetAllPoints()
	t.fill:SetVertexColor(a[1], a[2], a[3], raid and 0.10 or 0.045)
	t.bd = Ink:Round(t, "OVERLAY", raid, true)
	t.bd:SetAllPoints()
	t.bd:SetVertexColor(a[1], a[2], a[3], raid and 1 or 0.85)
	if not raid then
		-- 왼쪽 위 짧은 노란 선 (FOA 강조 표시)
		t.tick = t:CreateTexture(nil, "OVERLAY", nil, 2)
		t.tick:SetColorTexture(a[1], a[2], a[3], 1)
		t.tick:SetSize(18, 2)
		t.tick:SetPoint("TOPLEFT", 10, 0)
	end
	t:SetAlpha(0)
	f.tgt = t
	return t
end

local function UpdateTargetMark(f)
	local t = f.tgt
	if not t then return end
	local u = f.unit
	if not u or not UnitExists(u) or not UnitExists("target") then t:SetAlpha(0) return end
	local ok, v = pcall(UnitIsUnit, u, "target")
	if not ok then t:SetAlpha(0) return end
	if t.SetAlphaFromBoolean and pcall(t.SetAlphaFromBoolean, t, v, 1, 0) then return end
	t:SetAlpha(Ink.plain(v) and 1 or 0)
end
M.UpdateTargetMark = UpdateTargetMark

-- 징표 (해골 · 별 …): 파티 칸은 이름 왼쪽, 레이드 칸은 가운데 위
local function RaidIcon(f, parent, size)
	local t = (parent or f):CreateTexture(nil, "OVERLAY", nil, 3)
	t:SetSize(size, size)
	t:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
	t:Hide()
	f.ricon = t
	return t
end

local function UpdateRaidIcon(f)
	local t = f.ricon
	if not t then return end
	local u = f.unit
	local idx
	if u and UnitExists(u) then
		local ok, v = pcall(GetRaidTargetIndex, u)
		idx = ok and Ink.plain(v) or nil
	end
	if idx then
		SetRaidTargetIconTexture(t, idx)
		t:Show()
	else
		t:Hide()
	end
end
M.UpdateRaidIcon = UpdateRaidIcon

local function BuildPartyVisual(f)
	f.aggro = f:CreateTexture(nil, "OVERLAY")
	f.aggro:SetColorTexture(C.red[1], C.red[2], C.red[3], 1)
	f.aggro:SetPoint("TOPLEFT", -10, 0)
	f.aggro:SetSize(2, 34)
	f.aggro:SetAlpha(0)

	f.name = Ink:Text(f, F.bold, 13, C.text, "LEFT")
	f.name:SetPoint("TOPLEFT", 0, -2)
	f.name:SetWidth(96)
	f.level = Ink:Text(f, F.sans, 10, C.muted, "LEFT")
	f.level:SetPoint("LEFT", f.name, "RIGHT", 5, -1)
	f.role = RoleIcon(f, 13)
	f.role:SetPoint("LEFT", f.level, "RIGHT", 5, 1)
	f.crown = Crown(f, 13)
	RaidIcon(f, f, 18)
	f.ricon:SetPoint("RIGHT", f.name, "LEFT", -14, 0)

	f.spec = CreateFrame("Frame", nil, f)
	f.spec:SetHeight(16)
	f.spec:SetPoint("LEFT", f.role, "RIGHT", 5, 0)
	f.spec.bd = Ink:Round(f.spec, "BORDER", true, true)
	f.spec.bd:SetAllPoints()
	f.spec.bd:SetVertexColor(1, 1, 1, 0.14)
	f.spec.icon = f.spec:CreateTexture(nil, "ARTWORK")
	f.spec.icon:SetSize(12, 12)
	f.spec.icon:SetPoint("LEFT", 3, 0)
	f.spec.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.spec.text = Ink:Text(f.spec, F.semi, 10, C.soft, "LEFT")
	f.spec.text:SetPoint("LEFT", f.spec.icon, "RIGHT", 3, 0)
	f.spec:Hide()

	f.pct = Ink:Text(f, F.num, 20, C.text, "RIGHT")
	f.pct:SetPoint("TOPRIGHT", f, "TOPRIGHT", -9, 2)
	f.pctSign = Ink:Text(f, F.num, 10, C.muted, "LEFT")
	f.pctSign:SetPoint("BOTTOMLEFT", f.pct, "BOTTOMRIGHT", 1, 2)
	f.pctSign:SetText("%")

	f.hpGlow = f:CreateTexture(nil, "BACKGROUND")
	f.hpGlow:SetTexture(Ink.tex.glow)
	f.hp = Ink:Bar(f, P_W, 5, C.text)
	f.hp:SetPoint("TOPLEFT", 0, -22)
	f.hpGlow:SetPoint("TOPLEFT", f.hp, "TOPLEFT", -14, 14)
	f.hpGlow:SetPoint("BOTTOMRIGHT", f.hp, "BOTTOMRIGHT", 14, -14)
	f.hpGlow:SetAlpha(0)

	f.power = Ink:Bar(f, P_W, 2, C.mana, C.trackSoft)
	f.power:SetPoint("TOPLEFT", 0, -31)
	-- 들어올 치유량(초록) + 보호막(흰색)
	f.pred = ns.AttachHealPredict(f.hp)

	f.auras = ns.AuraRow(f, 18, 6)
	f.auras:SetPoint("TOPLEFT", 0, -38)
	-- 받은 버프: 오른쪽 끝에 작게 (넣어 줘야 할 버프가 빠졌는지 보기)
	f.buffRow = ns.AuraRow(f, BUFF_SIZE, BUFF_MAX)
	f.buffRow:SetPoint("TOPLEFT", BUFF_X, -38)
	-- 효과: 체력 잔상 · 사망/부활 막 · 전투 준비 확인 표시
	if ns.FX then
		pcall(ns.FX.Trail, f.hp)
		pcall(ns.FX.AttachMember, f)
	end
	TargetMark(f, false)
end

local function GlowBreathe(f, on)
	local fx = ns.FX
	if not fx then return end
	if on and not f.hpGlow.fxBreathe then f.hpGlow.fxBreathe = fx.Breathe(f.hpGlow, 0.25, 0.75, 0.7) end
	local ag = f.hpGlow.fxBreathe
	if not ag then return end
	if on then if not ag:IsPlaying() then ag:Play() end else ag:Stop() end
end

local function ApplyDispelLook(f, col)
	f.fxDispel = col and true or nil
	if col then
		f.hp:SetStatusBarColor(col:GetRGB())
		local r, g, b = col:GetRGB()
		f.hp.bg:SetColorTexture(r, g, b, 0.18)
		f.hpGlow:SetVertexColor(r, g, b)
		f.hpGlow:SetAlpha(0.55)
		GlowBreathe(f, not f.isPreview and ns.FX and ns.FX.on("dispelPulse"))
		return true
	end
	f.hp.bg:SetColorTexture(1, 1, 1, 0.08)
	f.hpGlow:SetAlpha(0)
	GlowBreathe(f, false)
	return false
end

function M:UpdateParty(f)
	local u = f.unit
	if not u or not UnitExists(u) then return end
	f.dirty = nil
	f.name:SetText((UnitName(u)))
	f.name:SetTextColor(ns.ClassColor(u))
	PlaceCrown(f.crown, f.name, 96, IsLeader(u), 1)
	local lvl = plain(UnitLevel(u))
	f.level:SetText((lvl and lvl > 0) and tostring(lvl) or "??")
	SetRole(f.role, UnitGroupRolesAssigned(u))
	self:UpdateSpec(f)
	self:UpdatePartyHealth(f)
	self:UpdatePartyPower(f)
	self:UpdatePartyAuras(f)
	self:UpdatePartyRange(f)
	UpdateTargetMark(f)
	UpdateRaidIcon(f)
	if self.CDPaint then pcall(self.CDPaint, self, f) end
end

function M:UpdatePartyHealth(f)
	local u = f.unit
	safe(function()
		f.hp:SetMinMaxValues(0, UnitHealthMax(u))
		f.hp:SetValue(UnitHealth(u))
	end)
	ns.UpdateHealPredict(f.pred, u)
	local dead = plain(UnitIsDeadOrGhost(u))
	local off = plain(UnitIsConnected(u)) == false
	if ns.FX then
		ns.FX.TrailSet(f.hp, u)
		ns.FX.MemberDead(f, dead and true or false)
	end
	if off then
		f.pct:SetText("오프")
		f.pct:SetFont(F.semi, 13, "")
		f.pctSign:Hide()
	elseif dead then
		f.pct:SetText("사망")
		f.pct:SetFont(F.semi, 13, "")
		f.pctSign:Hide()
	else
		f.pct:SetFont(F.num, 20, "")
		f.pct:SetText(ns.HealthPercentText(u))
		f.pctSign:Show()
	end
	local r, g, b = ns.LowColor(u)
	f.pct:SetTextColor(r, g, b)
	if not ApplyDispelLook(f, (not f.dispelWatch) and DispelColor(u) or nil) then
		f.hp:SetStatusBarColor(r, g, b)
	end
end

function M:UpdatePartyPower(f)
	local u = f.unit
	local ptype = plain(UnitPowerType(u)) or 0
	local col = Ink.powerColor[ptype] or C.mana
	f.power:SetStatusBarColor(col[1], col[2], col[3])
	safe(function()
		f.power:SetMinMaxValues(0, UnitPowerMax(u, ptype))
		f.power:SetValue(UnitPower(u, ptype))
	end)
end

-- 12.1 오라 컨테이너: 디버프 줄 + 해제 가능한 디버프 색 덮개 (엔진이 그려 준다)
function M:AttachPartyAuras(f)
	local box = ns.AuraBox(f, 18, 6)
	if box:IsLive() then
		f.auras:Hide()
		box:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -38)
		f.auraBox = box
	end
	local bb = ns.AuraBox(f, BUFF_SIZE, BUFF_MAX, { groups = { { key = "buff", filter = "HELPFUL" } }, dispel = false, noTimer = true })
	if bb:IsLive() then
		f.buffRow:Hide()
		bb:SetPoint("TOPLEFT", f, "TOPLEFT", BUFF_X, -38)
		f.buffBox = bb
	end
	f.dispelWatch = ns.DispelWatch(f, function(btn)
		local fill = btn:CreateTexture(nil, "OVERLAY", nil, 2)
		fill:SetTexture(Ink.tex.white)
		fill:SetAllPoints(f.hp:GetStatusBarTexture())
		fill:SetAlpha(0.9)
		local track = btn:CreateTexture(nil, "OVERLAY", nil, 1)
		track:SetTexture(Ink.tex.white)
		track:SetAllPoints(f.hp)
		track:SetAlpha(0.18)
		local glow = btn:CreateTexture(nil, "BACKGROUND")
		glow:SetTexture(Ink.tex.glow)
		glow:SetAllPoints(f.hpGlow)
		glow:SetAlpha(0.55)
		if ns.FX then ns.FX.DispelBreathe(glow) end
		return { fill, track, glow }
	end, f.hp:GetFrameLevel() + 2)
end

function M:UpdatePartyAuras(f)
	if f.auraBox then
		f.auraBox:SetUnit(UnitExists(f.unit) and f.unit or "none", true)
	else
		ns.UpdateAuras(f.auras, f.unit, "HARMFUL", true)
	end
	if f.buffBox then
		f.buffBox:SetUnit(UnitExists(f.unit) and f.unit or "none", true)
	elseif f.buffRow then
		if UnitExists(f.unit) then
			ns.UpdateAuras(f.buffRow, f.unit, "HELPFUL", false)
		else
			for _, b in ipairs(f.buffRow.buttons) do b:Hide() end
		end
	end
	if f.dispelWatch then f.dispelWatch:SetUnit(UnitExists(f.unit) and f.unit or "none", true) end
	self:UpdatePartyHealth(f)
end

function M:UpdatePartyRange(f)
	local u = f.unit
	local inRange, checked = UnitInRange(u)
	if f.SetAlphaFromBoolean and inRange ~= nil and (plain(checked) ~= false) then
		safe(f.SetAlphaFromBoolean, f, inRange, 1, 0.45)
	else
		f:SetAlpha(1)
	end
	local threat = plain(UnitThreatSituation(u))
	f.aggro:SetAlpha((threat and threat >= 2) and 1 or 0)
end

-------------------------------------------------------------------------------
-- 특성 확인 (살펴보기 대기열)
-------------------------------------------------------------------------------
M.specCache = {}
local inspectQueue, inspecting = {}, nil

function M:UpdateSpec(f)
	local u = f.unit
	local guid = plain(UnitGUID(u))
	local id = guid and self.specCache[guid]
	if not id and guid then
		inspectQueue[guid] = u
		self:RunInspect()
	end
	if id and GetSpecializationInfoByID then
		local _, name, _, icon = GetSpecializationInfoByID(id)
		if name then
			f.spec.icon:SetTexture(icon)
			f.spec.text:SetText(name)
			f.spec:SetWidth(f.spec.text:GetStringWidth() + 23)
			f.spec:Show()
			return
		end
	end
	f.spec:Hide()
end

-- 공대장 도구(RaidLead)의 템렙 살펴보기와 겹치지 않게 서로 기다린다
ns.GroupInspectBusy = function() return inspecting ~= nil end

function M:RunInspect()
	if inspecting or InCombatLockdown() then return end
	if ns.LeadInspectBusy and ns.LeadInspectBusy() then return end
	if ns.GSInspectBusy and ns.GSInspectBusy() then C_Timer.After(2, function() M:RunInspect() end) return end
	if InspectFrame and InspectFrame:IsShown() then return end
	for guid, unit in pairs(inspectQueue) do
		inspectQueue[guid] = nil
		if UnitExists(unit) and plain(UnitGUID(unit)) == guid and CanInspect(unit) and plain(UnitIsConnected(unit)) then
			inspecting = guid
			NotifyInspect(unit)
			C_Timer.After(3, function()
				if inspecting == guid then
					inspecting = nil
					M:RunInspect()
				end
			end)
			return
		end
	end
end

function M:OnInspectReady(guid)
	if guid ~= inspecting then return end
	inspecting = nil
	for _, f in ipairs(self.party or {}) do
		if plain(UnitGUID(f.unit)) == guid then
			local id = GetInspectSpecialization(f.unit)
			if id and id > 0 then self.specCache[guid] = id end
			self:UpdateSpec(f)
		end
	end
	if ClearInspectPlayer then ClearInspectPlayer() end
	C_Timer.After(1, function() M:RunInspect() end)
end

-------------------------------------------------------------------------------
-- 레이드 칸 (시안 04-2)
-------------------------------------------------------------------------------
local function BuildRaidVisual(f)
	f:SetSize(R_W, R_H)
	f.bg = Ink:Round(f, "BACKGROUND", true, false)
	f.bg:SetAllPoints()
	f.bg:SetVertexColor(1, 1, 1, 0.03)
	f.hp = CreateFrame("StatusBar", nil, f)
	f.hp:SetPoint("TOPLEFT", 1, -1)
	f.hp:SetPoint("BOTTOMRIGHT", -1, 1)
	f.hp:SetStatusBarTexture(Ink.tex.white)
	f.hp:SetMinMaxValues(0, 1)
	f.line = CreateFrame("StatusBar", nil, f)
	f.line:SetPoint("BOTTOMLEFT", 1, 1)
	f.line:SetPoint("BOTTOMRIGHT", -1, 1)
	f.line:SetHeight(2)
	f.line:SetStatusBarTexture(Ink.tex.white)
	f.line:SetMinMaxValues(0, 1)
	-- 들어올 치유량 + 보호막 (칸 안을 옅게 채운다)
	f.pred = ns.AttachHealPredict(f.hp, C.green, 0.28)
	f.pred.heal:SetStatusBarColor(C.green[1], C.green[2], C.green[3], 0.38)
	f.top = CreateFrame("Frame", nil, f)
	f.top:SetAllPoints()
	f.top:SetFrameLevel(f.hp:GetFrameLevel() + 3)
	f.bd = Ink:Round(f.top, "OVERLAY", true, true)
	f.bd:SetAllPoints()
	f.bd:SetVertexColor(1, 1, 1, 0.06)
	f.glow = f:CreateTexture(nil, "BACKGROUND", nil, -2)
	f.glow:SetTexture(Ink.tex.glow)
	f.glow:SetPoint("TOPLEFT", -10, 10)
	f.glow:SetPoint("BOTTOMRIGHT", 10, -10)
	f.glow:SetAlpha(0)
	f.name = Ink:Text(f.top, F.semi, 11, C.text, "LEFT")
	f.name:SetPoint("TOPLEFT", 5, -4)
	f.name:SetWidth(R_W - 20)
	f.status = Ink:Text(f.top, F.sans, 9, C.muted, "RIGHT")
	f.status:SetPoint("BOTTOMRIGHT", -5, 5)
	-- 평균 템렙 (공대장 도구 · 전투 밖 · 공대장/부공대장일 때만, RaidLead.lua 가 채운다)
	f.ilvl = Ink:Text(f.top, F.latinB, 9, C.muted, "LEFT")
	f.ilvl:SetPoint("BOTTOMLEFT", 5, 5)
	f.ilvl:Hide()
	f.role = RoleIcon(f.top, 10)
	f.role:SetPoint("TOPRIGHT", -5, -5)
	f.crown = Crown(f.top, 10)
	RaidIcon(f, f.top, 14)
	f.ricon:SetPoint("TOP", f, "TOP", 0, -3)
	TargetMark(f, true)
	f.cdRaid = true
	-- 전투 준비 확인 표시 (칸 가운데)
	if ns.FX and ns.FX.AttachReady then pcall(ns.FX.AttachReady, f, f.top, 18, "CENTER", f, "CENTER", 0, -2) end
end

-- 직업색 → 35% 미만이면 빨강 (secret 체력에도 안전한 곡선)
local classCurves = {}
local function ClassLowColor(u, cr, cg, cb)
	if not (C_CurveUtil and UnitHealthPercent) then return cr, cg, cb end
	local key = string.format("%.2f%.2f%.2f", cr, cg, cb)
	local c = classCurves[key]
	if not c then
		c = C_CurveUtil.CreateColorCurve()
		c:SetType(Enum.LuaCurveType.Step)
		c:AddPoint(0, CreateColor(C.red[1], C.red[2], C.red[3], 1))
		c:AddPoint(0.35, CreateColor(cr, cg, cb, 1))
		classCurves[key] = c
	end
	local ok, col = pcall(UnitHealthPercent, u, true, c)
	if ok and col then return col:GetRGB() end
	return cr, cg, cb
end

local function RaidLook(f, r, g, b, dispel)
	if dispel then
		local dr, dg, db = dispel:GetRGB()
		f.hp:SetStatusBarColor(dr, dg, db, 0.30)
		f.line:SetStatusBarColor(dr, dg, db, 1)
		f.bd:SetVertexColor(dr, dg, db, 1)
		f.glow:SetVertexColor(dr, dg, db)
		f.glow:SetAlpha(0.4)
		return true
	end
	f.glow:SetAlpha(0)
	f.hp:SetStatusBarColor(r, g, b, 0.16)
	f.line:SetStatusBarColor(r, g, b, 1)
	return false
end

function M:UpdateRaid(f)
	local u = f:GetAttribute("unit")
	f.unit = u
	UpdateTargetMark(f)
	UpdateRaidIcon(f)
	if not u or not UnitExists(u) then return end
	f.name:SetText((UnitName(u)))
	local cr, cg, cb = ns.ClassColor(u)
	f.name:SetTextColor(cr, cg, cb)
	CornerCrown(f, IsLeader(u))
	safe(function()
		local mx = UnitHealthMax(u)
		f.hp:SetMinMaxValues(0, mx)
		f.line:SetMinMaxValues(0, mx)
		f.hp:SetValue(UnitHealth(u))
		f.line:SetValue(UnitHealth(u))
	end)
	ns.UpdateHealPredict(f.pred, u)
	local dead = plain(UnitIsDeadOrGhost(u))
	local off = plain(UnitIsConnected(u)) == false
	if off then
		f.status:SetText("오프")
		f.status:SetFont(F.semi, 9, "")
		f.name:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
	elseif dead then
		f.status:SetText("사망")
		f.status:SetFont(F.semi, 9, "")
		f.name:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
	else
		f.status:SetFont(F.sans, 9, "")
		local ok = pcall(function()
			local missing = UnitHealthMissing and UnitHealthMissing(u)
			if missing then f.status:SetText("-" .. Ink.Abbrev(missing)) else f.status:SetText(ns.HealthPercentText(u) .. "%") end
		end)
		if not ok then f.status:SetText("") end
	end
	local lr, lg, lb = ClassLowColor(u, cr, cg, cb)
	if f.dispelWatch then f.dispelWatch:SetUnit(u) end
	local hasDispel = RaidLook(f, lr, lg, lb, (not f.dispelWatch) and DispelColor(u) or nil)
	SetRole(f.role, UnitGroupRolesAssigned(u), true)
	if not hasDispel then
		local threat = plain(UnitThreatSituation(u))
		if threat and threat >= 2 then
			f.bd:SetVertexColor(C.red[1], C.red[2], C.red[3], 1)
		elseif UnitIsUnit(u, "player") then
			f.bd:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.55)
		else
			f.bd:SetVertexColor(1, 1, 1, 0.06)
		end
	end
	local inRange = UnitInRange(u)
	if f.SetAlphaFromBoolean and inRange ~= nil then safe(f.SetAlphaFromBoolean, f, inRange, 1, 0.4) else f:SetAlpha(1) end
	if self.CDPaint then pcall(self.CDPaint, self, f) end
	if ns.LeadPaintILvl then pcall(ns.LeadPaintILvl, f, u) end
end

-------------------------------------------------------------------------------
-- 생성
-------------------------------------------------------------------------------
-- 파티 칸 묶음 보이기 조건
--  전투 중에는 묶음을 늘 켜 두고, 칸 하나하나는 "그 파티원이 있느냐"(RegisterUnitWatch)로만 보인다.
--  예전엔 묶음이 [group:party] 하나에 달려 있어서, 전투 중에 파티가 꾸려지면 묶음이 안 켜지고
--  전투가 끝나야 나타났다. 대상 프레임과 같은 방식(유닛 감시)이라 전투 중에도 바로 뜬다.
--  전투 밖 혼자일 때는 지금처럼 숨긴다 (편집 모드 자석 정렬이 빈 상자에 붙지 않게).
local PARTY_VIS = "[group:raid] hide; [group:party] show; [combat] show; hide"
M.PARTY_VIS = PARTY_VIS

function M:BuildParty()
	local holder = CreateFrame("Frame", "InkUIParty", Ink.root, "SecureHandlerStateTemplate")
	holder:SetSize(P_W, 4 * (P_H + P_GAP))
	RegisterStateDriver(holder, "visibility", PARTY_VIS)
	self.party = {}
	for i = 1, 4 do
		local f = CreateFrame("Button", "InkUIParty" .. i, holder, "SecureUnitButtonTemplate")
		f:SetSize(P_W, P_H)
		f:SetPoint("TOPLEFT", 0, -(i - 1) * (P_H + P_GAP))
		f.unit = "party" .. i
		f:SetAttribute("unit", f.unit)
		f:SetAttribute("*type1", "target")
		f:SetAttribute("*type2", "togglemenu")
		f:RegisterForClicks("AnyUp")
		f:SetScript("OnEnter", UnitFrame_OnEnter)
		f:SetScript("OnLeave", UnitFrame_OnLeave)
		f:SetScript("OnShow", function(self) M:UpdateParty(self) end)
		f.dirty = true
		BuildPartyVisual(f)
		M:AttachPartyAuras(f)
		RegisterUnitWatch(f)
		self.party[i] = f
	end
	self.partyHolder = holder
	Ink:Movable("party", "파티", holder, "left", 24, 280)
end

function M:BuildRaid()
	local h = CreateFrame("Frame", "InkUIRaid", Ink.root, "SecureGroupHeaderTemplate")
	h:SetAttribute("template", "SecureUnitButtonTemplate")
	h:SetAttribute("showRaid", true)
	h:SetAttribute("showParty", false)
	h:SetAttribute("showPlayer", true)
	h:SetAttribute("groupBy", "GROUP")
	h:SetAttribute("groupingOrder", "1,2,3,4,5,6,7,8")
	h:SetAttribute("maxColumns", 8)
	h:SetAttribute("unitsPerColumn", 5)
	h:SetAttribute("point", "TOP")
	h:SetAttribute("yOffset", -R_GAP)
	h:SetAttribute("columnAnchorPoint", "LEFT")
	h:SetAttribute("columnSpacing", R_COLGAP)
	h:SetAttribute("initialConfigFunction", ([[
		self:SetWidth(%d)
		self:SetHeight(%d)
		self:SetAttribute("*type1", "target")
		self:SetAttribute("*type2", "togglemenu")
		self:GetParent():CallMethod("InitButton", self:GetName())
	]]):format(R_W, R_H))
	h.InitButton = function(_, name)
		local f = _G[name]
		if not f or f.inkBuilt then return end
		f.inkBuilt = true
		BuildRaidVisual(f)
		f.dispelWatch = ns.DispelWatch(f, function(btn)
			local fill = btn:CreateTexture(nil, "ARTWORK")
			fill:SetTexture(Ink.tex.white)
			fill:SetAllPoints(f.hp:GetStatusBarTexture())
			fill:SetAlpha(0.3)
			local line = btn:CreateTexture(nil, "ARTWORK", nil, 1)
			line:SetTexture(Ink.tex.white)
			line:SetAllPoints(f.line:GetStatusBarTexture())
			local bd = Ink:Round(btn, "OVERLAY", true, true)
			bd:SetAllPoints(f)
			local glow = btn:CreateTexture(nil, "BACKGROUND")
			glow:SetTexture(Ink.tex.glow)
			glow:SetAllPoints(f.glow)
			glow:SetAlpha(0.4)
			return { fill, line, bd, glow }
		end, f.hp:GetFrameLevel() + 1)
		if not InCombatLockdown() then f:RegisterForClicks("AnyUp") end
		f:SetScript("OnEnter", UnitFrame_OnEnter)
		f:SetScript("OnLeave", UnitFrame_OnLeave)
		f:HookScript("OnAttributeChanged", function(self, key)
			if key == "unit" then M:UpdateRaid(self) end
		end)
		f:HookScript("OnShow", function(self) M:UpdateRaid(self) end)
		table.insert(M.raidButtons, f)
	end
	self.raidButtons = {}
	RegisterAttributeDriver(h, "state-visibility", "[group:raid] show; hide")
	self.raid = h
	Ink:Movable("raid", "레이드", h, "left", 16, 290, 8 * (R_W + R_COLGAP), 5 * (R_H + R_GAP))
end

-------------------------------------------------------------------------------
-- 테스트 모드 예시
-------------------------------------------------------------------------------
local FAKE_CLASS = {
	WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, PRIEST = { 1, 1, 1 }, MAGE = { 0.25, 0.78, 0.92 },
	ROGUE = { 1, 0.96, 0.41 }, WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1, 0.49, 0.04 }, HUNTER = { 0.67, 0.83, 0.45 },
}

local function FakeColor(hexDispel)
	local c = Ink.dispel[hexDispel]
	return { GetRGB = function() return c[1], c[2], c[3] end, GetRGBA = function() return c[1], c[2], c[3], 1 end }
end

function M:BuildPreview()
	if self.preview then return end
	local pv = CreateFrame("Frame", nil, Ink.root)
	pv:SetAllPoints(self.partyHolder)
	pv.members = {}
	local fake = {
		{ "방패벽", "WARRIOR", "TANK", "방어", 132355, 92, 40, 1, 3, { { 3, 136207 }, { nil, 132358 } } },
		{ "빛의서약", "PALADIN", "HEALER", "신성", 135920, 68, 54, 0, 1, { { 1, 136085 } } },
		{ "새벽바람", "PRIEST", "HEALER", "수양", 135940, 100, 81, 0, 2, { { 2, 136139 } }, true },
		{ "별똥별", "MAGE", "DAMAGER", "냉기", 135846, 24, 33, 0, 4, { { 4, 132274 }, { nil, 136071 } } },
	}
	for i, d in ipairs(fake) do
		local f = CreateFrame("Frame", nil, pv)
		f:SetSize(P_W, P_H)
		f:SetPoint("TOPLEFT", 0, -(i - 1) * (P_H + P_GAP))
		f.isPreview = true
		f.cdDemoCls = d[2]
		BuildPartyVisual(f)
		local cc = FAKE_CLASS[d[2]]
		f.name:SetText(d[1]); f.name:SetTextColor(cc[1], cc[2], cc[3])
		PlaceCrown(f.crown, f.name, 96, i == 1, 1)
		f.level:SetText("60")
		SetRole(f.role, d[3])
		f.spec.icon:SetTexture(d[5]); f.spec.text:SetText(d[4])
		f.spec:SetWidth(f.spec.text:GetStringWidth() + 23); f.spec:Show()
		f.pct:SetText(d[6])
		local low = d[6] < 35
		f.pct:SetTextColor(low and C.red[1] or C.text[1], low and C.red[2] or C.text[2], low and C.red[3] or C.text[3])
		f.hp:SetMinMaxValues(0, 100); f.hp:SetValue(d[6])
		f.power:SetMinMaxValues(0, 100); f.power:SetValue(d[7])
		f.power:SetStatusBarColor(d[1] == "방패벽" and C.rage[1] or C.mana[1], d[1] == "방패벽" and C.rage[2] or C.mana[2], d[1] == "방패벽" and C.rage[3] or C.mana[3])
		f.aggro:SetAlpha(d[8])
		if not ApplyDispelLook(f, FakeColor(d[9])) then f.hp:SetStatusBarColor(1, 1, 1) end
		for j, a in ipairs(d[10]) do
			local b = ns.AuraButton(f.auras, j)
			b.icon:SetTexture(a[2])
			local col = Ink.dispel[a[1] or 0]
			b.skin.border:SetVertexColor(col[1], col[2], col[3], col[4] or 1)
			b.cd:SetCooldown(GetTime() - 6, 20 + j * 6)
			b:Show()
		end
		for j, icon in ipairs({ 135987, 135932, 136078, 132333 }) do
			if j <= (i == 4 and 2 or 4) then
				local b = ns.AuraButton(f.buffRow, j)
				b.icon:SetTexture(icon)
				b:Show()
			end
		end
		if d[11] then f:SetAlpha(0.45) end
		if i == 1 and f.tgt then f.tgt:SetAlpha(1) end
		pv.members[i] = f
	end
	pv:Hide()

	local rv = CreateFrame("Frame", nil, Ink.root)
	self.raidPreviewFrame = rv
	self:PlaceRaidPreview()
	rv:SetSize(8 * (R_W + R_COLGAP), 5 * (R_H + R_GAP))
	rv.cells = {}
	local roster = {
		{ "WARRIOR", 8 }, { "PRIEST", 6 }, { "PALADIN", 4 }, { "DRUID", 4 }, { "MAGE", 6 }, { "WARLOCK", 5 }, { "ROGUE", 4 }, { "HUNTER", 3 },
	}
	local names = { "방패벽", "철벽수호", "강철심장", "분노폭발", "투사의혼", "붉은도끼", "돌주먹", "사자후", "새벽바람", "빛무리", "은총", "성스러운손", "신의가호", "치유의샘",
		"빛의서약", "은빛맹세", "정의구현", "성전사", "달빛곰", "숲수호자", "별가루", "이끼발", "별똥별", "얼음꽃", "불꽃놀이", "비전술사", "서리발", "화염장인",
		"어둠불꽃", "그림자손", "영혼수확", "공포의밤", "저주꾼", "일단테스트도적", "그림자칼", "독침", "소리없이", "바람사냥꾼", "매의눈", "야수조련" }
	local list = {}
	for _, r in ipairs(roster) do for _ = 1, r[2] do table.insert(list, r[1]) end end
	local special = { [1] = "aggro", [2] = "aggro", [6] = "dead", [14] = "off", [21] = 18, [28] = 31, [4] = 1, [12] = 4, [23] = 2, [31] = 3, [18] = "oor", [34] = "oor", [39] = "oor" }
	for i = 1, 40 do
		local f = CreateFrame("Frame", nil, rv)
		BuildRaidVisual(f)
		local g, slot = (i - 1) % 8, math.floor((i - 1) / 8)
		f:SetPoint("TOPLEFT", g * (R_W + R_COLGAP), -slot * (R_H + R_GAP))
		local cls = list[i]
		local cc = FAKE_CLASS[cls]
		local sp = special[i]
		rv.cells[i] = f
		f.cdDemoCls = cls
		local hp = (sp == "dead" or sp == "off") and 0 or (type(sp) == "number" and sp > 4 and sp) or (i % 4 == 0 and 100 or ((i * 37) % 55) + 45)
		f.name:SetText(names[i]); f.name:SetTextColor(cc[1], cc[2], cc[3])
		f.hp:SetValue(hp / 100); f.line:SetValue(hp / 100)
		local dispel = (type(sp) == "number" and sp <= 4) and FakeColor(sp) or nil
		if hp > 0 and hp < 35 then RaidLook(f, C.red[1], C.red[2], C.red[3], dispel) else RaidLook(f, cc[1], cc[2], cc[3], dispel) end
		if sp == "dead" or sp == "off" then
			f.status:SetFont(F.semi, 9, ""); f.status:SetText(sp == "dead" and "사망" or "오프")
			f.name:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
		else
			f.status:SetText(hp < 100 and ("-" .. string.format("%.1fk", (100 - hp) * 0.42)) or "")
		end
		if sp == "aggro" and not dispel then f.bd:SetVertexColor(C.red[1], C.red[2], C.red[3], 1) end
		if names[i] == "일단테스트도적" then f.bd:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.55) end
		if sp == "oor" then f:SetAlpha(0.4) end
		local role = (i == 1 or i == 2 or i == 19) and "TANK" or ((cls == "PRIEST" or cls == "PALADIN" or i == 20) and "HEALER") or nil
		SetRole(f.role, role, true)
	end
	rv:Hide()
	self.preview = { party = pv, raid = rv }
end

-- 레이드 예시는 레이드 칸과 같은 자리에 (레이드 칸이 숨겨져 있거나 위치가 없으면 기본 자리)
function M:PlaceRaidPreview()
	local rv = self.raidPreviewFrame
	if not rv then return end
	rv:ClearAllPoints()
	local point, rel, relPoint, x, y
	if self.raid and self.raid.GetPoint then point, rel, relPoint, x, y = self.raid:GetPoint(1) end
	if point then
		rv:SetPoint(point, rel, relPoint, x, y)
	else
		Ink:PlaceLeft(rv, 16, 290)
	end
end

function M:SetTest(on)
	self.testing = on
	if on then self:BuildPreview() end
	self:PlaceRaidPreview()
	if not self.preview then return end
	local cfg = Ink.modules.Config
	local which = cfg and cfg.testGroup or "party"
	self.preview.party:SetShown(on and Ink.db.party and which == "party")
	self.preview.raid:SetShown(on and Ink.db.raid and which == "raid")
	if on and self.CDDemoAll then pcall(self.CDDemoAll, self) end
	self:PreviewFX(on)
end

-- 파티 예시에서 효과 보여 주기: 잔상 / 사망·부활 / 전투 준비 확인 / 해제 디버프 숨쉬기
local BASE_HP = { 92, 68, 100, 24 }
function M:PreviewFX(on)
	local fx = ns.FX
	local members = self.preview and self.preview.party.members or {}
	if not fx then return end
	if not on then
		Ink:Loop("groupFX", nil)
		for i, f in ipairs(members) do
			GlowBreathe(f, false)
			fx.MemberReady(f, nil)
			if f.fxVeil then f.fxVeil:SetAlpha(0) end
			f.fxWasDead = nil
			fx.TrailFake(f.hp, BASE_HP[i])
		end
		for _, f in ipairs(self.preview and self.preview.raid.cells or {}) do fx.MemberReady(f, nil) end
		return
	end
	local cells = self.preview and self.preview.raid.cells or {}
	local lastHit, lastDeath, lastReady, dead = 0, 0, -99, false
	local lastReadyR, lastCD = -99, GetTime()
	Ink:Loop("groupFX", function()
		local now = GetTime()
		for _, f in ipairs(members) do
			if f.fxDispel then GlowBreathe(f, fx.demoOn("dispelPulse")) end
		end
		if fx.demoOn("trail") and now - lastHit > 2.4 then
			lastHit = now
			for i, f in ipairs(members) do
				if not (i == 4 and dead) then
					local v = math.max(5, BASE_HP[i] - math.random(10, 35))
					fx.TrailFake(f.hp, v)
					C_Timer.After(1.4, function() if M.testing then fx.TrailFake(f.hp, BASE_HP[i]) end end)
				end
			end
		end
		local m4 = members[4]
		if m4 and fx.demoOn("deathFade") and now - lastDeath > 3 then
			lastDeath = now
			dead = not dead
			if m4.fxWasDead == nil then m4.fxWasDead = false end
			fx.MemberDead(m4, dead)
			m4.pct:SetFont(dead and F.semi or F.num, dead and 13 or 20, "")
			m4.pct:SetText(dead and "사망" or tostring(BASE_HP[4]))
			m4.pctSign:SetShown(not dead)
			fx.TrailFake(m4.hp, dead and 0 or BASE_HP[4])
		elseif m4 and not fx.demoOn("deathFade") and dead then
			dead = false
			fx.MemberDead(m4, false)
			m4.pct:SetFont(F.num, 20, "")
			m4.pct:SetText(tostring(BASE_HP[4]))
			m4.pctSign:Show()
		end
		if fx.demoOn("readyCheck") and now - lastReady > 7 then
			lastReady = now
			for i, f in ipairs(members) do fx.MemberReady(f, "waiting", (i - 1) * 0.07) end
			for i, f in ipairs(members) do
				C_Timer.After(1 + i * 0.45, function()
					if fx.demoOn("readyCheck") then fx.MemberReady(f, i == 3 and "notready" or "ready") end
				end)
			end
			C_Timer.After(3.4, function() for _, f in ipairs(members) do fx.MemberReadyEnd(f, 0.8) end end)
		elseif not fx.demoOn("readyCheck") and lastReady > 0 then
			lastReady = -99
			for _, f in ipairs(members) do fx.MemberReady(f, nil) end
		end
		-- 공격대 예시: 전투 준비 확인 (6 사망 · 14 오프는 끝까지 답이 없어 "준비 안 됨" · 27 거절)
		local rvShown = M.preview and M.preview.raid:IsShown()
		if rvShown and fx.demoOn("readyCheck") and now - lastReadyR > 8 then
			lastReadyR = now
			for i, f in ipairs(cells) do fx.MemberReady(f, "waiting", (i - 1) * 0.015) end
			for i, f in ipairs(cells) do
				if i ~= 6 and i ~= 14 then
					C_Timer.After(0.9 + (i % 9) * 0.22 + math.floor(i / 9) * 0.07, function()
						if M.testing and fx.demoOn("readyCheck") then fx.MemberReady(f, i == 27 and "notready" or "ready") end
					end)
				end
			end
			C_Timer.After(4.2, function()
				if not M.testing then return end
				for _, f in ipairs(cells) do
					if f.fxReady and f.fxReady.status == "waiting" then fx.MemberReady(f, "notready") end
					fx.MemberReadyEnd(f, 1.2)
				end
			end)
		elseif not (rvShown and fx.demoOn("readyCheck")) and lastReadyR > 0 then
			lastReadyR = -99
			for _, f in ipairs(cells) do fx.MemberReady(f, nil) end
		end
		-- 차단 · 생존기 쿨 예시는 12초마다 다시
		if now - lastCD > 12 and M.CDDemoAll then
			lastCD = now
			pcall(M.CDDemoAll, M)
		end
	end)
end

-------------------------------------------------------------------------------
-- 차단 · 생존기 · 공생기 재사용 대기시간 (파티 칸 오른쪽 · 공격대 칸 왼쪽 아래)
--  어디서 알아내나 (믿을 만한 순)
--   ① 내가 쓴 기술: 내 시전은 주문 번호가 공개 → 실제 재사용 시간까지 읽어서 배운다 (Ink.db.cdLearn)
--   ② FOA 쓰는 파티원: 자기 기술을 쓰면 애드온 메시지(FOACD)로 남은 시간을 알려 준다 → 전투 중에도 정확
--   ③ 다른 파티원 시전: 주문 번호가 공개일 때만 (포에버는 전투 중 남의 주문 번호를 감춘다 · 시전 GUID 가 공개면 거기서 번호를 읽는다)
--   ④ 파티원 버프: 방벽 · 회피 · 무적처럼 버프가 붙는 생존기는 버프가 보이면 그때 시작으로 (전투 중 버프가 감춰지면 전투 끝나고 남아 있는 것만)
--   ⑤ 차단 추정: 적 시전이 끊긴 그 순간 감춰진 시전을 한 차단 직업이 딱 한 명이면 그 사람의 차단으로
--  파티 칸: 그 직업 기본 기술 + 한 번이라도 본 기술 (대기 중이면 어둡게 + 남은 시간)
--   FOA 를 안 쓰는 사람의 "쓰는 걸 못 본" 기술은 준비됐다고 단정하지 않고 흐리게 + ? (추정)
--  공격대 칸: 대기 중인 것만 작게 두 개
--  보스전 등에서 애드온 메시지가 막히면 모아 뒀다가 다시 열릴 때 남은 시간으로 보낸다
--  조사 기록: Ink.db.groupCdProbe (전투 안/밖에서 무엇이 감춰지는지 · 메시지가 오가는지 · [이름] = { 전투, 밖 })
--   (예전 이름 cdProbe 는 가방 모듈의 장신구 쿨 조사와 이름이 겹쳐 서로 지웠다)
-------------------------------------------------------------------------------
do
	-- { 기본 주문 번호, 재사용(초), 종류, 직업 기본 기술 } · 순위가 다른 같은 기술은 이름으로 묶는다
	--  종류: int = 차단 · 기절 / def = 개인 생존기 / raid = 공생기 · 외부 생존기 · 전투 부활
	--  기본 기술이 아닌 것(특성 · 종족 · 소환수)은 한 번 쓰는 걸 본 뒤부터 보인다
	local LIST = {
		WARRIOR = { { 6552, 10, "int", true }, { 72, 12, "int" }, { 871, 1800, "def", true }, { 12975, 600, "def" } },
		ROGUE = { { 1766, 10, "int", true }, { 5277, 300, "def", true }, { 1856, 300, "def", true }, { 31224, 60, "def" } },
		MAGE = { { 2139, 30, "int", true }, { 11958, 300, "def" } },
		SHAMAN = { { 8042, 6, "int", true }, { 57994, 12, "int" }, { 16190, 300, "raid" }, { 2825, 600, "raid" }, { 32182, 600, "raid" } },
		PALADIN = { { 853, 60, "int", true }, { 642, 300, "def", true }, { 498, 300, "def" }, { 1022, 300, "raid", true },
			{ 633, 3600, "raid", true }, { 19752, 3600, "raid" }, { 31821, 120, "raid" } },
		PRIEST = { { 15487, 45, "int" }, { 13908, 600, "def" }, { 10060, 180, "raid" }, { 33206, 180, "raid" }, { 47788, 180, "raid" },
			{ 64843, 480, "raid" } },
		DRUID = { { 5211, 60, "int" }, { 16979, 15, "int" }, { 22812, 60, "def", true }, { 22842, 180, "def" },
			{ 740, 300, "raid", true }, { 29166, 360, "raid", true }, { 20484, 1800, "raid", true } },
		HUNTER = { { 19503, 30, "int" }, { 34490, 20, "int" }, { 5384, 30, "def", true }, { 19263, 300, "def" } },
		WARLOCK = { { 19244, 24, "int" }, { 6789, 120, "int" }, { 20707, 1800, "raid" } },
	}
	local INT_GUESS = { WARRIOR = true, ROGUE = true, MAGE = true, SHAMAN = true } -- 차단 추정을 해도 되는 직업
	local CAT_ORDER = { int = 1, def = 2, raid = 3 }
	local CAT_COL = { int = C.accent, def = C.green, raid = C.healer or C.mana }
	local CAT_LABEL = { int = "차단 · 기절", def = "생존기", raid = "공생기 · 외부 생존기" }
	local SRC_RANK = { demo = 0, guess = 1, aura = 2, seen = 2, comm = 3, self = 4 }
	local SRC_LABEL = { demo = "테스트 모드 예시", guess = "적 시전이 끊긴 순간으로 추정 (틀릴 수 있어요)", seen = "시전을 직접 확인",
		aura = "그 사람에게 붙은 버프로 확인",
		comm = "그 사람의 FOA 가 알려 줌", self = "내가 씀" }
	local PREFIX = "FOACD"
	local issecret = issecretvalue or function() return false end
	local BYID, BYNAME, BYCLS = {}, {}, {}
	local state, known, ver = {}, {}, {}
	local told = {} -- [key] = true: 그 사람의 FOA 가 "가진 기술" 목록을 알려 줌 (직업 기본 추측 대신 이것만)
	local unitKey, clsOf, unitOf, nameKey, petOwner, lastSecret = {}, {}, {}, {}, {}, {}
	local myKey, built = nil, false

	local function SpellName(id)
		local ok, n = pcall(function()
			if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
			return (GetSpellInfo(id))
		end)
		if ok and n and not issecret(n) and n ~= "" then return n end
	end
	local function SpellIcon(id)
		local ok, t = pcall(function()
			if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
			return select(3, GetSpellInfo(id))
		end)
		if ok and t then return t end
		return 134400
	end

	local function Build()
		if built then return end
		built = true
		for cls, list in pairs(LIST) do
			BYCLS[cls] = {}
			for i, r in ipairs(list) do
				local e = { id = r[1], cd = r[2], cat = r[3], base = r[4], cls = cls, ord = i }
				e.name = SpellName(e.id)
				BYID[e.id] = e
				if e.name then
					BYNAME[e.name] = BYNAME[e.name] or e
					BYCLS[cls][#BYCLS[cls] + 1] = e
				end
			end
		end
	end

	local function Probe()
		local p = Ink.db.groupCdProbe
		if type(p) ~= "table" or p.v ~= 2 then
			p = { v = 2, n = {}, list = {} }
			Ink.db.groupCdProbe = p
		end
		return p
	end
	local function Count(k)
		local p = Probe()
		local t = p.n[k]
		if not t then t = { 0, 0 }; p.n[k] = t end
		local i = InCombatLockdown() and 1 or 2
		t[i] = t[i] + 1
	end
	local function Note(fmt, ...)
		local p = Probe()
		if #p.list >= 80 then table.remove(p.list, 1) end -- 오래된 것부터 버림 (예전엔 꽉 차면 새 기록이 안 남았다)
		p.list[#p.list + 1] = table.concat({ date("%m-%d %H:%M:%S"), GetRealZoneText and GetRealZoneText() or "",
			InCombatLockdown() and "전투" or "밖", string.format(fmt, ...) }, "|")
	end

	local function PlainGUID(u)
		local ok, g = pcall(UnitGUID, u)
		if ok and g and not issecret(g) then return g end
	end
	local function Key(u)
		if not u then return end
		return PlainGUID(u) or unitKey[u]
	end
	local function Owner(unit)
		if unit == "player" then return "player" end
		if unit == "pet" then return "player", true end
		local n = unit:match("^raidpet(%d+)$")
		if n then return "raid" .. n, true end
		n = unit:match("^partypet(%d)$")
		if n then return "party" .. n, true end
		if unit:match("^raid%d+$") or unit:match("^party%d$") then return unit end
	end
	local function Roster()
		myKey = PlainGUID("player") or myKey
		local units = { "player", "party1", "party2", "party3", "party4" }
		if IsInRaid() then for i = 1, 40 do units[#units + 1] = "raid" .. i end end
		local realm = GetNormalizedRealmName and GetNormalizedRealmName() or ""
		for _, u in ipairs(units) do
			if UnitExists(u) then
				local g = PlainGUID(u)
				if g then
					unitKey[u] = g
					unitOf[g] = u
					local ok, _, cls = pcall(UnitClass, u)
					if ok and cls and not issecret(cls) then clsOf[g] = cls end
					local okN, n, r = pcall(UnitName, u)
					if okN and n and not issecret(n) and not issecret(r) then
						nameKey[n] = g
						nameKey[n .. "-" .. ((r and r ~= "") and r or realm)] = g
					end
					local pu = (u == "player") and "pet" or u:gsub("^(%a+)(%d+)$", "%1pet%2")
					local pg = PlainGUID(pu)
					if pg then petOwner[pg] = g end
				end
			else
				unitKey[u] = nil
			end
		end
	end

	local function Learned(e)
		local L = Ink.db.cdLearn
		return (L and tonumber(L[e.id])) or e.cd
	end
	local function Active(key, e, now)
		local st = state[key] and state[key][e.id]
		if st and st.start + st.dur > (now or GetTime()) + 0.05 then return st end
	end
	local function RefreshAll(force)
		for _, f in ipairs(M.party or {}) do if f:IsVisible() then M:CDPaint(f, force) end end
		for _, f in ipairs(M.raidButtons or {}) do if f:IsVisible() then M:CDPaint(f, force) end end
	end
	local function Start(key, e, start, dur, src, force)
		if not (key and e) then return end
		local st = state[key]
		if not st then st = {}; state[key] = st end
		local cur = st[e.id]
		if cur and not force and math.abs(cur.start - start) < 2 and (SRC_RANK[src] or 0) <= (SRC_RANK[cur.src] or 0) then return end
		st[e.id] = { start = start, dur = dur, src = src }
		local k = known[key]
		if not k then k = {}; known[key] = k end
		k[e.id] = true
		ver[key] = (ver[key] or 0) + 1
		RefreshAll()
	end

	-- 애드온 메시지: s:번호:남은초:재사용초 (내 기술) · q (가진 대기시간 알려 달라)
	local function Channel()
		if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
		if IsInRaid() then return "RAID" end
		if IsInGroup() then return "PARTY" end
	end
	-- 전장 · 보스전 등에서는 애드온 메시지가 통째로 잠긴다 (보내면 11 = 잠김)
	--  잠긴 동안은 보내 보지도 않고, 잠김이 풀릴 만한 때(전투 끝 · 보스 끝 · 지역 이동 · 60초 뒤)에 다시
	local lockUntil, lastFail = 0, nil
	local function Locked()
		local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
		if f then
			local ok, v = pcall(f)
			if ok and v == true then return true end
		end
		return GetTime() < lockUntil
	end
	local function Send(msg)
		local ch = Channel()
		if not ch or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
		if Locked() then Count("메시지_잠김") return false end
		local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, ch)
		if ok and (res == nil or res == true or res == 0) then
			Count("메시지_보냄")
			lastFail = nil
			return true
		end
		Count("메시지_실패")
		-- 3 · 8 = 너무 자주 (잠깐 뒤 다시) · 그 밖(11 잠김 등) = 한동안 보내지 않음
		if res ~= 3 and res ~= 8 then lockUntil = GetTime() + 60 end
		if lastFail ~= tostring(res) then
			lastFail = tostring(res)
			Note("메시지 실패 %s %s", ch, lastFail)
		end
		return false
	end
	-- 보스전 · 쐐기처럼 애드온 메시지가 막히는 동안 못 보낸 내 대기시간: 다시 열리면 그때 남은 시간으로
	local pending, retryOn = {}, false
	local SendState
	local function Retry()
		if retryOn then return end
		retryOn = true
		C_Timer.After(Locked() and 60 or 3, function()
			retryOn = false
			local left = false
			for id, e in pairs(pending) do
				pending[id] = nil
				if not SendState(e) then left = true end
			end
			if left then Retry() end
		end)
	end
	SendState = function(e)
		local st = myKey and Active(myKey, e)
		if not st then pending[e.id] = nil return true end
		local rem = st.start + st.dur - GetTime()
		if rem < 1 then pending[e.id] = nil return true end
		if Send(string.format("s:%d:%d:%d", e.id, math.floor(rem + 0.5), math.floor(st.dur + 0.5))) then
			pending[e.id] = nil
			return true
		end
		pending[e.id] = e
		Retry()
		return false
	end

	local function OwnCast(e, spellID, now)
		myKey = myKey or PlainGUID("player")
		if not myKey then return end
		local cur = Active(myKey, e, now)
		if cur and now - cur.start < 1 then return end
		Start(myKey, e, now, Learned(e), "self", true)
		C_Timer.After(0.25, function()
			local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
			if ok and type(info) == "table" then
				local s0, d0 = info.startTime, info.duration
				if not issecret(s0) and not issecret(d0) and type(d0) == "number" and d0 >= 3 and type(s0) == "number" and s0 > 0 then
					Ink.db.cdLearn = Ink.db.cdLearn or {}
					Ink.db.cdLearn[e.id] = math.floor(d0 + 0.5)
					Start(myKey, e, s0, d0, "self", true)
				else
					Count((issecret(s0) or issecret(d0)) and "내쿨_비공개" or "내쿨_못읽음")
				end
			end
			SendState(e)
		end)
	end

	local function OnCast(unit, spellID, castGUID)
		local owner, isPet = Owner(unit)
		if not owner then return end
		local key = Key(owner)
		if not key then return end
		if key == myKey and owner ~= "player" then return end -- 내 시전은 player 쪽에서 한 번만
		local now = GetTime()
		-- 주문 번호가 감춰져도 시전 GUID("Cast-3-…-주문번호-…")가 공개면 거기서 읽는다
		if issecret(spellID) and owner ~= "player" and type(castGUID) == "string" and not issecret(castGUID) then
			local id = tonumber(castGUID:match("^Cast%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
			if id then spellID = id; Count("파티시전_GUID로읽음") end
		end
		if issecret(spellID) then
			if owner == "player" then
				Count(isPet and "내소환수시전_비공개" or "내시전_비공개")
			else
				Count("파티시전_비공개")
				lastSecret[key] = now
			end
			return
		end
		Count(owner == "player" and "내시전_공개" or "파티시전_공개")
		if not built then Build() end
		local e = BYNAME[SpellName(spellID) or ""]
		if not e then return end
		if owner == "player" then
			OwnCast(e, spellID, now)
		else
			Note("%s %s", unit, e.name or "?")
			Start(key, e, now, Learned(e), "seen")
		end
	end

	local function OnComm(text, sender)
		if issecret(text) or issecret(sender) then Count("메시지_받음_비공개") return end
		if type(text) ~= "string" or type(sender) ~= "string" then return end
		local key = nameKey[sender] or (Ambiguate and (nameKey[Ambiguate(sender, "none")] or nameKey[Ambiguate(sender, "short")]))
		if not key then
			Roster()
			key = nameKey[sender] or (Ambiguate and nameKey[Ambiguate(sender, "short")])
		end
		if not key or key == myKey then return end
		Count("메시지_받음")
		if not built then Build() end
		local kind, a, b, c = strsplit(":", text)
		if kind == "q" then M:CDSync() return end
		if kind == "k" then
			local k = {}
			for id in (a or ""):gmatch("%d+") do
				if BYID[tonumber(id)] then k[tonumber(id)] = true end
			end
			local any = next(k) ~= nil
			for id in pairs(known[key] or {}) do k[id] = true end
			known[key] = k
			if any then told[key] = true end -- 빈 목록이면 직업 기본 추측을 그대로 둔다
			ver[key] = (ver[key] or 0) + 1
			RefreshAll()
			return
		end
		local e = BYID[tonumber(a) or 0]
		if kind == "s" and e then
			local rem, dur = tonumber(b), tonumber(c)
			if rem and dur and rem > 0 then Start(key, e, GetTime() - (dur - rem), dur, "comm") end
		end
	end

	-- ④ 파티원 버프로 생존기 · 외부 생존기 알아내기
	--  버프 번호가 시전 번호와 다른 것만 따로 (나머지는 같은 번호거나 같은 이름)
	local AURA_ALIAS = { [12976] = 12975, [11327] = 1856, [11329] = 1856, [26888] = 1856 }
	local function AuraEntry(a)
		local id, n = a.spellId, a.name
		if issecret(id) then return nil, true end
		if not built then Build() end
		local e = type(id) == "number" and BYID[AURA_ALIAS[id] or id]
		if not e and type(n) == "string" and not issecret(n) then e = BYNAME[n] end
		if e and (e.cat == "def" or e.cat == "raid") then return e end
	end
	-- 누가 썼나: 버프를 건 사람(공개일 때) · 아니면 자기 생존기는 버프가 붙은 사람 · 외부 생존기는 그 직업이 파티에 한 명일 때만
	local function AuraOwner(unit, a, e)
		local su = a.sourceUnit
		if type(su) == "string" and not issecret(su) then
			local o = Owner(su)
			if o then return o end
		end
		local key = Key(unit)
		if e.cat == "def" and key and clsOf[key] == e.cls then return unit end
		local hit, n = nil, 0
		for g, c in pairs(clsOf) do
			if c == e.cls and unitOf[g] and UnitExists(unitOf[g]) then n = n + 1; hit = unitOf[g] end
		end
		if n == 1 then return hit end
	end
	local function AuraSeen(unit, a, scan)
		local e, hidden = AuraEntry(a)
		if hidden then Count("파티버프_비공개") return end
		if not e then return end
		local owner = AuraOwner(unit, a, e)
		if not owner or owner == "player" then return end -- 내 기술은 내 시전으로 이미 정확
		local key = Key(owner)
		if not key or key == myKey or clsOf[key] ~= e.cls then return end
		local now = GetTime()
		local exp, dur = a.expirationTime, a.duration
		local start
		if not issecret(exp) and not issecret(dur) and type(exp) == "number" and type(dur) == "number" and dur > 0 and exp > 0 then
			start = exp - dur
		elseif not scan then
			start = now   -- 방금 붙은 버프 = 방금 씀
		end
		if not start or Active(key, e, now) then return end
		Count("파티버프_공개")
		Note("%s 버프 %s", owner, e.name or "?")
		Start(key, e, start, Learned(e), "aura")
	end
	local auraN = 0
	local function OnAura(unit, info)
		-- 조사: 버프 이벤트가 어떤 모양으로 오는지 (처음 몇 번만 자세히)
		auraN = auraN + 1
		if type(info) ~= "table" or issecret(info) then
			Count(info == nil and "버프_정보없음" or "버프_정보감춤")
			return
		end
		local added = info.addedAuras
		if added == nil then
			if not issecret(info.isFullUpdate) and info.isFullUpdate then Count("버프_전체갱신") end
			return
		end
		if type(added) ~= "table" or issecret(added) then Count("버프_목록감춤") return end
		for _, a in ipairs(added) do
			if type(a) ~= "table" then
			elseif issecret(a) then Count("버프_항목감춤")
			else
				Count("버프_항목")
				if auraN <= 400 and not issecret(a.spellId) and a.spellId and BYID[AURA_ALIAS[a.spellId] or a.spellId] then
					Note("%s 버프 번호 공개 %s · 건사람 %s · 시간 %s", unit, tostring(a.spellId),
						issecret(a.sourceUnit) and "감춤" or tostring(a.sourceUnit), issecret(a.duration) and "감춤" or tostring(a.duration))
				end
				pcall(AuraSeen, unit, a)
			end
		end
	end
	-- 전투가 끝나면 아직 남아 있는 생존기 버프를 한 번 훑는다 (전투 중 버프가 감춰졌을 때 시작 시각을 되살림)
	local function ScanGroupAuras()
		if not ns.ReadAuras then return end
		local units = {}
		if IsInRaid() then for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
		else for i = 1, 4 do units[#units + 1] = "party" .. i end end
		for _, u in ipairs(units) do
			if UnitExists(u) and not UnitIsUnit(u, "player") then
				local list = ns.ReadAuras(u, "HELPFUL", 40)
				for _, a in ipairs(list or {}) do
					if type(a) == "table" and not issecret(a) then pcall(AuraSeen, u, a, true) end
				end
			end
		end
	end

	-- 차단 추정
	local function IntFor(key)
		if not built then Build() end
		local k, st = known[key], state[key]
		if k and st then
			local best, bt
			for id in pairs(k) do
				local e, s = BYID[id], st[id]
				if e and e.cat == "int" and s and (not bt or s.start > bt) then best, bt = e, s.start end
			end
			if best then return best end
		end
		local cls = clsOf[key]
		if not (cls and INT_GUESS[cls]) then return end
		if cls == "WARRIOR" then
			local u = unitOf[key]
			if u and plain(UnitGroupRolesAssigned(u)) == "TANK" and BYID[72] and BYID[72].name then return BYID[72] end
		end
		for _, e in ipairs(BYCLS[cls] or {}) do if e.cat == "int" and e.base then return e end end
	end
	local function Guess(key, t)
		local e = IntFor(key)
		if not e or Active(key, e, t) then return end
		Count("차단_추정")
		Start(key, e, t, Learned(e), "guess")
	end
	local lastIntAt = 0
	local function OnInterrupted(unit, by)
		if type(unit) ~= "string" or issecret(unit) then return end
		if unit == "player" or unit == "pet" or unit == "vehicle" or unit:find("^party") or unit:find("^raid") then return end
		local now = GetTime()
		if now - lastIntAt < 0.3 then return end -- 같은 적이 대상 · 이름표로 겹쳐 온다
		lastIntAt = now
		if issecret(by) then
			Count("끊은사람_비공개")
		elseif type(by) == "string" and by ~= "" then
			Count("끊은사람_공개")
			local key = petOwner[by] or (clsOf[by] and by)
			if key and key ~= myKey then C_Timer.After(0.1, function() Guess(key, now) end) end
			return
		end
		C_Timer.After(0.08, function()
			local hit, n = nil, 0
			for key, t in pairs(lastSecret) do
				if key ~= myKey and math.abs(t - now) < 0.15 then
					local e = IntFor(key)
					if e and not Active(key, e, now) then n = n + 1; hit = key end
				end
			end
			if n == 1 then Guess(hit, now) end
		end)
	end

	-- 그리기
	local function FmtTime(s)
		s = math.floor(math.max(0, s) + 0.5)
		if s >= 3600 then return string.format("%d시간 %d분", math.floor(s / 3600), math.floor((s % 3600) / 60)) end
		if s >= 60 then return string.format("%d분 %d초", math.floor(s / 60), s % 60) end
		return s .. "초"
	end
	local function IconTip(b)
		local d = b.data
		if not d then return end
		GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
		GameTooltip:AddLine(d.e.name or "?", 1, 1, 1)
		local col = CAT_COL[d.e.cat]
		GameTooltip:AddLine(CAT_LABEL[d.e.cat] .. "  ·  재사용 " .. FmtTime(d.st and d.st.dur or Learned(d.e)), col[1], col[2], col[3])
		local rem = d.st and (d.st.start + d.st.dur - GetTime()) or 0
		if rem > 0 then
			GameTooltip:AddLine("남은 시간  " .. FmtTime(rem), C.text[1], C.text[2], C.text[3])
			GameTooltip:AddLine(SRC_LABEL[d.st.src] or "", C.muted[1], C.muted[2], C.muted[3])
		elseif d.guess then
			GameTooltip:AddLine("준비됐는지 모름 (추정)", C.muted[1], C.muted[2], C.muted[3])
			GameTooltip:AddLine("FOA 를 안 쓰는 파티원이라 전투 중에 쓴 건 게임이 애드온에 감춰요", C.muted[1], C.muted[2], C.muted[3], true)
			GameTooltip:AddLine("전투 밖에서 쓰거나 · 방벽처럼 버프가 보이면 그때부터 세요", C.muted[1], C.muted[2], C.muted[3], true)
		else
			GameTooltip:AddLine("쓸 수 있음", C.green[1], C.green[2], C.green[3])
		end
		GameTooltip:Show()
	end
	local function Icon(f, i)
		f.cdIcons = f.cdIcons or {}
		local b = f.cdIcons[i]
		if b then return b end
		local raid = f.cdRaid
		local size = raid and 13 or 20
		b = CreateFrame("Frame", nil, raid and f.top or f)
		b:SetSize(size, size)
		if raid then
			b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 4 + (i - 1) * (size + 2), 5)
			b:SetFrameLevel(f.top:GetFrameLevel() + 1)
		else
			b:SetPoint("TOPLEFT", f, "TOPRIGHT", 14 + (i - 1) * (size + 4), -38)
		end
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetPoint("TOPLEFT", 1, -1)
		b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
		b.skin = Ink:IconSkin(b, b.icon, true)
		b.skin.bg:SetVertexColor(0, 0, 0, 0.7)
		b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
		b.cd:SetPoint("TOPLEFT", 1, -1)
		b.cd:SetPoint("BOTTOMRIGHT", -1, 1)
		Ink:SkinCooldown(b.cd, true)
		safe(b.cd.SetHideCountdownNumbers, b.cd, raid and true or false)
		if not raid and b.cd.SetCountdownAbbrevThreshold then safe(b.cd.SetCountdownAbbrevThreshold, b.cd, 90) end
		b.cd:SetScript("OnCooldownDone", function() M:CDPaint(f, true) end)
		-- 추정 표시: FOA 를 안 쓰는 사람의 아직 못 본 기술 (준비됐는지 모름)
		b.q = Ink:Text(b, F.latinB, 10, C.text, "RIGHT")
		b.q:SetPoint("BOTTOMRIGHT", 1, -1)
		b.q:SetText("?")
		b.q:Hide()
		if not raid then
			b:EnableMouse(true)
			b:SetScript("OnEnter", IconTip)
			b:SetScript("OnLeave", GameTooltip_Hide)
		end
		b:Hide()
		f.cdIcons[i] = b
		return b
	end
	local function SortCD(a, b)
		local ca, cb = CAT_ORDER[a.e.cat], CAT_ORDER[b.e.cat]
		if ca ~= cb then return ca < cb end
		return a.e.ord < b.e.ord
	end

	function M:CDPaint(f, force)
		if not f then return end
		local on = Ink.db.groupCD ~= false
		local key, cls
		if f.cdFake then
			key, cls = f.cdFake, f.cdFakeCls
		elseif on and f.unit and UnitExists(f.unit) then
			key = Key(f.unit)
			if key then
				cls = clsOf[key]
				if not cls then
					local ok, _, c = pcall(UnitClass, f.unit)
					if ok and c and not issecret(c) then cls = c; clsOf[key] = c end
				end
			end
		end
		local v = key and (ver[key] or 0)
		if not force and f.cdKey == key and f.cdVer == v then return end
		f.cdKey, f.cdVer = key, v
		local show = {}
		if on and key and cls then
			if not built then Build() end
			local now, k = GetTime(), known[key]
			local sure = told[key] or key == myKey or f.cdFake
			for _, e in ipairs(BYCLS[cls] or {}) do
				local st = Active(key, e, now)
				if st or (not f.cdRaid and (e.base or (k and k[e.id]))) then show[#show + 1] = { e = e, st = st, guess = not st and not sure } end
			end
			table.sort(show, SortCD)
		end
		local max = f.cdRaid and 2 or 5
		for i = 1, max do
			local d = show[i]
			local b = (d or (f.cdIcons and f.cdIcons[i])) and Icon(f, i)
			if b then
				b.data = d
				if d then
					local col = CAT_COL[d.e.cat]
					b.icon:SetTexture(SpellIcon(d.e.id))
					if d.st then
						b.icon:SetDesaturated(not f.cdRaid)
						b.icon:SetAlpha(f.cdRaid and 1 or 0.8)
						b.skin.border:SetVertexColor(col[1], col[2], col[3], f.cdRaid and 0.9 or 0.35)
						b.cd:SetCooldown(d.st.start, d.st.dur)
					elseif d.guess then
						-- 준비됐는지 모름: 흐리게 + ? (준비됐다고 단정하지 않는다)
						b.icon:SetDesaturated(false)
						b.icon:SetAlpha(0.45)
						b.skin.border:SetVertexColor(col[1], col[2], col[3], 0.3)
						safe(b.cd.Clear, b.cd)
					else
						b.icon:SetDesaturated(false)
						b.icon:SetAlpha(1)
						b.skin.border:SetVertexColor(col[1], col[2], col[3], 0.9)
						safe(b.cd.Clear, b.cd)
					end
					if b.q then b.q:SetShown(d.guess and true or false) end
					b:Show()
				else
					safe(b.cd.Clear, b.cd)
					if b.q then b.q:Hide() end
					b:Hide()
				end
			end
		end
	end

	function M:CDRefreshAll()
		RefreshAll(true)
		local pv = self.preview
		if pv then
			for _, f in ipairs(pv.party.members or {}) do self:CDPaint(f, true) end
			for _, f in ipairs(pv.raid.cells or {}) do if f.cdFake then self:CDPaint(f, true) end end
		end
	end

	-- 전투 밖에서 내 대기시간을 파티에 알려 준다 (새로 들어온 사람 · q 요청)
	local lastSync = 0
	-- 내가 가진 기술 (특성 · 종족 기술 포함) — 이름으로 찾는다 (순위마다 주문 번호가 달라서)
	local function MyKnown()
		local _, cls = UnitClass("player")
		local ids = {}
		for _, e in ipairs(BYCLS[cls] or {}) do
			local has = false
			if IsPlayerSpell then local ok, v = pcall(IsPlayerSpell, e.id); has = ok and v == true end
			if not has and e.name and C_Spell and C_Spell.GetSpellInfo then
				local ok, info = pcall(C_Spell.GetSpellInfo, e.name)
				has = ok and type(info) == "table" and info.spellID ~= nil
			end
			if has then ids[#ids + 1] = e.id end
		end
		return ids
	end
	function M:CDSync()
		if InCombatLockdown() or not myKey then return end
		local now = GetTime()
		if now - lastSync < 5 then return end
		lastSync = now
		if not built then Build() end
		local ids = MyKnown()
		known[myKey] = known[myKey] or {}
		for _, id in ipairs(ids) do known[myKey][id] = true end
		if #ids > 0 then told[myKey] = true end
		Send("k:" .. table.concat(ids, ","))
		if not state[myKey] then return end
		for id in pairs(state[myKey]) do
			local e = BYID[id]
			if e and Active(myKey, e, now) then SendState(e) end
		end
	end

	-- 테스트 모드 예시
	local PARTY_DEMO = { { [6552] = 7, [871] = 0 }, { [642] = 214, [633] = 2400 }, { [10060] = 95, [15487] = 0 }, { [2139] = 18 } }
	local RAID_DEMO = { [1] = { [871] = 1500 }, [4] = { [6552] = 6 }, [16] = { [642] = 180, [1022] = 240 }, [19] = { [20484] = 1700 },
		[20] = { [740] = 200 }, [24] = { [2139] = 20 }, [34] = { [1766] = 5, [5277] = 150 }, [35] = { [1856] = 260 } }
	local function Demo(f, key, spec)
		if not (f.cdDemoCls and spec) then return end
		f.cdFake, f.cdFakeCls = key, f.cdDemoCls
		state[key], known[key] = {}, {}
		local now = GetTime()
		for id, rem in pairs(spec) do
			local e = BYID[id]
			if e then
				known[key][id] = true
				if rem > 0 then state[key][id] = { start = now - (e.cd - rem), dur = e.cd, src = "demo" } end
			end
		end
		ver[key] = (ver[key] or 0) + 1
		M:CDPaint(f, true)
	end
	function M:CDDemoAll()
		local pv = self.preview
		if not pv then return end
		Build()
		for i, f in ipairs(pv.party.members or {}) do Demo(f, "demo:p" .. i, PARTY_DEMO[i]) end
		for i, f in ipairs(pv.raid.cells or {}) do Demo(f, "demo:r" .. i, RAID_DEMO[i]) end
	end

	-- 공대장 도구(RaidLead)의 "공대 쿨" 창: 공대원마다 가진 기술 · 대기 시간
	--  가진 기술 = FOA 가 알려 준 목록(정확) · 아니면 직업 기본 기술 + 한 번이라도 본 기술
	ns.CDOverview = function()
		if not built then Build() end
		Roster()
		local out, now = {}, GetTime()
		local units = {}
		if IsInRaid() then
			for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
		else
			units[1] = "player"
			for i = 1, 4 do units[#units + 1] = "party" .. i end
		end
		for _, u in ipairs(units) do
			local key = UnitExists(u) and Key(u)
			if key then
				local cls = clsOf[key]
				local okN, n = pcall(UnitName, u)
				n = okN and not issecret(n) and n or nil
				if cls and n then
					local k = known[key]
					local list = {}
					for _, e in ipairs(BYCLS[cls] or {}) do
						local st = Active(key, e, now)
						local has = (k and k[e.id]) or (not told[key] and e.base)
						if st or has then list[#list + 1] = { e = e, st = st, src = st and st.src or nil } end
					end
					out[#out + 1] = { key = key, unit = u, name = n, class = cls, told = told[key] or key == myKey, list = list }
				end
			end
		end
		return out, CAT_LABEL, CAT_COL, SRC_LABEL
	end
	ns.CDSpellIcon = SpellIcon

	function M:CDInit()
		Build()
		myKey = PlainGUID("player")
		if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
		local ev = CreateFrame("Frame")
		for _, n in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED",
			"UNIT_AURA", "PLAYER_REGEN_ENABLED", "ENCOUNTER_END" }) do
			pcall(ev.RegisterEvent, ev, n)
		end
		local queued, lastAsk, lastN = false, 0, 0
		ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
			if Ink.db.groupCD == false then return end
			if event == "UNIT_SPELLCAST_SUCCEEDED" then
				if issecret(a1) or type(a1) ~= "string" then return end
				local c = a1:byte(1)
				if c == 112 or c == 114 then OnCast(a1, a3, a2) end -- p(layer · party · pet) · r(aid)
			elseif event == "UNIT_AURA" then
				-- 파티 · 공격대 칸 사람만 (나 · 이름표 · 대상은 빼고)
				if issecret(a1) or type(a1) ~= "string" then return end
				local c = a1:byte(1)
				if (c == 112 or c == 114) and a1:byte(2) == 97 and not a1:find("pet", 1, true) then OnAura(a1, a2) end
			elseif event == "PLAYER_REGEN_ENABLED" or event == "ENCOUNTER_END" then
				if event == "PLAYER_REGEN_ENABLED" then C_Timer.After(0.5, function() pcall(ScanGroupAuras) end) end
				lockUntil = 0
				if next(pending) then Retry() end
			elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
				OnInterrupted(a1, a4)
			elseif event == "CHAT_MSG_ADDON" then
				if not issecret(a1) and a1 == PREFIX then OnComm(a2, a4) end
			elseif not queued then
				queued = true
				if event == "PLAYER_ENTERING_WORLD" then lockUntil = 0; lastFail = nil end
				C_Timer.After(1.5, function()
					queued = false
					Roster()
					M:CDRefreshAll()
					local n = GetNumGroupMembers and GetNumGroupMembers() or 0
					if n > 1 then
						M:CDSync()
						local now = GetTime()
						if n > lastN and now - lastAsk > 30 then lastAsk = now; Send("q") end
					end
					lastN = n
				end)
			end
		end)
		if Ink.ProfFrame then Ink.ProfFrame(ev, "파티 · 차단 쿨") end
		Roster()
	end
end

-- 전투 준비 확인: 파티 칸 + 공격대 칸 (공격대는 40칸이라 차례 간격을 짧게)
--  끝날 때까지 답하지 않은 사람은 "준비 안 됨"으로 바꾼 뒤 3초 뒤에 사라진다
function M:ReadyCheckFrames()
	local list = {}
	for _, f in ipairs(self.party or {}) do if f:IsVisible() then list[#list + 1] = f end end
	for _, f in ipairs(self.raidButtons or {}) do
		if f:IsVisible() then
			f.unit = f:GetAttribute("unit") or f.unit
			list[#list + 1] = f
		end
	end
	return list
end

function M:ReadyCheck(event, unit)
	local fx = ns.FX
	if not fx then return end
	local list = self:ReadyCheckFrames()
	if event == "READY_CHECK" then
		local step = #list > 5 and 0.015 or 0.07
		for i, f in ipairs(list) do
			if f.unit then fx.MemberReady(f, GetReadyCheckStatus(f.unit) or "waiting", (i - 1) * step) end
		end
	elseif event == "READY_CHECK_CONFIRM" then
		for _, f in ipairs(list) do
			if f.unit and (f.unit == unit or (unit and plain(UnitIsUnit(f.unit, unit)))) then fx.MemberReady(f, GetReadyCheckStatus(f.unit) or "waiting") end
		end
	elseif event == "READY_CHECK_FINISHED" then
		local function done(f)
			local rc = f.fxReady
			if rc and rc:IsShown() and rc.status == "waiting" then fx.MemberReady(f, "notready") end
			fx.MemberReadyEnd(f, 3)
		end
		for _, f in ipairs(self.party or {}) do done(f) end
		for _, f in ipairs(self.raidButtons or {}) do done(f) end
	end
end

-------------------------------------------------------------------------------
function M:Init()
	-- 파티 / 레이드를 따로 만든다 (한쪽에서 오류가 나도 다른 쪽은 살아 있게)
	if Ink.db.party then
		local ok, err = pcall(self.BuildParty, self)
		if not ok then Ink:LogError("BuildParty: " .. tostring(err)); print("|cffFF6B5EFOA|r 파티 프레임: " .. tostring(err)) end
		for _, n in ipairs({ "PartyFrame", "CompactPartyFrame" }) do Ink:Disable(n) end
	end
	if Ink.db.raid then
		local ok, err = pcall(self.BuildRaid, self)
		if not ok then Ink:LogError("BuildRaid: " .. tostring(err)); print("|cffFF6B5EFOA|r 레이드 프레임: " .. tostring(err)) end
		for _, n in ipairs({ "CompactRaidFrameContainer", "CompactRaidFrameManager" }) do Ink:Disable(n) end
	end
	if not (self.party or self.raid) then return end
	do
		local ok, err = pcall(self.CDInit, self)
		if not ok then Ink:LogError("Group.CDInit: " .. tostring(err)) end
	end

	local e = CreateFrame("Frame")
	for _, ev in ipairs({
		"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_AURA",
		"UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_FLAGS", "UNIT_IN_RANGE_UPDATE",
		"GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "INSPECT_READY", "PLAYER_REGEN_ENABLED", "PARTY_LEADER_CHANGED",
		"UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED",
		"READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "PLAYER_TARGET_CHANGED", "RAID_TARGET_UPDATE",
	}) do
		pcall(e.RegisterEvent, e, ev)
	end
	e:SetScript("OnEvent", function(_, event, arg)
		if event == "INSPECT_READY" then
			M:OnInspectReady(arg)
			return
		elseif event:find("^READY_CHECK") then
			M:ReadyCheck(event, arg)
			return
		elseif event == "RAID_TARGET_UPDATE" then
			for _, f in ipairs(M.party or {}) do UpdateRaidIcon(f) end
			for _, f in ipairs(M.raidButtons or {}) do UpdateRaidIcon(f) end
			return
		elseif event == "PLAYER_TARGET_CHANGED" then
			for _, f in ipairs(M.party or {}) do UpdateTargetMark(f) end
			for _, f in ipairs(M.raidButtons or {}) do UpdateTargetMark(f) end
			return
		elseif event == "PARTY_LEADER_CHANGED" then
			for _, f in ipairs(M.party or {}) do if f.crown and f:IsShown() then PlaceCrown(f.crown, f.name, 96, IsLeader(f.unit), 1) end end
			for _, f in ipairs(M.raidButtons or {}) do if f:IsShown() then CornerCrown(f, IsLeader(f.unit)) end end
			if M.OnLeaderChanged then pcall(M.OnLeaderChanged, M) end
			return
		elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" or event == "PLAYER_REGEN_ENABLED" then
			if event == "GROUP_ROSTER_UPDATE" then
				-- 자리가 바뀐 파티원은 잔상 · 사망 표시를 새로 시작
				for _, f in ipairs(M.party or {}) do
					f.fxWasDead = nil
					f.dirty = true
					if ns.FX and UnitExists(f.unit) then ns.FX.TrailSnap(f.hp, f.unit) end
				end
				-- 칸을 실제로 켜는 건 보안 관리자(0.2초 주기)라 이 이벤트보다 늦다 → 조금 뒤에 다시 채운다
				M:QueueRefresh()
			end
			for _, f in ipairs(M.party or {}) do if f:IsShown() then M:UpdateParty(f) end end
			for _, f in ipairs(M.raidButtons or {}) do if f:IsShown() then M:UpdateRaid(f) end end
			M:RunInspect()
			return
		end
		if not arg then return end
		for _, f in ipairs(M.party or {}) do
			if f.unit == arg and f:IsShown() then
				if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then M:UpdatePartyHealth(f)
				elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" then ns.UpdateHealPredict(f.pred, f.unit)
				elseif event == "UNIT_AURA" then
					if f.auraBox then M:UpdatePartyHealth(f) else M:UpdatePartyAuras(f) end
				elseif event:find("POWER") then M:UpdatePartyPower(f)
				elseif event == "UNIT_IN_RANGE_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE" then M:UpdatePartyRange(f)
				else M:UpdateParty(f) end
			end
		end
		if not event:find("POWER") then
			for _, f in ipairs(M.raidButtons or {}) do
				if f.unit == arg and f:IsShown() then M:UpdateRaid(f) end
			end
		end
	end)
	Ink.ProfFrame(e, "파티 · 공격대")

	-- 사거리는 이벤트가 드물어서 주기적으로 갱신
	--  보이는데 아직 못 채운 칸(파티가 막 꾸려짐)은 여기서 통째로 채운다 (OnShow 를 놓쳐도 0.5초 안에)
	local t = 0
	e:SetScript("OnUpdate", function(_, el)
		t = t + el
		if t < 0.5 then return end
		t = 0
		for _, f in ipairs(M.party or {}) do
			if f:IsVisible() then
				if f.dirty then M:UpdateParty(f) else M:UpdatePartyRange(f) end
			end
		end
	end)
end

function M:Refresh()
	for _, f in ipairs(self.party or {}) do if f:IsShown() then self:UpdateParty(f) end end
	for _, f in ipairs(self.raidButtons or {}) do if f:IsShown() then self:UpdateRaid(f) end end
end

-- 파티 구성이 바뀐 뒤 0.3초 · 1.2초에 한 번 더 채우고, 전투 중이면 2초 뒤 상태를 점검한다
function M:QueueRefresh()
	if self.refreshQueued then return end
	self.refreshQueued = true
	C_Timer.After(0.3, function()
		M.refreshQueued = nil
		M:Refresh()
	end)
	C_Timer.After(1.2, function() M:Refresh() end)
	if InCombatLockdown() then
		C_Timer.After(2, function() pcall(M.DiagParty, M) end)
	end
end

-- 진단: 전투 중 파티가 바뀐 뒤에도 있는 파티원의 칸이 안 보이면 그때 상태를 남긴다
--  (InkUIDB.partyDiag · 최근 8건. 다시 생기면 이 기록으로 어디서 막혔는지 바로 안다)
local function B(v) return v and "1" or "0" end
function M:DiagParty()
	if not (self.party and self.partyHolder) then return end
	local bad = false
	for _, f in ipairs(self.party) do
		if UnitExists(f.unit) and not f:IsVisible() then bad = true end
	end
	if not bad then return end
	local h = self.partyHolder
	local drv = SecureCmdOptionParse and SecureCmdOptionParse(PARTY_VIS) or "?"
	local grp = SecureCmdOptionParse and SecureCmdOptionParse("[group:raid] raid; [group:party] party; solo") or "?"
	local parts = {
		date("%m-%d %H:%M:%S"), Ink.version or "?", (GetRealZoneText and GetRealZoneText() or ""),
		"combat=" .. B(InCombatLockdown()), "drv=" .. tostring(drv), "grp=" .. tostring(grp),
		"in=" .. B(IsInGroup()) .. B(IsInRaid()) .. tostring(GetNumGroupMembers and GetNumGroupMembers() or "?"),
		"H=" .. B(h:IsShown()) .. B(h:IsVisible()) .. "p" .. tostring(h:GetNumPoints()) .. "a" .. tostring(plain(h:GetAlpha()) or "s"),
	}
	for i, f in ipairs(self.party) do
		local nm = plain(f.name:GetText())
		parts[#parts + 1] = i .. ":" .. B(UnitExists(f.unit)) .. B(f:IsShown()) .. B(f:IsVisible())
			.. "h" .. B(f:GetAttribute("statehidden")) .. "n" .. ((nm and nm ~= "") and "1" or (nm == nil and "s" or "0"))
	end
	Ink.db.partyDiag = Ink.db.partyDiag or {}
	local L = Ink.db.partyDiag
	table.insert(L, 1, table.concat(parts, " | "))
	while #L > 8 do table.remove(L) end
end
