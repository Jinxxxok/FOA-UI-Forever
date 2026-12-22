-- FOA UI · 기어스코어 (GearScore)
--  포에버에서 많이 쓰는 기어스코어(GearScore Forever · TacoTip 등)와 같은 GearScoreLite 공식:
--   아이템 점수 = (아이템 레벨 - A) / B × 부위 가중치 × 1.8618 × 등급 배율 (A · B 는 등급별, 템렙 120 이하 표)
--   양손 무기는 가중치 2 · 양손을 두 개 들면 반씩 · 사냥꾼은 원거리 ×5.3224, 근접 ×0.3164
--   마법부여할 수 있는 부위가 비어 있으면 그 부위 점수를 2×가중치 % 깎는다 (GearScoreLite 그대로)
--   색: 200점마다 회색 → 흰색 → 초록 → 파랑 → 보라 → 주황, 2000 넘으면 분홍
--  보이는 곳: 캐릭터 창(모델 아래 "기어스코어 815 · 평균 템렙 66") · 플레이어에 마우스를 올린 툴팁
--  다른 사람은 전투 밖에서 살펴보기(inspect)로 장비를 읽는다 (가까이 있어야 하고, 상대 진영은 게임이 막는다)
--  FOA 공대 도구 · 파티 창의 살펴보기와 겹치지 않게 기다리고, 내가 직접 연 살펴보기 창은 건드리지 않는다

local _, ns = ...
local Ink = ns.Ink
local M = Ink:Module("GearScore")
local F, C = Ink.font, Ink.c
local plain = Ink.plain

local TYPES = {
	INVTYPE_RELIC = 0.3164, INVTYPE_TRINKET = 0.5625, INVTYPE_2HWEAPON = 2.0, INVTYPE_WEAPONMAINHAND = 1.0,
	INVTYPE_WEAPONOFFHAND = 1.0, INVTYPE_RANGED = 0.3164, INVTYPE_THROWN = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164,
	INVTYPE_SHIELD = 1.0, INVTYPE_WEAPON = 1.0, INVTYPE_HOLDABLE = 1.0, INVTYPE_HEAD = 1.0, INVTYPE_NECK = 0.5625,
	INVTYPE_SHOULDER = 0.75, INVTYPE_CHEST = 1.0, INVTYPE_ROBE = 1.0, INVTYPE_WAIST = 0.75, INVTYPE_LEGS = 1.0,
	INVTYPE_FEET = 0.75, INVTYPE_WRIST = 0.5625, INVTYPE_HAND = 0.75, INVTYPE_FINGER = 0.5625, INVTYPE_CLOAK = 0.5625,
	INVTYPE_BODY = 0,
}
local ENCHANTABLE = {
	INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_RANGED = true,
	INVTYPE_SHIELD = true, INVTYPE_WEAPON = true, INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_CHEST = true,
	INVTYPE_ROBE = true, INVTYPE_LEGS = true, INVTYPE_FEET = true, INVTYPE_WRIST = true, INVTYPE_HAND = true, INVTYPE_CLOAK = true,
}
local FORMULA = {
	A = { [4] = { 91.45, 0.65 }, [3] = { 81.375, 0.8125 }, [2] = { 73.0, 1.0 } },
	B = { [4] = { 26.0, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8.0, 2.0 }, [1] = { 0.0, 2.25 } },
}
local SCALE = 1.8618

local function ItemInfo(link)
	local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	local ok, _, _, rarity, ilvl, _, _, _, _, equipLoc = pcall(get, link)
	if not ok or not rarity then return end
	-- 실제 템렙(강화 · 단계 반영)이 있으면 그것
	local dl = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
	if dl then
		local ok2, v = pcall(dl, link)
		if ok2 and type(v) == "number" and v > 0 then ilvl = v end
	end
	return rarity, ilvl, equipLoc
end

