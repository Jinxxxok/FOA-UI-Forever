-- FOA UI · PvP 계급 진행 (0.71.0 · 시안 C "원형 게이지")
--  캐릭터 창 PvP 탭(PVPRankFrame)을 열면 그 오른쪽에 붙는 판
--   · 왼쪽 링: 안쪽 = 이번 계급 진행 (920 / 1,800) · 바깥 = 시즌 전체 (9,320 / 24,750) · 흰 눈금 = 이번 주 최대 계급
--     가운데 = 지금 계급 휘장 · 칭호
--   · 오른쪽: 다음 계급까지 점수 · 전장 승리 몇 판 · 다음 3계급 보상 카드 (이번 주 상한 밖이면 몇 주 뒤)
--   · 아래: 전체 14계급 휘장 한 줄 (얻음 · 이번 주 갈 수 있음 · 상한 밖) · 마우스를 올리면 칭호 · 누적 점수 · 보상
--  자료: 포에버 캐릭터 창과 같은 곳 (Blizzard_UIPanels_Game/Camelot/PVPRankFrame.lua)
--   C_MajorFactions 세력 2800 = 등급 점수 · renownLevel = 계급 · currentWeekProgressiveMaxLevel = 이번 주 최대 계급
--   GetTotalReputationForRenownLevel = 그 계급까지 누적 · GetRenownRewardsForLevel = 계급 보상 (아이콘 · 설명)
--   칭호 = 게임 문자열 PVP_RANK_<n>_<진영> · 휘장 = 아틀라스 UI-Character-Info-Honor-Icon-<계급>
--  게임에서 못 읽으면 블리자드 공지 · 포에버 클라이언트 표 값으로 (계급 점수 750 … 3,000 · 합계 24,750)
--  전장 승리 100점 · 패배 25점으로 "몇 판" 계산 · 주차 상한 표는 데이터마이닝 값이라 "몇 주 뒤"는 어림

local _, ns = ...
local Ink = ns.Ink
local M = Ink:Module("PvPRank")
local F, C = Ink.font, Ink.c

local FACTION_ID = 2800
local COST = { 750, 900, 1050, 1200, 1350, 1500, 1650, 1800, 1950, 2100, 2350, 2500, 2650, 3000 }
local TITLE_A = { "정찰병", "파수병", "근위병", "정예근위병", "하급기사", "기사", "상급기사", "기사대장", "기사단장", "부사령관", "사령관", "작전사령관", "야전사령관", "최고사령관" }
local TITLE_H = { "척후병", "그런트", "수호병", "정예수호병", "하급투사", "투사", "혈투사", "용사", "백인대장", "부사령관", "사령관", "전투사령관", "장군", "대장군" }
local GETS = { "진영 휘장", "계급장 장신구", "진영 망토 · 유산 점수", "진영 목걸이", "전투 물약", "정예 휘장", "전투 깃발 · 유산 점수",
	"영웅 손목 · 허리 강화 인장", "영웅 발 강화 인장", "영웅 손 강화 인장 · 유산 점수", "검은 전투 탈것",
	"영웅 다리 · 어깨 강화 인장", "영웅 가슴 · 머리 강화 인장 · 유산 점수", "계급 무기 · 유산 점수" }
-- 주차별 최대 계급 (데이터마이닝 · Icy Veins) → 상한 밖 계급이 몇 주 뒤 열리는지 어림
local WEEK_CAP = { 3, 5, 6, 7, 8, 9, 11, 12, 13, 14 }
local MAXR = 14
local W, H = 560, 372
local RING = 196

local function fmt(n)
	n = math.floor((n or 0) + 0.5)
	local s = tostring(n)
	local k
	repeat s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
	return s
end

local function Horde() return UnitFactionGroup("player") == "Horde" end

local function Title(r)
	if not r or r <= 0 then return "계급 없음" end
	local ok, t = pcall(function()
		if not (Enum and Enum.PvPRanks and Enum.PvPRanks.Rank_1 and GetText) then return nil end
		local key = "PVP_RANK_" .. tostring(Enum.PvPRanks.Rank_1 + r - 1) .. "_" .. (Horde() and "0" or "1")
		return GetText(key, UnitSex("player"))
	end)
	if ok and type(t) == "string" and t ~= "" and not t:find("^PVP_RANK") then return t end
	return (Horde() and TITLE_H or TITLE_A)[r] or ("계급 " .. r)
end
local function OtherTitle(r) return (Horde() and TITLE_A or TITLE_H)[r] or "" end

local function AtlasInfo(a) return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(a) end
-- 휘장: 아틀라스 원래 비율 그대로 상자(bw × bh) 안에 맞춘다 (예전엔 상자 비율로 늘려서 위로 길쭉했다)
local function Insignia(tex, r, bw, bh)
	local a = r and r > 0 and ("UI-Character-Info-Honor-Icon-" .. r) or (Horde() and "UI-Character-Info-Honor-Icon-Horde" or "UI-Character-Info-Honor-Icon-Alliance")
	local info = AtlasInfo(a)
	if info then
		tex:SetAtlas(a)
		if bw and bh then
			local w, h = info.width or bw, info.height or bh
			if not (w and h and w > 0 and h > 0) then w, h = bw, bh end
			local k = math.min(bw / w, bh / h)
			tex:SetSize(w * k, h * k)
		end
		return true
	end
	tex:SetTexture(nil)
	return false
end
-- 캐릭터 창 오른쪽 세로 탭 줄(캐릭터 · 평판 · PvP … · FOA BIS)을 가리지 않게 그 바깥에 붙인다
local function Offset()
	local cf = CharacterFrame
	local r = cf and cf.GetRight and cf:GetRight()
	if type(r) ~= "number" then return 10 end
	local maxR = r
	local function take(fr)
		if type(fr) == "table" and fr.IsShown and fr:IsShown() and fr.GetRight then
			local x = fr:GetRight()
			if type(x) == "number" and x > maxR and x < r + 200 then maxR = x end
		end
	end
	local mt = cf.ModeTabs
	if mt then
		take(mt)
		if type(mt) == "table" and type(mt.Tabs) == "table" then for _, t in ipairs(mt.Tabs) do take(t) end end
	end
	take(_G.FOABisTab)
	return math.floor(maxR - r + 12 + 0.5)
end

-- 계급 자료: 게임 값 (없으면 표 값)
local cumCache = {}
local function Total(level)
	if level <= 0 then return 0 end
	local v = cumCache[level]
	if v then return v end
	local ok, t = pcall(C_MajorFactions and C_MajorFactions.GetTotalReputationForRenownLevel or error, FACTION_ID, level)
	if ok and type(t) == "number" and t > 0 then v = t
	else v = 0; for i = 1, math.min(level, MAXR) do v = v + COST[i] end end
	cumCache[level] = v
	return v
end
local function Rewards(level)
	local ok, list = pcall(C_MajorFactions and C_MajorFactions.GetRenownRewardsForLevel or error, FACTION_ID, level)
	if ok and type(list) == "table" then return list end
	return {}
end
local function Read()
	local info
	if C_MajorFactions and C_MajorFactions.GetMajorFactionProgressionInfo then
		local ok, v = pcall(C_MajorFactions.GetMajorFactionProgressionInfo, FACTION_ID)
		if ok and type(v) == "table" then info = v end
	end
	local d = { ok = info ~= nil }
	d.rank = info and info.renownLevel or 0
	d.inRank = info and info.renownReputationEarned or 0
	d.cost = (info and info.renownLevelThreshold and info.renownLevelThreshold > 0) and info.renownLevelThreshold or (COST[d.rank + 1] or 0)
	d.cap = info and info.currentWeekProgressiveMaxLevel or 0
	d.max = (info and info.maxLevel and info.maxLevel > 0) and info.maxLevel or MAXR
	if d.cap <= 0 then d.cap = d.max end
	d.total = Total(d.max)
	d.mine = Total(d.rank) + d.inRank
	d.need = d.rank < d.max and math.max(0, d.cost - d.inRank) or 0
	return d