local function Enchanted(link)
	-- 아이템 링크 item:번호:마법부여:... 의 두 번째 칸
	local e = type(link) == "string" and link:match("item:%-?%d+:(%-?%d*)")
	return e ~= nil and e ~= "" and e ~= "0"
end

-- 아이템 하나: 점수, 템렙 (정보가 아직 없으면 nil)
function M.ItemScore(link)
	if not link then return 0, 0 end
	local rarity, ilvl, loc = ItemInfo(link)
	if not rarity then return nil end
	local q = 1
	if rarity == 5 then q, rarity = 1.3, 4
	elseif rarity == 1 or rarity == 0 then q, rarity = 0.005, 2 end
	if rarity == 7 then rarity, ilvl = 3, 187.05 end
	local mod = TYPES[loc]
	if not mod or not ilvl then return 0, ilvl or 0 end
	local tbl = ilvl > 120 and FORMULA.A or FORMULA.B
	local f = tbl[rarity]
	if not f or rarity < 2 or rarity > 4 then return 0, ilvl end
	local gs = math.floor((ilvl - f[1]) / f[2] * mod * SCALE * q)
	if gs < 0 then gs = 0 end
	if ENCHANTABLE[loc] and not Enchanted(link) then
		gs = math.floor(gs * (1 + (math.floor(-2 * mod * 100) / 100) / 100))
	end
	if ilvl == 187.05 then ilvl = 0 end
	return gs, ilvl
end

-- 한 사람: 기어스코어, 평균 템렙, 다 읽었는지
function M.UnitScore(unit)
	local _, class = UnitClass(unit)
	class = plain(class)
	local function Link(slot)
		local ok, l = pcall(GetInventoryItemLink, unit, slot)
		l = ok and plain(l) or nil
		return l
	end
	local total, count, lvls, complete = 0, 0, 0, true
	local titan = 1
	local mh, oh = Link(16), Link(17)
	if mh and oh then
		local _, _, loc = ItemInfo(mh)
		if loc == "INVTYPE_2HWEAPON" then titan = 0.5 end
	end
	if oh then
		local _, _, loc = ItemInfo(oh)
		if loc == "INVTYPE_2HWEAPON" then titan = 0.5 end
		local s, l = M.ItemScore(oh)
		if s == nil then complete = false
		else
			if class == "HUNTER" then s = s * 0.3164 end
			total, count, lvls = total + s * titan, count + 1, lvls + (l or 0)
		end
	end
	for slot = 1, 18 do
		if slot ~= 4 and slot ~= 17 then
			local link = Link(slot)
			if link then
				local s, l = M.ItemScore(link)
				if s == nil then
					complete = false
				else
					if slot == 16 and class == "HUNTER" then s = s * 0.3164 end
					if slot == 18 and class == "HUNTER" then s = s * 5.3224 end
					if slot == 16 then s = s * titan end
					total, count, lvls = total + s, count + 1, lvls + (l or 0)
				end
			end
		end
	end
	if count == 0 then return nil end
	return math.floor(total), math.floor(lvls / count), complete
end