end
local function WeeksUntil(r, cap)
	local function wk(x) for i, c in ipairs(WEEK_CAP) do if c >= x then return i end end return #WEEK_CAP end
	return math.max(1, wk(r) - wk(cap))
end

-------------------------------------------------------------------------------
-- 판
-------------------------------------------------------------------------------
local function Panel(f)
	f.bg = Ink:Round(f, "BACKGROUND", false, false, -8)
	f.bg:SetAllPoints()
	f.bg:SetVertexColor(0.035, 0.04, 0.052, 0.96)
	f.bd = Ink:Round(f, "BORDER", false, true, -8)
	f.bd:SetAllPoints()
	f.bd:SetVertexColor(1, 1, 1, 0.08)
	f.accent = f:CreateTexture(nil, "ARTWORK")
	f.accent:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.95)
	f.accent:SetSize(26, 2)
	f.accent:SetPoint("TOPLEFT", 16, -1)
end

-- 링: 가는 막대를 원 둘레에 돌려 놓는다 (θ = 12시부터 시계 방향)
local function Spokes(parent, n, r, w, h, layer)
	local t = {}
	for i = 1, n do
		local s = parent:CreateTexture(nil, layer or "ARTWORK")
		s:SetColorTexture(1, 1, 1, 1)
		s:SetSize(w, h)
		local th = (i - 0.5) / n * 2 * math.pi
		s:SetPoint("CENTER", parent, "CENTER", r * math.sin(th), r * math.cos(th))
		s:SetRotation(-th)
		s.frac = (i - 0.5) / n
		t[i] = s
	end
	return t
end
local function Tick(parent, r, w, h, layer, sub)
	local s = parent:CreateTexture(nil, layer or "OVERLAY", nil, sub)
	s:SetColorTexture(1, 1, 1, 1)
	s:SetSize(w, h)
	s.Place = function(self, frac)
		local th = frac * 2 * math.pi
		self:ClearAllPoints()
		self:SetPoint("CENTER", parent, "CENTER", r * math.sin(th), r * math.cos(th))
		self:SetRotation(-th)
	end
	return s
end

function M:Build()
	if self.f then return self.f end
	local host = CharacterFrame
	local f = CreateFrame("Frame", "FOAPvPRankPanel", host or UIParent)
	self.f = f
	f:SetSize(W, H)
	f:SetFrameStrata("HIGH")
	f:EnableMouse(true)
	f:Hide()
	Panel(f)
	f.foaResetPos = function(s) Ink:PanelPoint(s, "pvpRank", host, Offset(), 0) end
	if host then
		Ink:PanelPoint(f, "pvpRank", host, Offset(), 0)
		Ink:MakeDraggable(f, "pvpRank", host)
	end

	-- 링
	local ring = CreateFrame("Frame", nil, f)
	ring:SetSize(RING, RING)
	ring:SetPoint("TOPLEFT", 16, -18)
	f.ring = ring
	f.outer = Spokes(ring, 96, 94, 2, 6, "ARTWORK")
	f.inner = Spokes(ring, 64, 78, 4, 13, "ARTWORK")
	f.rankTicks = {}
	for i = 1, MAXR - 1 do
		local t = Tick(ring, 94, 3, 10, "OVERLAY", 1)
		t:SetColorTexture(0.035, 0.04, 0.052, 1)
		f.rankTicks[i] = t
	end
	f.capTick = Tick(ring, 94, 2, 14, "OVERLAY", 3)
	f.capTick:SetColorTexture(1, 1, 1, 0.9)
	f.badge = ring:CreateTexture(nil, "OVERLAY")
	f.badge:SetSize(58, 58)
	f.badge:SetPoint("CENTER", 0, 26)
	f.badgeNum = Ink:Text(ring, F.latinB, 22, C.gold, "CENTER")
	f.badgeNum:SetPoint("CENTER", 0, 26)
	f.title = Ink:Text(ring, F.bold, 15, C.text, "CENTER")
	f.title:SetPoint("TOP", f.badge, "BOTTOM", 0, -4)
	f.inRank = Ink:Text(ring, F.latinB, 12, C.gold, "CENTER")
	f.inRank:SetPoint("TOP", f.title, "BOTTOM", 0, -4)
	f.totalT = Ink:Text(ring, F.sans, 10, C.muted, "CENTER")
	f.totalT:SetPoint("TOP", f.inRank, "BOTTOM", 0, -3)
	ring:EnableMouse(true)
	ring:SetScript("OnEnter", function(s)
		local d = M.d
		if not d then return end
		GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
		GameTooltip:AddLine("PvP 계급 진행", 1, 1, 1)
		GameTooltip:AddLine(string.format("안쪽 링 = 이번 계급 %s / %s", fmt(d.inRank), fmt(d.cost)), C.soft[1], C.soft[2], C.soft[3])
		GameTooltip:AddLine(string.format("바깥 링 = 시즌 전체 %s / %s", fmt(d.mine), fmt(d.total)), C.soft[1], C.soft[2], C.soft[3])
		GameTooltip:AddLine(string.format("흰 눈금 = 이번 주 최대 %d계급 (%s점)", d.cap, fmt(Total(d.cap))), C.soft[1], C.soft[2], C.soft[3])
		GameTooltip:Show()
	end)
	ring:SetScript("OnLeave", function() GameTooltip:Hide() end)

	-- 오른쪽: 요약 + 다음 보상 3
	local x0 = 16 + RING + 20
	local rw = W - x0 - 16
	f.eyebrow = Ink:Text(f, F.semi, 10, C.gold, "LEFT")
	f.eyebrow:SetPoint("TOPLEFT", x0, -18)
	f.eyebrow:SetText("FOA · PvP 계급")
	f.head = Ink:Text(f, F.bold, 18, C.text, "LEFT")
	f.head:SetPoint("TOPLEFT", f.eyebrow, "BOTTOMLEFT", 0, -4)
	f.head:SetWidth(rw)
	f.sub = Ink:Text(f, F.sans, 11, C.soft, "LEFT")
	f.sub:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -4)
	f.sub:SetWidth(rw)
	f.cards = {}
	for i = 1, 3 do
		local c = CreateFrame("Frame", nil, f)
		c:SetSize(rw, 44)
		c:SetPoint("TOPLEFT", x0, -84 - (i - 1) * 50)
		c.bg = Ink:Round(c, "BACKGROUND", true, false)
		c.bg:SetAllPoints()
		c.bd = Ink:Round(c, "BORDER", true, true)
		c.bd:SetAllPoints()
		c.ib = Ink:Round(c, "ARTWORK", true, false)
		c.ib:SetSize(30, 30)
		c.ib:SetPoint("LEFT", 8, 0)
		c.ib:SetVertexColor(1, 1, 1, 0.06)
		c.icon = c:CreateTexture(nil, "OVERLAY")
		c.icon:SetSize(24, 24)
		c.icon:SetPoint("CENTER", c.ib, "CENTER")
		c.name = Ink:Text(c, F.semi, 12, C.text, "LEFT")
		c.name:SetPoint("TOPLEFT", c.ib, "TOPRIGHT", 10, -1)
		c.gets = Ink:Text(c, F.sans, 10, C.soft, "LEFT")
		c.gets:SetPoint("BOTTOMLEFT", c.ib, "BOTTOMRIGHT", 10, 1)
		c.gets:SetWidth(rw - 150)
		c.gets:SetWordWrap(false)
		c.left = Ink:Text(c, F.latinB, 13, C.gold, "RIGHT")
		c.left:SetPoint("TOPRIGHT", -10, -7)
		c.note = Ink:Text(c, F.sans, 10, C.muted, "RIGHT")
		c.note:SetPoint("BOTTOMRIGHT", -10, 7)
		c:EnableMouse(true)
		c:SetScript("OnEnter", function(s) if s.rank then M:RankTip(s, s.rank) end end)
		c:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.cards[i] = c
	end
	f.done = Ink:Text(f, F.sans, 11, C.soft, "LEFT")
	f.done:SetPoint("TOPLEFT", x0, -90)
	f.done:SetWidth(rw)

	-- 아래: 전체 14계급
	f.line = f:CreateTexture(nil, "ARTWORK")
	f.line:SetColorTexture(1, 1, 1, 0.08)
	f.line:SetHeight(1)
	f.line:SetPoint("TOPLEFT", 16, -232)
	f.line:SetPoint("TOPRIGHT", -16, -232)
	f.allT = Ink:Text(f, F.semi, 11, C.soft, "LEFT")
	f.allT:SetPoint("TOPLEFT", 16, -246)
	f.allT:SetText("전체 계급")
	f.legend = Ink:Text(f, F.sans, 10, C.muted, "LEFT")
	f.legend:SetPoint("LEFT", f.allT, "RIGHT", 10, 0)
	f.legend:SetText("금색 = 얻음 · 밝음 = 이번 주 갈 수 있음 · 흐림 = 이번 주 상한 밖")
	f.cells = {}
	local cw = (W - 32) / MAXR
	for r = 1, MAXR do
		local c = CreateFrame("Frame", nil, f)
		c:SetSize(cw, 92)
		c:SetPoint("TOPLEFT", 16 + (r - 1) * cw, -266)
		c.glow = Ink:Round(c, "BACKGROUND", true, false)
		c.glow:SetSize(cw - 4, 58)
		c.glow:SetPoint("TOP", 0, 0)
		c.icon = c:CreateTexture(nil, "ARTWORK")
		c.icon:SetSize(32, 32)
		c.icon:SetPoint("CENTER", c, "TOP", 0, -24)
		c.num = Ink:Text(c, F.latinB, 13, C.text, "CENTER")
		c.num:SetPoint("CENTER", c.icon, "CENTER", 0, 0)
		c.n = Ink:Text(c, F.latinB, 10, C.soft, "CENTER")
		c.n:SetPoint("TOP", c, "TOP", 0, -45)
		c.label = Ink:Text(c, F.sans, 10, C.gold, "CENTER")
		c.label:SetPoint("TOP", c.n, "BOTTOM", 0, -3)
		c.label:SetWidth(cw * 2)
		c.label:SetWordWrap(false)
		c.lock = Ink:Text(c, F.sans, 9, C.muted, "CENTER")
		c.lock:SetPoint("TOP", c.n, "BOTTOM", 0, -3)
		c.rank = r
		c:EnableMouse(true)
		c:SetScript("OnEnter", function(s) M:RankTip(s, s.rank) end)
		c:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.cells[r] = c
	end
	f.foot = Ink:Text(f, F.sans, 10, C.dim, "LEFT")
	f.foot:SetPoint("BOTTOMLEFT", 16, 12)
	f.foot:SetText("전장 승리 100점 · 패배 25점 기준 · 끌어서 옮기기 · Shift+오른쪽 클릭 = 제자리")
	return f