-- 색: 200점마다 한 칸
local COLORS = {
	{ 200, { 0.62, 0.62, 0.62 } }, { 400, { 1, 1, 1 } }, { 600, { 0.12, 1, 0 } }, { 800, { 0, 0.44, 0.87 } },
	{ 1000, { 0.64, 0.21, 0.93 } }, { 2000, { 1, 0.5, 0 } }, { math.huge, { 1, 0.42, 0.75 } },
}
function M.Color(gs)
	for _, c in ipairs(COLORS) do if gs < c[1] then return c[2] end end
	return COLORS[#COLORS][2]
end
local function Hex(c) return string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

-------------------------------------------------------------------------------
-- 다른 사람: 살펴보기 결과 기억 (GUID → 점수 · 템렙 · 시각)
-------------------------------------------------------------------------------
local cache = {}
local TTL = 15 * 60
M.cache = cache

local function GuidOf(unit)
	local ok, g = pcall(UnitGUID, unit)
	return ok and plain(g) or nil
end

function M:Store(guid, unit)
	local gs, il, complete = M.UnitScore(unit)
	if not gs then return end
	cache[guid] = { gs = gs, il = il, t = GetTime(), partial = not complete or nil }
	if not complete then
		-- 아이템 정보가 늦게 오면 잠깐 뒤 한 번 더
		C_Timer.After(1.5, function()
			if GuidOf(unit) == guid then
				local g2, i2, c2 = M.UnitScore(unit)
				if g2 then cache[guid] = { gs = g2, il = i2, t = GetTime(), partial = not c2 or nil } end
				M:RefreshTip(guid)
			end
		end)
	end
	M:RefreshTip(guid)
end

function M:RefreshTip(guid)
	if not (GameTooltip and GameTooltip:IsShown() and GameTooltip.GetUnit) then return end
	local ok, _, unit = pcall(GameTooltip.GetUnit, GameTooltip)
	if not (ok and unit) then return end
	if GuidOf(unit) == guid and not InCombatLockdown() then pcall(GameTooltip.SetUnit, GameTooltip, unit) end
end

local function OthersBusy()
	return (ns.LeadInspectBusy and ns.LeadInspectBusy()) or (ns.GroupInspectBusy and ns.GroupInspectBusy())
end

function M:TryInspect(unit)
	if InCombatLockdown() or self.inspecting then return end
	if InspectFrame and InspectFrame:IsShown() then return end
	if OthersBusy() then return end
	if GetTime() - (self.lastInspect or 0) < 1.5 then return end
	if not (CanInspect and CanInspect(unit)) then return end
	if CheckInteractDistance then
		local ok, near = pcall(CheckInteractDistance, unit, 1)
		if ok and plain(near) == false then return end
	end
	local guid = GuidOf(unit)
	if not guid then return end
	self.inspecting, self.inspUnit, self.lastInspect = guid, unit, GetTime()
	NotifyInspect(unit)
	C_Timer.After(3, function() if M.inspecting == guid then M.inspecting = nil end end)
end

-- 누가 살펴봤든(FOA 다른 도구 · 내가 연 창) 결과가 오면 점수를 기억해 둔다
ns.GSInspectBusy = function() return M.inspecting ~= nil end

function M:OnInspectReady(guid)
	guid = plain(guid)
	if not guid then return end
	local unit
	if self.inspecting == guid and self.inspUnit and GuidOf(self.inspUnit) == guid then unit = self.inspUnit end
	if not unit then
		for _, u in ipairs({ "mouseover", "target", "focus" }) do if GuidOf(u) == guid then unit = u break end end
	end
	if not unit then
		local n = GetNumGroupMembers and GetNumGroupMembers() or 0
		local pre = IsInRaid() and "raid" or "party"
		for i = 1, n do if GuidOf(pre .. i) == guid then unit = pre .. i break end end
	end
	if self.inspecting == guid then self.inspecting = nil end
	if unit then self:Store(guid, unit) end
end

-------------------------------------------------------------------------------
-- 툴팁
-------------------------------------------------------------------------------
local function Line(tt, gs, il, partial)
	local c = M.Color(gs)
	tt:AddDoubleLine("|cff8A93A3기어스코어|r |c" .. Hex(c) .. gs .. (partial and "+" or "") .. "|r",
		il and il > 0 and ("|cff8A93A3평균 템렙|r " .. il) or "", 1, 1, 1, 1, 1, 1)
end

function M:OnUnitTip(tt)
	if Ink.db.gearScore == false or tt ~= GameTooltip then return end
	local ok, _, unit = pcall(tt.GetUnit, tt)
	if not (ok and unit) then return end
	local okP, isP = pcall(UnitIsPlayer, unit)
	if not (okP and plain(isP)) then return end
	if plain(UnitIsUnit(unit, "player")) then
		local gs, il = M.UnitScore("player")
		if gs then Line(tt, gs, il) ; tt:Show() end
		return
	end
	local guid = GuidOf(unit)
	if not guid then return end
	local c = cache[guid]
	if c then
		Line(tt, c.gs, c.il, c.partial)
		tt:Show()
		if GetTime() - c.t < TTL then return end
	end
	if not c and not InCombatLockdown() and CanInspect and plain(CanInspect(unit)) then
		tt:AddLine("|cff8A93A3기어스코어 살펴보는 중…|r")
		tt:Show()
	end
	self:TryInspect(unit)
end

-------------------------------------------------------------------------------
-- 캐릭터 창
-------------------------------------------------------------------------------
function M:BuildBadge()
	if self.badge or not CharacterFrame then return end
	local host = CharacterModelScene or CharacterFrameInset or CharacterFrame
	local b = CreateFrame("Frame", nil, host)
	b:SetSize(200, 40)
	b:SetPoint("BOTTOM", host, "BOTTOM", 0, 14)
	b:SetFrameLevel((host:GetFrameLevel() or 1) + 20)
	b.lbl = Ink:Text(b, F.semi, 10, C.muted, "CENTER")
	b.lbl:SetPoint("TOP", 0, 0)
	b.lbl:SetText("기어스코어")
	b.val = Ink:Text(b, F.num or F.bold, 20, C.text, "CENTER")
	b.val:SetPoint("TOP", b.lbl, "BOTTOM", 0, -1)
	b.sub = Ink:Text(b, F.sans, 10, C.muted, "CENTER")
	b.sub:SetPoint("TOP", b.val, "BOTTOM", 0, -1)
	b:EnableMouse(true)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("기어스코어 (GearScore)", 1, 0.82, 0.32)
		GameTooltip:AddLine("포에버 기어스코어 애드온들과 같은 GearScoreLite 공식", 0.8, 0.8, 0.8, true)
		GameTooltip:AddLine("템렙 · 등급 · 부위로 계산 · 마법부여가 빠진 부위는 조금 깎여요", 0.6, 0.6, 0.6, true)
		GameTooltip:AddLine("200점마다 색이 바뀌어요 (회 · 흰 · 초록 · 파랑 · 보라 · 주황)", 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	self.badge = b
end

function M:UpdateBadge()
	if Ink.db.gearScore == false then if self.badge then self.badge:Hide() end return end
	if not (CharacterFrame and CharacterFrame:IsShown()) then return end
	self:BuildBadge()
	local b = self.badge
	if not b then return end
	local gs, il, complete = M.UnitScore("player")
	if not gs then b:Hide() return end
	local c = M.Color(gs)
	b.val:SetText(gs)
	b.val:SetTextColor(c[1], c[2], c[3])
	b.sub:SetText("평균 템렙 " .. (il or 0))
	b:Show()
	if not complete and not self.badgeRetry then
		self.badgeRetry = true
		C_Timer.After(1, function() M.badgeRetry = nil; M:UpdateBadge() end)
	end
end

function M:Init()
	if TooltipDataProcessor and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt) pcall(M.OnUnitTip, M, tt) end)
	end
	local e = CreateFrame("Frame")
	for _, ev in ipairs({ "INSPECT_READY", "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED", "PLAYER_ENTERING_WORLD" }) do
		pcall(e.RegisterEvent, e, ev)
	end
	local q
	e:SetScript("OnEvent", function(_, ev, a1)
		if ev == "INSPECT_READY" then
			pcall(M.OnInspectReady, M, a1)
		elseif not q then
			q = true
			C_Timer.After(0.3, function() q = nil; pcall(M.UpdateBadge, M) end)
		end
	end)
	if CharacterFrame then CharacterFrame:HookScript("OnShow", function() pcall(M.UpdateBadge, M) end) end
end