end

-- 계급 툴팁: 칭호(양 진영) · 이 계급 점수 · 누적 · 남은 점수 · 보상
function M:RankTip(owner, r)
	local d = self.d or Read()
	GameTooltip:SetOwner(owner, "ANCHOR_TOP")
	GameTooltip:AddLine(string.format("%d · %s", r, Title(r)), 1, 1, 1)
	GameTooltip:AddLine((Horde() and "얼라이언스 " or "호드 ") .. OtherTitle(r), C.muted[1], C.muted[2], C.muted[3])
	GameTooltip:AddDoubleLine("이 계급", fmt(Total(r) - Total(r - 1)) .. "점", C.soft[1], C.soft[2], C.soft[3], 1, 1, 1)
	GameTooltip:AddDoubleLine("누적", fmt(Total(r)) .. "점", C.soft[1], C.soft[2], C.soft[3], 1, 1, 1)
	if r <= d.rank then
		GameTooltip:AddLine("얻음 · 상인에게서 살 수 있어요", C.green[1], C.green[2], C.green[3])
	else
		local left = math.max(0, Total(r) - d.mine)
		GameTooltip:AddDoubleLine("남은 점수", fmt(left) .. " (승리 " .. math.ceil(left / 100) .. "판)", C.soft[1], C.soft[2], C.soft[3], C.gold[1], C.gold[2], C.gold[3])
		if r > d.cap then
			GameTooltip:AddLine(string.format("이번 주 최대 %d계급 · 약 %d주 뒤 열려요", d.cap, WeeksUntil(r, d.cap)), C.muted[1], C.muted[2], C.muted[3])
		end
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("열리는 것", C.gold[1], C.gold[2], C.gold[3])
	local any = false
	for _, rw in ipairs(Rewards(r)) do
		if type(rw) == "table" and type(rw.description) == "string" and rw.description ~= "" then
			local ic = rw.icon and ("|T" .. tostring(rw.icon) .. ":14:14:0:0|t ") or ""
			Ink.TipLine(GameTooltip, ic .. rw.description, 1, 1, 1)
			any = true
		end
	end
	if not any then Ink.TipLine(GameTooltip, GETS[r] or "", 1, 1, 1) end
	GameTooltip:Show()
end

function M:Paint()
	local f = self.f
	if not (f and f:IsShown()) then return end
	local d = Read()
	self.d = d
	local horde = Horde()

	-- 링
	local frac = (d.rank >= d.max) and 1 or ((d.cost > 0) and math.min(1, d.inRank / d.cost) or 0)
	for _, s in ipairs(f.inner) do
		if s.frac <= frac then s:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1) else s:SetVertexColor(1, 1, 1, 0.08) end
	end
	local tfrac = d.total > 0 and d.mine / d.total or 0
	for _, s in ipairs(f.outer) do
		if s.frac <= tfrac then s:SetVertexColor(0.66, 0.75, 0.86, 1) else s:SetVertexColor(1, 1, 1, 0.10) end
	end
	for i, t in ipairs(f.rankTicks) do
		if i < d.max and d.total > 0 then t:Place(Total(i) / d.total); t:Show() else t:Hide() end
	end
	if d.cap < d.max and d.total > 0 then f.capTick:Place(Total(d.cap) / d.total); f.capTick:Show() else f.capTick:Hide() end
	local has = Insignia(f.badge, d.rank, 60, 56)
	f.badgeNum:SetShown(not has)
	f.badgeNum:SetText(d.rank > 0 and tostring(d.rank) or "-")
	f.title:SetText(Title(d.rank))
	if d.rank >= d.max then f.inRank:SetText("최고 계급")
	else f.inRank:SetText(fmt(d.inRank) .. " / " .. fmt(d.cost)) end
	f.totalT:SetText("전체 " .. fmt(d.mine) .. " / " .. fmt(d.total))

	-- 요약
	if d.rank >= d.max then
		f.head:SetText("시즌 최고 계급")
		f.sub:SetText("모든 계급 보상이 열렸어요")
	else
		f.head:SetText("다음 계급까지 |cffE3C07A" .. fmt(d.need) .. "|r점")
		f.sub:SetText(string.format("전장 승리 %d판 · 이번 주 최대 %d계급", math.ceil(d.need / 100), d.cap))
	end

	-- 다음 보상 3
	local shown = 0
	for i = 1, 3 do
		local c, r = f.cards[i], d.rank + i
		if r <= d.max then
			shown = shown + 1
			c.rank = r
			local locked = r > d.cap
			local left = math.max(0, Total(r) - d.mine)
			c.name:SetText(r .. " · " .. Title(r))
			c.name:SetTextColor(locked and C.soft[1] or C.text[1], locked and C.soft[2] or C.text[2], locked and C.soft[3] or C.text[3])
			c.gets:SetText(GETS[r] or "")
			c.left:SetText(fmt(left))
			c.left:SetTextColor(locked and C.soft[1] or C.gold[1], locked and C.soft[2] or C.gold[2], locked and C.soft[3] or C.gold[3])
			c.note:SetText(locked and string.format("약 %d주 뒤 열림", WeeksUntil(r, d.cap)) or ("승리 " .. math.ceil(left / 100) .. "판"))
			local icon
			for _, rw in ipairs(Rewards(r)) do if type(rw) == "table" and rw.icon then icon = rw.icon; break end end
			if icon then c.icon:SetTexture(icon); c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); c.icon:SetSize(24, 24)
			else c.icon:SetTexCoord(0, 1, 0, 1); Insignia(c.icon, r, 26, 26) end
			c.icon:SetDesaturated(locked)
			c.icon:SetAlpha(locked and 0.6 or 1)
			if i == 1 and not locked then
				c.bg:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.10)
				c.bd:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.45)
			else
				c.bg:SetVertexColor(1, 1, 1, 0.04)
				c.bd:SetVertexColor(1, 1, 1, 0.06)
			end
			c:Show()
		else
			c.rank = nil
			c:Hide()
		end
	end
	f.done:SetShown(shown == 0)
	f.done:SetText("최고 계급이에요. 계급 무기 · 모든 영웅 인장을 살 수 있어요.")

	-- 전체 14계급
	for r, c in ipairs(f.cells) do
		local done, cur, locked = r <= d.rank, r == d.rank, r > d.cap
		local has2 = Insignia(c.icon, r, 32, 32)
		c.num:SetShown(not has2)
		c.num:SetText(r)
		c.icon:SetDesaturated(not done)
		c.icon:SetAlpha(done and 1 or (locked and 0.35 or 0.7))
		c.n:SetText(r)
		c.n:SetTextColor(cur and C.accent[1] or (done and C.gold[1] or C.soft[1]), cur and C.accent[2] or (done and C.gold[2] or C.soft[2]), cur and C.accent[3] or (done and C.gold[3] or C.soft[3]))
		if cur then
			c.glow:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.16)
		elseif r == d.rank + 1 then
			c.glow:SetVertexColor(1, 1, 1, 0.06)
		else
			c.glow:SetVertexColor(1, 1, 1, 0)
		end
		c.label:SetText(cur and Title(r) or (r == d.rank + 1 and "다음" or ""))
		c.label:SetShown(cur or r == d.rank + 1)
		c.lock:SetText(locked and "상한 밖" or "")
		c.lock:SetShown(locked and r == d.cap + 1)
	end
	f.foot:SetShown(true)
end

-------------------------------------------------------------------------------
-- 캐릭터 창 PvP 탭과 같이 보이기
-------------------------------------------------------------------------------
function M:Sync()
	local on = Ink.db.pvpRank ~= false and PVPRankFrame and PVPRankFrame:IsVisible()
	if on then
		self:Build()
		if not self.f:IsShown() and CharacterFrame and not self.f.foaMoving then Ink:PanelPoint(self.f, "pvpRank", CharacterFrame, Offset(), 0) end
		self.f:Show()
		self:Paint()
	elseif self.f then
		self.f:Hide()
	end
end

function M:Hook()
	if self.hooked or not PVPRankFrame then return end
	self.hooked = true
	PVPRankFrame:HookScript("OnShow", function() M:Sync() end)
	PVPRankFrame:HookScript("OnHide", function() M:Sync() end)
	if CharacterFrame then CharacterFrame:HookScript("OnHide", function() M:Sync() end) end
	self:Sync()
end

function M:Init()
	local ev = CreateFrame("Frame")
	self.ev = ev
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ADDON_LOADED", "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_ENTERING_WORLD" or event == "ADDON_LOADED" then
			wipe(cumCache)
			M:Hook()
		elseif M.f and M.f:IsShown() then
			C_Timer.After(0.1, function() M:Paint() end)
		end
	end)
	self:Hook()
end
