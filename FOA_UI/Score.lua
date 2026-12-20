-- FOA UI · 아이템 점수 · 착용 비교
--  아이템 점수 = Σ(능력치 × 가중치). 가중치는 직업 · 특성마다 PvE / PvP 따로 (아래 W 표, 모든 직업에 같은 규칙).
--  가방 · 상인 · 퀘스트 보상 · 전리품 툴팁에 "착용 대비 +n%" 를 붙이고, 가방 칸에는 더 좋은 장비에 화살표.
--  포에버(클래식 능력치)는 직업 · 특성 가중치 점수, 본섭은 주 능력치 + 2차 능력치(전문화 BIS 비중) 점수.
--  본섭 장신구는 사용 · 발동 효과가 핵심이라 점수 대신 BIS 여부와 아이템 레벨만 알려 준다.
--  못 쓰는 장비(빨간 줄: 직업 · 방어구 · 무기 숙련)는 비교하지 않고, 레벨만 모자라면 "n레벨부터" 로 알려 준다.

local ADDON, ns = ...
local Ink = ns.Ink
local C, F = Ink.c, Ink.font
local M = Ink:Module("Score")
ns.Score = M

local build = select(4, GetBuildInfo()) or 0
local FOREVER = build >= 16001 and build < 20000
M.forever = FOREVER
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemStats = (C_Item and C_Item.GetItemStats) or GetItemStats
local plain = Ink.plain or function(v) return v end
local RATING_IDX, RatingPct

-------------------------------------------------------------------------------
-- 가중치 (1 = 공격력 1 또는 주문력 1 정도의 값어치)
--  적중 / 치명타는 1% 당. 무기 초당 공격력(dps)은 무기 칸에만.
--  포에버는 클래식 능력치 체계라 클래식 EP(Equivalence Point) 관례를 따르고,
--  공략에 능력치 우선순위가 나오면 여기 숫자만 고치면 된다.
-------------------------------------------------------------------------------
local K = {
	str = "ITEM_MOD_STRENGTH_SHORT", agi = "ITEM_MOD_AGILITY_SHORT", sta = "ITEM_MOD_STAMINA_SHORT",
	int = "ITEM_MOD_INTELLECT_SHORT", spi = "ITEM_MOD_SPIRIT_SHORT",
	ap = "ITEM_MOD_ATTACK_POWER_SHORT", rap = "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", fap = "ITEM_MOD_FERAL_ATTACK_POWER_SHORT",
	sp = "ITEM_MOD_SPELL_POWER_SHORT", heal = "ITEM_MOD_SPELL_HEALING_DONE_SHORT", sdmg = "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
	mp5 = "ITEM_MOD_MANA_REGENERATION_SHORT", hp5 = "ITEM_MOD_HEALTH_REGENERATION_SHORT",
	hit = "ITEM_MOD_HIT_RATING_SHORT", crit = "ITEM_MOD_CRIT_RATING_SHORT",
	shit = "ITEM_MOD_HIT_SPELL_RATING_SHORT", scrit = "ITEM_MOD_CRIT_SPELL_RATING_SHORT",
	def = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", dodge = "ITEM_MOD_DODGE_RATING_SHORT", parry = "ITEM_MOD_PARRY_RATING_SHORT",
	block = "ITEM_MOD_BLOCK_RATING_SHORT", bv = "ITEM_MOD_BLOCK_VALUE_SHORT",
	armor = "RESISTANCE0_NAME", dps = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT",
	-- 포에버에 새로 생긴 능력치 (Method 공략 우선순위에 나옴)
	exp = "ITEM_MOD_EXPERTISE_RATING_SHORT", haste = "ITEM_MOD_HASTE_RATING_SHORT", spen = "ITEM_MOD_SPELL_PENETRATION_SHORT",
}

-- 직업 · 특성별 가중치 (포에버 레벨 60 PvE)
--  출처: Icy Veins 포에버 능력치 우선순위 (전 전문화 27개, 2026-11-16 다시 확인) · Warcraft Tavern 포에버 직업 공략
--  우선순위(같은 아이템 예산일 때 어느 능력치가 나은가)를 클래식 환산(힘 → 공격력, 민첩 → 치명 등)으로 숫자로 옮겼다.
--  포에버는 적중 · 치명타가 물리 · 주문 공통이라 시전자도 hit / crit 를 shit / scrit 과 같은 값으로 친다.
--  상한: 근접 · 원거리 적중 8% · 주문 적중 17% · 숙련 6.5% → 그 칸 장비를 뺀 적중 기준으로 넘친 만큼만 낮춘다 (HitRoom).
-- 시전자: 주문 적중 · 치명 = 적중 · 치명
--  rdps(마법봉 초당 공격력): 레벨업 중엔 마나를 아끼려고 마법봉을 많이 쓴다 (마법사 · 흑마법사 · 사제만 마법봉을 낀다)
local function Caster(t) t.hit = t.hit or t.shit; t.crit = t.crit or t.scrit; t.rdps = t.rdps or 0.6; return t end
local W = {
	-- 전사: 무기 공격력 > 적중(8%) > 숙련(6.5%) > 치명타 > 힘 · 힘 1 = 공격력 2, 민첩 20 = 치명 1%
	["WARRIOR:arms"] = { dps = 16, hit = 26, exp = 24, crit = 22, agi = 2.05, str = 2.0, ap = 1, haste = 13, sta = 0.2, armor = 0.01 },
	["WARRIOR:fury"] = { dps = 15, hit = 26, exp = 24, crit = 23, str = 2.0, ap = 1, haste = 13, agi = 0.9, sta = 0.2, armor = 0.01 },
	-- 방어 전사: (공격) 숙련 > 적중 > 민첩 > 힘 > 체력 · (방어) 체력 > 방어도 > 민첩 > 회피 · 무기 막기 > 방어 숙련
	["WARRIOR:prot"] = { sta = 1.6, armor = 0.12, agi = 1.5, dodge = 12, parry = 11, def = 1.0, block = 4, bv = 0.3,
		exp = 16, hit = 14, str = 1.0, ap = 0.4, crit = 8, dps = 5, haste = 4 },
	-- 도적(암살 · 전투): 숙련(6.5%) > 적중(8%) > 민첩 > 무기 공격력 > 치명타 · 민첩 1 = 공격력 1 + 치명
	["ROGUE:assassination"] = { exp = 30, hit = 28, agi = 2.2, dps = 13, crit = 22, str = 1.0, ap = 1, haste = 15, sta = 0.2, armor = 0.01 },
	["ROGUE:combat"] = { exp = 30, hit = 28, agi = 2.2, dps = 14, crit = 21, str = 1.0, ap = 1, haste = 15, sta = 0.2, armor = 0.01 },
	-- 잠행: 무기 공격력 > 숙련 > 적중 > 민첩
	["ROGUE:subtlety"] = { dps = 16, exp = 28, hit = 26, agi = 2.2, crit = 22, str = 1.0, ap = 1, haste = 13, sta = 0.2, armor = 0.01 },
	-- 사냥꾼: 무기 공격력 > 적중(8%) > 치명타 > 민첩 > 전투력 · 민첩 1 = 원거리 전투력 2
	["HUNTER:bm"] = { rdps = 15, hit = 26, crit = 24, agi = 2.4, rap = 1, ap = 0.8, int = 0.3, haste = 13, sta = 0.2, armor = 0.01, dps = 1 },
	["HUNTER:mm"] = { rdps = 16, hit = 26, crit = 25, agi = 2.4, rap = 1, ap = 0.8, int = 0.3, haste = 12, sta = 0.2, armor = 0.01, dps = 1 },
	-- 생존: 포에버에서 근접 특성 → 근접 무기가 중심
	["HUNTER:sv"] = { dps = 15, rdps = 5, hit = 26, crit = 24, agi = 2.3, ap = 1, rap = 0.4, int = 0.3, haste = 13, sta = 0.2, armor = 0.01, exp = 18 },
	-- 마법사: 적중(17%) > 주문력 > 치명타 > 지능 > 정신력 · 마나 회복
	["MAGE:arcane"] = Caster({ shit = 14, sp = 1, sdmg = 1, scrit = 11, int = 0.55, spi = 0.25, mp5 = 0.2, haste = 9, sta = 0.1, spen = 0.4 }),
	["MAGE:fire"] = Caster({ shit = 14, sp = 1, sdmg = 1, scrit = 12, int = 0.4, spi = 0.15, mp5 = 0.12, haste = 9, sta = 0.1, spen = 0.4 }),
	["MAGE:frost"] = Caster({ shit = 14, sp = 1, sdmg = 1, scrit = 9, int = 0.4, mp5 = 0.3, spi = 0.15, haste = 9, sta = 0.1, spen = 0.4 }),
	-- 흑마법사: 적중 > 주문력 > 치명타 > 가속 > 지능 (파괴는 가속 > 치명타)
	["WARLOCK:aff"] = Caster({ shit = 14, sp = 1, sdmg = 1, scrit = 8, haste = 7, int = 0.35, spen = 0.3, spi = 0.15, sta = 0.1, mp5 = 0.15 }),
	["WARLOCK:demo"] = Caster({ shit = 14, sp = 1, sdmg = 1, scrit = 8, haste = 7, int = 0.35, spen = 0.3, spi = 0.15, sta = 0.1, mp5 = 0.15 }),
	["WARLOCK:destro"] = Caster({ shit = 14, sp = 1, sdmg = 1, haste = 9, scrit = 8, int = 0.35, spen = 0.3, spi = 0.15, sta = 0.1, mp5 = 0.15 }),
	-- 사제(수양 · 신성): 치유량 > 마나 회복 > 정신력 > 지능 > 치명타
	["PRIEST:disc"] = Caster({ heal = 1, sp = 1, mp5 = 2.0, spi = 0.75, int = 0.6, scrit = 6, haste = 5, sta = 0.1 }),
	["PRIEST:holy"] = Caster({ heal = 1, sp = 1, mp5 = 2.0, spi = 0.8, int = 0.55, scrit = 6, haste = 5, sta = 0.1 }),
	-- 암흑: 주문력 > 치명타 > 가속 > 적중 > 주문 관통 > 지능 > 정신력 > 마나 회복 > 체력 (Icy Veins 2026-11 · 예전 적중 1순위에서 바뀜)
	["PRIEST:shadow"] = Caster({ sp = 1, sdmg = 1, scrit = 10, haste = 9, shit = 7, spen = 0.4, int = 0.3, spi = 0.25, mp5 = 0.2, sta = 0.1 }),
	-- 드루이드 조화: 적중 > 주문력 > 치명타 > 가속 > 지능 > 정신력 > 마나 회복
	["DRUID:balance"] = Caster({ shit = 14, sp = 1, sdmg = 1, scrit = 11, haste = 9, int = 0.45, spi = 0.15, mp5 = 0.12, sta = 0.1, spen = 0.4 }),
	-- 야성(표범): 무기 공격력(포에버는 폼에도 무기 dps 가 더해짐) > 숙련 > 적중 > 민첩 > 힘
	["DRUID:feral"] = { dps = 14, exp = 25, hit = 24, agi = 2.25, str = 2.0, ap = 1, fap = 1, crit = 25, haste = 10, sta = 0.2, armor = 0.02 },
	-- 야성(곰): 방어도 > 방어 숙련(440) > 체력 > 민첩 > 회피 · 위협은 표범과 같은 순서
	["DRUID:guardian"] = { armor = 0.18, def = 1.3, sta = 1.4, agi = 1.6, dodge = 12, dps = 7, exp = 12, hit = 10, str = 0.8, ap = 0.4, fap = 0.4, crit = 6, haste = 3 },
	["DRUID:resto"] = Caster({ heal = 1, sp = 1, int = 0.75, spi = 0.7, mp5 = 1.5, scrit = 6, haste = 5, sta = 0.1 }),
	-- 성기사 신성: 치유량 > 지능 > 정신력 > 마나 회복 > 치명타
	["PALADIN:holy"] = Caster({ heal = 1, sp = 1, int = 0.8, spi = 0.65, mp5 = 1.4, scrit = 7, haste = 5, sta = 0.1 }),
	-- 보호: 체력 > 주문력 > 지능 > 힘 > 방패 막기 > 방어 숙련 (Icy Veins 2026-11)
	["PALADIN:prot"] = { sta = 1.6, sp = 0.8, int = 0.5, str = 0.4, armor = 0.08, bv = 0.3, block = 3, def = 0.3, dodge = 8, parry = 8,
		hit = 6, exp = 4, dps = 3, crit = 4, shit = 4 },
	-- 징벌(봉인 해제 빌드): 무기 공격력 > 적중(8%) > 숙련(6.5%) > 힘 > 주문력
	["PALADIN:ret"] = { dps = 16, hit = 26, exp = 22, str = 2.0, sp = 0.6, crit = 20, agi = 1.0, ap = 1, int = 0.3, haste = 12, sta = 0.2, armor = 0.01 },
	-- 징벌(신성 충격 빌드): 무기 공격력 > 적중 > 주문력 > 치명타 > 숙련
	["PALADIN:retshock"] = { dps = 12, hit = 24, sp = 1.3, sdmg = 1.3, crit = 18, exp = 14, str = 1.4, agi = 0.8, ap = 0.7, int = 0.4, haste = 10, sta = 0.2, armor = 0.01 },
	-- 주술사 정기: 주문력 > 적중(17%) > 치명타 > 지능 > 마나 회복 > 정신력
	["SHAMAN:ele"] = Caster({ sp = 1, sdmg = 1, shit = 12, scrit = 9, int = 0.4, mp5 = 0.35, haste = 9, spen = 0.5, spi = 0.1, sta = 0.1 }),
	-- 고양: 무기 공격력 > 적중 > 숙련 > 힘 ≥ 지능 (11-12 핫픽스로 정신 기민함 전환 150% → 100%) > 주문력 · 치명 · 민첩은 덤
	["SHAMAN:enh"] = { dps = 14, hit = 24, exp = 22, str = 2.0, int = 1.8, sp = 0.7, crit = 18, agi = 0.8, ap = 1, haste = 12, sta = 0.2, armor = 0.01 },
	-- 복원: 치유량 > 치명타 > 지능 > 정신력 > 마나 회복
	["SHAMAN:resto"] = Caster({ heal = 1, sp = 1, scrit = 10, int = 0.65, spi = 0.4, mp5 = 1.2, haste = 6, sta = 0.1 }),
}
-- [자동 생성 · tools/forever/gen_weights.py] wowf.io 포에버 BiS 아이템 점수에서 맞춘 능력치 값 (2026-12-03)
--  위 W 표(공략 우선순위)에 덮어쓴다 · 적중 · 가속 · 방어 숙련 · 계열 주문 공격력은 위 값 그대로
local WOWF = {
	["DRUID:balance"] = { crit = 7.71, int = 0.23, scrit = 7.71, sdmg = 1, spen = 0.09 },
	["DRUID:feral"] = { agi = 2.14, crit = 27.0, exp = 26.0, int = 0.12, sta = 0.1, str = 2.43 },
	["DRUID:guardian"] = { agi = 0.85, armor = 0.06, crit = 7.17, exp = 10.3, sta = 1.4, str = 0.64 },
	["DRUID:resto"] = { crit = 3.57, int = 0.41, mp5 = 0.78, scrit = 3.57, spi = 0.51 },
	["HUNTER:bm"] = { agi = 2.86, ap = 1, crit = 34.2, dps = 3.8, int = 0.86, rap = 1, rdps = 3.7 },
	["HUNTER:mm"] = { agi = 3.01, ap = 1, crit = 40.5, dps = 3.9, int = 1.06, rap = 1, rdps = 4.2 },
	["HUNTER:sv"] = { agi = 2.66, ap = 1, crit = 30.2, dps = 3.3, int = 0.65, rap = 1, rdps = 3.7, sta = 0.16, str = 0.15 },
	["MAGE:arcane"] = { crit = 7.86, int = 0.44, scrit = 7.86, sdmg = 1, spen = 0.41 },
	["MAGE:fire"] = { crit = 8.17, int = 0.3, scrit = 8.17, sdmg = 1, spen = 0.16 },
	["MAGE:frost"] = { crit = 8.15, int = 0.26, scrit = 8.15, sdmg = 1, spen = 0.16, spi = 0.01 },
	["PALADIN:holy"] = { crit = 6.19, int = 0.51, mp5 = 0.78, scrit = 6.19, spi = 0.11 },
	["PALADIN:prot"] = { agi = 1.44, armor = 0.06, dps = 0.8, exp = 2.3, int = 0.82, sp = 0.8, sta = 1.6, str = 0.36 },
	["PALADIN:ret"] = { agi = 1.14, crit = 30.8, dps = 7.6, exp = 38.2, int = 0.71, sp = 0.8, str = 2.48 },
	["PRIEST:disc"] = { int = 0.42, mp5 = 0.75, spi = 0.29 },
	["PRIEST:holy"] = { int = 0.46, mp5 = 0.81, spi = 0.42 },
	["PRIEST:shadow"] = { crit = 3.78, int = 0.21, mp5 = 0.3, scrit = 3.78, sdmg = 1, spi = 0.05, sta = 0.04 },
	["ROGUE:assassination"] = { agi = 2.06, crit = 28.7, dps = 4.8, exp = 29.4, str = 1.02 },
	["ROGUE:combat"] = { agi = 2.03, crit = 26.2, dps = 5.6, exp = 29.4, sta = 0.09, str = 1.05 },
	["ROGUE:subtlety"] = { agi = 2.01, crit = 25.5, dps = 5.2, exp = 26.1, sta = 0.11, str = 1.06 },
	["SHAMAN:ele"] = { crit = 7.1, int = 0.12, mp5 = 0.32, scrit = 7.1, sdmg = 1, spen = 0.35 },
	["SHAMAN:enh"] = { agi = 1.5, crit = 40.5, dps = 10.8, exp = 44.0, str = 3.44 },
	["SHAMAN:resto"] = { int = 0.45, mp5 = 0.86, spi = 0.24 },
	["WARLOCK:aff"] = { crit = 3.77, int = 0.32, scrit = 3.77, sdmg = 1, spen = 0.25, spi = 0.08, sta = 0.08 },
	["WARLOCK:demo"] = { crit = 6.86, int = 0.29, scrit = 6.86, sdmg = 1, spen = 0.53, spi = 0.08, sta = 0.1 },
	["WARLOCK:destro"] = { crit = 6.26, int = 0.27, scrit = 6.26, sdmg = 1, spen = 0.51 },
	["WARRIOR:arms"] = { agi = 1.55, crit = 31.1, dps = 8.4, exp = 34.9, str = 2.09 },
	["WARRIOR:fury"] = { agi = 1.67, crit = 33.0, dps = 5.4, exp = 24.2, str = 2.08 },
	["WARRIOR:prot"] = { agi = 0.75, armor = 0.03, crit = 7.97, dps = 0.4, exp = 11.8, sta = 1.6, str = 0.95 },
}
for key, t in pairs(WOWF) do
	local w = W[key]
	if w then for k, v in pairs(t) do w[k] = v end end
end
M.WOWF = WOWF
-- 특정 계열 주문 공격력 ("비전 주문 효과에 의한 공격력이 최대 9만큼 증가")
--  주 계열은 일반 주문 공격력만큼 · 가끔 쓰는 계열은 조금만 (예: 냉기 마법사의 신비한 폭발 · 비전 화살)
local SCHOOL_W = {
	["MAGE:arcane"] = { sch_arcane = 1, sch_fire = 0.15, sch_frost = 0.15 },
	["MAGE:fire"] = { sch_fire = 1, sch_arcane = 0.3, sch_frost = 0.15 },
	["MAGE:frost"] = { sch_frost = 1, sch_arcane = 0.3, sch_fire = 0.15 },
	["WARLOCK:aff"] = { sch_shadow = 1, sch_fire = 0.3 },
	["WARLOCK:demo"] = { sch_shadow = 1, sch_fire = 0.3 },
	["WARLOCK:destro"] = { sch_shadow = 0.8, sch_fire = 0.8 },
	["PRIEST:shadow"] = { sch_shadow = 1, sch_holy = 0.1 },
	["PRIEST:disc"] = { sch_holy = 0.15 },
	["PRIEST:holy"] = { sch_holy = 0.15 },
	["DRUID:balance"] = { sch_nature = 1, sch_arcane = 0.8 },
	["SHAMAN:ele"] = { sch_nature = 1, sch_fire = 0.4, sch_frost = 0.3 },
	["PALADIN:retshock"] = { sch_holy = 1.3 },
	["PALADIN:holy"] = { sch_holy = 0.15 },
	["PALADIN:ret"] = { sch_holy = 0.4 },
	["PALADIN:prot"] = { sch_holy = 0.5 },
}
for key, sw in pairs(SCHOOL_W) do
	if W[key] then for k, v in pairs(sw) do W[key][k] = v end end
end
M.W = W
M.K = K

-- 적중 상한 (%) · 근접 / 원거리 8, 주문 17
local SPELL_HIT = { MAGE = true, WARLOCK = true, ["PRIEST:shadow"] = true, ["DRUID:balance"] = true, ["SHAMAN:ele"] = true }

-- PvP: 체력을 크게, 적중 · 정신력 · 마나 회복은 덜 (탄력도가 없는 클래식 PvP 관례)
-- PvP 가중치: 직업마다 다르다 (Mobalytics 포에버 PvP 공략의 능력치 우선순위, 2026-11 확인)
--  도적: 민첩 > 치명 > 전투력 > 체력 · 적중은 만렙 장비로 쉽게 채워진다 (Perplexity)
--  전사: 체력이 가장 중요 (Omnivore) · 사냥꾼: 민첩 > 치명, 유리 대포 (Captain · Feor)
--  수양 · 신성 사제: 체력 · 지능 먼저, 치유량 · 정신력 · 마나 회복은 그다음, 치명은 낮게 (Hydra)
--  공략이 없는 직업: 클래식 PvP 관례 (체력 ↑ · 적중 ↓ · 치명 조금 ↑ · 시전자 주문 관통 ↑)
--  set = 그 값으로 · mul = 원래 값에 곱하기 · 적중 상한은 PvP 기준(근접 5% · 주문 4%)으로 따로 (HitRoom)
local PVP_BASE = { set = {}, mul = { hit = 0.5, shit = 0.5, exp = 0.6, spi = 0.4, mp5 = 0.6, crit = 1.1, scrit = 1.1, spen = 1.5 } }
local PVP_HEAL = { set = { sta = 1.2 }, mul = { int = 1.3, mp5 = 0.8, spi = 0.5, crit = 0.9, scrit = 0.9, hit = 0.3, shit = 0.3 } }
local PVP_PROFILE = {
	ROGUE = { set = { sta = 0.75 }, mul = { hit = 0.35, exp = 0.5, crit = 1.15 } },
	["WARRIOR:arms"] = { set = { sta = 2.1 }, mul = { hit = 0.5, exp = 0.6, crit = 1.1 } },
	["WARRIOR:fury"] = { set = { sta = 2.1 }, mul = { hit = 0.5, exp = 0.6, crit = 1.1 } },
	HUNTER = { set = { sta = 0.6 }, mul = { hit = 0.5, exp = 0.6, crit = 1.15 } },
	["PRIEST:disc"] = { set = { sta = 1.2, int = 1.0, heal = 0.75, sp = 0.75 }, mul = { spi = 0.45, mp5 = 0.4, crit = 0.6, scrit = 0.6, hit = 0.3, shit = 0.3 } },
	["PRIEST:holy"] = { set = { sta = 1.2, int = 1.0, heal = 0.75, sp = 0.75 }, mul = { spi = 0.45, mp5 = 0.4, crit = 0.6, scrit = 0.6, hit = 0.3, shit = 0.3 } },
	["PALADIN:holy"] = PVP_HEAL, ["SHAMAN:resto"] = PVP_HEAL, ["DRUID:resto"] = PVP_HEAL,
	-- 근접 혼종 (징벌 · 고양 · 야성): 맞으면서 싸운다 → 체력 조금 더
	["PALADIN:ret"] = { set = { sta = 1.2 } }, ["PALADIN:retshock"] = { set = { sta = 1.2 } },
	["SHAMAN:enh"] = { set = { sta = 1.2 } }, ["DRUID:feral"] = { set = { sta = 0.9 } },
}
M.PVP_PROFILE = PVP_PROFILE

local function PvP(w, class, spec)
	local prof = PVP_PROFILE[(class or "") .. ":" .. (spec or "")] or PVP_PROFILE[class or ""] or {}
	local p = {}
	for k, v in pairs(w) do p[k] = v end
	-- 기본 관례 → 직업 · 특성 공략 순서로 덮는다
	for k, m in pairs(PVP_BASE.mul) do if p[k] then p[k] = p[k] * m end end
	p.sta = math.max(1.0, math.min(2.5, (w.sta or 0) * 1.5))
	for k, m in pairs(prof.mul or {}) do if w[k] then p[k] = w[k] * m end end
	for k, v in pairs(prof.set or {}) do p[k] = v end
	p.armor = math.max(p.armor or 0, 0.03)
	return p
end

-- 육성(레벨업) 가중치: Icy Veins 포에버 전문화별 레벨업 공략의 Stats 항목 (2026-11-16 확인)
--  공통: 같은 레벨 몹 상대라 적중 상한이 낮다(근접 5% · 주문 4%, HitRoom) · 숙련은 레벨업 장비에 드물다
--  근접 · 사냥꾼: 무기 공격력 > 적중 · 숙련 > 민첩(힘) > 치명 · 쉬는 시간이 줄도록 체력을 조금 더
--  시전자: 주문력 > 치명 > 지능 > 정신력(레벨업에선 과소평가된 능력치) > 체력 · 냉기 마법사는 적중을 그대로 높게
--  힐러: 혼자 사냥할 땐 피해도 필요 → 주문력(피해 + 치유)을 치유량보다 위로 · 탱커: 레벨업은 딜 위주 (무기 · 힘 · 적중)
local LVL_BASE = { set = {}, mul = { hit = 0.7, shit = 0.7, exp = 0.5, haste = 0.8 } }
local LVL_MELEE = { set = { sta = 0.5, armor = 0.02, hp5 = 0.6 }, mul = {} }
local LVL_CASTER = { set = { sta = 0.35, hp5 = 0.3 }, mul = { int = 1.2, spi = 2.5, mp5 = 1.2, crit = 0.9, scrit = 0.9 } }
local LVL_HEAL = { set = { sp = 1.0, sdmg = 0.6, sta = 0.35 }, mul = { heal = 0.9, spi = 1.0, int = 1.05, mp5 = 1.0 } }
local LVL_PROFILE = {
	WARRIOR = LVL_MELEE, ROGUE = LVL_MELEE, HUNTER = { set = { sta = 0.4, hp5 = 0.4 }, mul = {} },
	["PALADIN:ret"] = LVL_MELEE, ["PALADIN:retshock"] = LVL_MELEE, ["SHAMAN:enh"] = LVL_MELEE, ["DRUID:feral"] = LVL_MELEE,
	MAGE = LVL_CASTER, ["PRIEST:shadow"] = LVL_CASTER, ["DRUID:balance"] = LVL_CASTER, ["SHAMAN:ele"] = LVL_CASTER,
	-- 흑마법사: 생명력 전환으로 마나를 채워서 정신력보다 체력 · 주문력 > 치명 (고통은 대재앙(Pandemic) 뒤로 치명 ↑)
	WARLOCK = { set = { sta = 0.45 }, mul = { int = 1.1, spi = 1.5, mp5 = 1.0 } },
	-- 비전: 주문력 > 지능 > 정신력 > 치명 > 체력 · 화염: 주문력 > 치명 > 지능 > 정신력 > 체력 · 냉기: 적중 > 주문 피해 > …
	["MAGE:arcane"] = { set = { sta = 0.35, int = 0.6, spi = 0.5 }, mul = { scrit = 0.5, crit = 0.5 } },
	["MAGE:fire"] = { set = { sta = 0.3, spi = 0.45 }, mul = { int = 1.25 } },
	["MAGE:frost"] = { set = { sta = 0.35 }, mul = { shit = 1 / 0.7, hit = 1 / 0.7, spi = 2.5, int = 1.2 } },
	["PRIEST:disc"] = LVL_HEAL, ["PRIEST:holy"] = LVL_HEAL, ["DRUID:resto"] = LVL_HEAL, ["SHAMAN:resto"] = LVL_HEAL,
	-- 신성 성기사: 레벨업 초반은 근접 평타 비중이 커서 무기 · 적중 · 치명도 본다
	["PALADIN:holy"] = { set = { sp = 1.0, sta = 0.4, dps = 6, str = 0.8 }, mul = { heal = 0.7, spi = 1.3 } },
	-- 탱커: 레벨업은 딜이 먼저 (무기 · 힘 · 적중), 방어 능력치는 낮게
	["WARRIOR:prot"] = { set = { dps = 12, str = 1.8, sta = 0.8, armor = 0.03, def = 0.2, ap = 0.8, crit = 16 }, mul = { dodge = 0.4, parry = 0.4, block = 0.4, bv = 0.6 } },
	["PALADIN:prot"] = { set = { sta = 1.2, dps = 8, str = 1.0, def = 0.2, armor = 0.03 }, mul = { dodge = 0.4, parry = 0.4, block = 0.5 } },
	["DRUID:guardian"] = { set = { sta = 0.8, agi = 2.0, str = 1.8, armor = 0.04, def = 0.2, dps = 10, crit = 18 }, mul = { dodge = 0.5 } },
}
M.LVL_PROFILE = LVL_PROFILE

local function Lvl(w, class, spec)
	local prof = LVL_PROFILE[(class or "") .. ":" .. (spec or "")] or LVL_PROFILE[class or ""] or {}
	local p = {}
	for k, v in pairs(w) do p[k] = v end
	for k, m in pairs(LVL_BASE.mul) do if p[k] then p[k] = p[k] * m end end
	for k, m in pairs(prof.mul or {}) do if p[k] then p[k] = p[k] * m end end
	for k, v in pairs(prof.set or {}) do p[k] = v end
	return p
end

-- 특성 탭 순서 (클래식 특성 트리 순서) · 본섭 특성 번호
local TABS = {
	WARRIOR = { "arms", "fury", "prot" }, ROGUE = { "assassination", "combat", "subtlety" },
	HUNTER = { "bm", "mm", "sv" }, MAGE = { "arcane", "fire", "frost" },
	WARLOCK = { "aff", "demo", "destro" }, PRIEST = { "disc", "holy", "shadow" },
	DRUID = { "balance", "feral", "resto" }, PALADIN = { "holy", "prot", "ret" },
	SHAMAN = { "ele", "enh", "resto" },
}
local SPEC_ID = {
	[71] = "arms", [72] = "fury", [73] = "prot", [259] = "assassination", [260] = "combat", [261] = "subtlety",
	[253] = "bm", [254] = "mm", [255] = "sv", [62] = "arcane", [63] = "fire", [64] = "frost",
	[265] = "aff", [266] = "demo", [267] = "destro", [256] = "disc", [257] = "holy", [258] = "shadow",
	[102] = "balance", [103] = "feral", [104] = "guardian", [105] = "resto", [65] = "holy", [66] = "prot", [70] = "ret",
	[262] = "ele", [263] = "enh", [264] = "resto",
}
-- 특성이 아직 없을 때 (레벨 10 전) 기본
M.TABS = TABS
local DEFAULT = { WARRIOR = "arms", ROGUE = "combat", HUNTER = "bm", MAGE = "frost", WARLOCK = "aff", PRIEST = "shadow", DRUID = "feral", PALADIN = "ret", SHAMAN = "enh" }
local SPEC_NAME = {
	arms = "무기", fury = "분노", prot = "방어", assassination = "암살", combat = "전투", subtlety = "잠행",
	bm = "야수", mm = "사격", sv = "생존", arcane = "비전", fire = "화염", frost = "냉기",
	aff = "고통", demo = "악마", destro = "파괴", disc = "수양", holy = "신성", shadow = "암흑",
	balance = "조화", feral = "야성", guardian = "수호", resto = "회복", ret = "징벌", ele = "정기", enh = "고양",
}

M.SPEC_NAME = SPEC_NAME

-------------------------------------------------------------------------------
-- 포에버 특성 트리: 클래식식 GetTalentTabInfo 가 없어서, 찍은 특성 칸의 아이콘으로 어느 트리에 몇 점인지 센다.
--  트리별 특성 아이콘 이름: wowf.io 특성 계산기 (2026-11-10 확인) · 두 트리에 같은 아이콘이 있으면 세지 않는다.
-------------------------------------------------------------------------------
local TREE_ICONS = {
	WARRIOR = {
		"ability_rogue_ambush,ability_parry,ability_gouge,ability_warrior_charge,spell_nature_enchantarmor,inv_sword_05,spell_holy_blessingofstamina,ability_backstab,inv_spear_01,inv_axe_09,ability_searingarrow,inv_sword_01,ability_rogue_slicedice,garrison_weaponupgrade,ability_warrior_decisivestrike,ability_shockwave,ability_warrior_savageblow",
		"spell_nature_purge,ability_rogue_eviscerate,ability_warrior_secondwind,spell_nature_stoneclawtotem,ability_warrior_incite,spell_shadow_deathscream,spell_shadow_summonimp,spell_shadow_unholyfrenzy,ability_dualwield,ability_warrior_bloodfrenzy,inv_sword_48,spell_nature_ancestralguardian,spell_shadow_deathpact,racial_troll_berserk,ability_rogue_sprint,ability_whirlwind,ability_ghoulfrenzy,spell_nature_bloodlust",
		"ability_racial_bloodrage,inv_shield_06,spell_magic_magearmor,spell_nature_mirrorimage,ability_warrior_revenge,ability_thunderclap,spell_holy_ashestoashes,ability_warrior_shieldguard,ability_warrior_disarm,ability_warrior_innerrage,ability_warrior_sunder,ability_warrior_shieldcharge,ability_warrior_shieldbash,ability_warrior_shieldwall,ability_thunderbolt,ability_warrior_focusedrage,inv_shield_04,inv_shield_05",
	},
	PALADIN = {
		"spell_arcane_blink,ability_golemthunderclap,spell_holy_holybolt,spell_holy_divineillumination,ability_thunderbolt,spell_holy_purifyingpower,spell_holy_heal,spell_holy_greaterheal,spell_holy_devineaegis,spell_holy_mindsooth,ability_paladin_infusionoflight,spell_holy_greaterblessingoflight,spell_holy_innerfire,spell_holy_searinglight,ability_paladin_sacredcleansing,spell_holy_power,ability_paladin_judgementofthepure",
		"spell_nature_sleep,ability_defend,ability_rogue_ambush,spell_holy_sealofprotection,spell_holy_divineintervention,ability_paladin_shieldofthetemplar,spell_holy_sealofmight,inv_shield_06,spell_holy_devotion,ability_paladin_judgementred,spell_holy_sealoffury,spell_magic_lesserinvisibilty,spell_holy_stoicism,spell_holy_blessingofprotection,spell_holy_blessingofstrength,spell_holy_improvedresistanceauras,spell_holy_greaterblessingofsanctuary",
		"ability_parry,spell_frost_windwalkon,spell_holy_righteousfury,spell_holy_retributionaura,ability_paladin_judgementblue,spell_holy_vindication,spell_holy_unyieldingfaith,ability_warrior_innerrage,spell_holy_persuitofjustice,spell_holy_eyeforaneye,inv_sword_08,inv_hammer_04,spell_holy_turnundead,spell_holy_prayerofhealing,ability_racial_avatar,ability_paladin_enlightenedjudgements,spell_holy_blessedresillience",
	},
	HUNTER = {
		"spell_nature_ravenform,spell_nature_reincarnation,inv_weapon_crossbow_10,ability_hunter_aspectofthemonkey,ability_hunter_beastsoothe,ability_mount_jungletiger,ability_druid_dash,ability_bullrush,ability_hunter_mendpet,inv_misc_monsterclaw_04,ability_hunter_animalhandler,ability_druid_demoralizingroar,ability_devour,spell_nature_abolishmagic,inv_misc_monsterclaw_03,ability_druid_ferociousbite",
		"ability_townwatch,spell_frost_stun,ability_searingarrow,ability_hunter_quickshot,spell_frost_wizardmark,ability_hunter_zenarchery,ability_hunter_rapidkilling,ability_impalingbolt,ability_mount_whitedirewolf,ability_trueshot,ability_piercedamage,ability_hunter_rapidregeneration,ability_upgrademoonglaive,ability_golemstormbolt,inv_weapon_rifle_06,hunter_pvp_snipershot",
		"inv_misc_head_dragon_black,ability_parry,spell_nature_stranglevines,ability_racial_bloodrage,spell_shadow_twilight,ability_rogue_trip,spell_nature_timestop,ability_kick,ability_whirlwind,ability_ensnare,ability_dualwield,ability_warrior_challange,ability_hunter_resourcefulness,ability_hunter_swiftstrike,ability_hunter_mastertactitian,ability_hunter_pet_tallstrider,spell_nature_invisibilty,ability_gouge",
	},
	ROGUE = {
		"ability_gouge,ability_fiegndead,ability_racial_bloodrage,ability_druid_disembowel,ability_warrior_riposte,ability_rogue_slicedice,spell_nature_earthbindtotem,ability_rogue_rupture,ability_criticalstrike,ability_rogue_feigndeath,spell_ice_lament,ability_poisons,ability_warrior_decisivestrike,inv_sword_31,ability_rogue_kidneyshot,spell_shadow_chilltouch,ability_rogue_deadlybrew",
		"ability_rogue_eviscerate,spell_shadow_ritualofsacrifice,spell_nature_invisibilty,ability_backstab,ability_parry,ability_marksmanship,ability_rogue_sprint,spell_shadow_shadowward,ability_warrior_challange,ability_rogue_fleetfooted,ability_kick,inv_sword_35,spell_holy_blessingofstrength,ability_racial_avatar,ability_dualwield,ability_warrior_punishingblow,inv_sword_27,ability_rogue_restlessblades,spell_shadow_shadowworddominate",
		"spell_nature_mirrorimage,spell_shadow_charm,ability_warrior_warcry,spell_shadow_summonsuccubus,ability_stealth,ability_rogue_ambush,ability_sap,spell_shadow_fumble,spell_shadow_possession,inv_sword_17,spell_magic_lesserinvisibilty,spell_shadow_curse,ability_rogue_blackjack,ability_ambush,spell_shadow_antishadow,spell_shadow_lifedrain,inv_sword_32,ability_creature_cursed_02",
	},
	PRIEST = {
		"spell_holy_searinglight,inv_wand_01,spell_holy_sealofvengeance,spell_nature_manaregentotem,spell_holy_divineillumination,spell_nature_enchantarmor,spell_nature_tranquility,ability_hibernation,spell_frost_windwalkon,spell_holy_powerwordshield,spell_nature_sleep,spell_holy_innerfire,spell_shadow_manaburn,spell_holy_pureofheart,spell_holy_penance,spell_holy_holyprotection,spell_holy_devineaegis,spell_holy_powerinfusion",
		"spell_holy_healingfocus,spell_holy_renew,spell_holy_sealofsalvation,spell_holy_spellwarding,spell_holy_sealofwrath,spell_holy_holynova,spell_holy_blessedrecovery,spell_holy_layonhands,spell_holy_purify,spell_holy_heal02,spell_holy_searinglightpriest,spell_holy_blindingheal,inv_scroll_07,inv_enchant_essenceeternallarge,spell_holy_spiritualguidence,spell_nature_moonglow,spell_holy_prayerofmendingtga",
		"spell_shadow_burningspirit,spell_shadow_gathershadows,spell_shadow_requiem,spell_shadow_unholyfrenzy,spell_shadow_shadowwordpain,spell_shadow_chilltouch,spell_shadow_psychicscream,spell_shadow_siphonmana,spell_shadow_soulleech_2,spell_warlock_demonsoul,spell_shadow_unsummonbuilding,spell_shadow_blackplague,spell_shadow_impphaseshift,spell_shadow_devouringplague,spell_shadow_demonicfortitude,spell_shadow_twilight,spell_shadow_shadowform",
	},
	SHAMAN = {
		"spell_nature_wispsplode,spell_nature_earthshock,spell_fire_elementaldevastation,spell_frost_frostward,spell_lightning_lightningbolt01,spell_fire_immolation,spell_shadow_manaburn,spell_nature_spiritarmor,spell_fire_sealoffire,spell_nature_eyeofthestorm,spell_nature_stranglevines,spell_nature_stormreach,spell_nature_callstorm,spell_nature_lightningoverload,spell_fire_volcano,spell_nature_unrelentingstorm",
		"spell_nature_stoneclawtotem,ability_thunderbolt,spell_shadow_grimward,spell_nature_stoneskintotem,spell_nature_mentalquickness,spell_nature_lightningshield,spell_fire_flametounge,spell_nature_elementalabsorption,spell_nature_mirrorimage,spell_holy_devotion,ability_ghoulfrenzy,ability_shaman_stormstrike,spell_nature_spiritwolf,ability_parry,spell_nature_sleep,spell_shaman_improvedstormstrike,spell_shaman_maelstromweapon,spell_nature_bloodlust",
		"spell_nature_magicimmunity,spell_frost_manarecharge,spell_nature_sleep,spell_nature_healingtouch,spell_nature_moonglow,spell_nature_reincarnation,spell_nature_undyingstrength,spell_nature_healingwavelesser,ability_shaman_watershield,spell_nature_tranquility,spell_nature_manaregentotem,spell_frost_summonwaterelemental,spell_nature_healingway,spell_nature_ravenform,spell_frost_wizardmark,spell_nature_riptide",
	},
	MAGE = {
		"inv_wand_01,spell_nature_starfall,spell_arcane_arcaneresilience,spell_holy_dispelmagic,spell_nature_astralrecalgroup,spell_shadow_manaburn,ability_mage_missilebarrage,inv_ability_mage_radiantspark,spell_nature_wispsplode,spell_arcane_blast,spell_shadow_detectlesserinvisibility,spell_frost_iceshock,spell_shadow_siphonmana,ability_mage_netherwindpresence,spell_nature_enchantarmor,spell_shadow_charm,spell_shadow_teleport,spell_nature_lightning",
		"spell_fire_flameshock,spell_fire_flamebolt,spell_fire_incinerate,spell_fire_flare,spell_fire_meteorstorm,spell_fire_fire,spell_fire_selfdestruct,spell_fire_fireball02,spell_fire_lavaspawn,spell_fire_soulburn,spell_fire_firearmor,spell_fire_firebolt,spell_fire_masterofelements,spell_nature_wispheal,spell_holy_excorcism_02,spell_fire_immolation,spell_fire_sealoffire",
		"spell_frost_frostward,spell_frost_frostbolt02,spell_ice_magicdamage,spell_frost_iceshard,spell_frost_frostarmor,spell_frost_freezingbreath,spell_frost_wisp,spell_frost_stun,spell_frost_icestorm,spell_frost_frostblast,spell_shadow_darkritual,spell_frost_frost,spell_frost_frostshock,spell_frost_glacier,spell_frost_wizardmark,ability_mage_wintersgrasp,spell_frost_chillingblast,spell_ice_lament",
	},
	WARLOCK = {
		"spell_shadow_burningspirit,spell_shadow_unsummonbuilding,spell_shadow_abominationexplosion,spell_shadow_callofbone,inv_elemental_primal_shadow,spell_shadow_haunting,spell_shadow_curseofsargeras,spell_shadow_fingerofdeath,spell_shadow_contagion,spell_shadow_unstableaffliction_2,spell_shadow_focusedpower,spell_shadow_twilight,spell_shadow_grimward,spell_shadow_requiem,spell_shadow_lifedrain02,spell_shadow_shadetruesight,ability_deathknight_hemorrhagicfever",
		"spell_shadow_lifedrain,spell_shadow_summonimp,spell_shadow_metamorphosis,spell_shadow_shadowworddominate,spell_shadow_ragingscream,spell_shadow_summonvoidwalker,spell_shadow_demonictactics,spell_shadow_felmending,ability_warlock_randomizesuccubusincubus,spell_shadow_psychicscream,spell_shadow_impphaseshift,spell_fire_fireball02,spell_nature_removecurse,ability_demonhunter_chaoticimprint_fire,spell_shadow_summonfelhunter,spell_shadow_gathershadows,spell_shadow_improvedvampiricembrace,spell_shadow_shadowpact,inv_ability_soulharvesterwarlock_demonicsoul",
		"spell_shadow_corpseexplode,spell_shadow_shadowbolt,spell_shadow_deathpact,ability_mage_moltenarmor,spell_fire_windsofwoe,spell_fire_fire,spell_shadow_shadowwordpain,spell_shadow_scourgebuild,spell_fire_lavaspawn,spell_fire_soulburn,spell_fire_fireball,spell_fire_volcano,ability_warlock_baneofhavoc,spell_fire_meteorstorm,spell_fire_playingwithfire,spell_fire_burnout",
	},
	DRUID = {
		"spell_nature_abolishmagic,spell_arcane_arcane03,spell_nature_sentinal,spell_nature_starfall,inv_staff_01,spell_nature_naturetouchgrow,spell_nature_stranglevines,spell_nature_natureresistancetotem,spell_nature_insectswarm,spell_nature_purge,spell_arcane_starfire,inv_misc_herb_15,spell_nature_naturesblessing,ability_druid_eclipse,spell_nature_moonglow,ability_druid_dreamstate,spell_nature_forceofnature",
		"ability_hunter_pet_hyena,spell_holy_blessingofstamina,spell_nature_spiritwolf,ability_ambush,ability_druid_bash,inv_misc_pelt_bear_03,spell_shadow_vampiricaura,ability_druid_ravage,ability_hunter_pet_bear,inv_misc_monsterclaw_04,ability_hunter_pet_cat,ability_druid_lacerate,spell_druid_savagery,ability_ghoulfrenzy,spell_nature_unyeildingstamina,ability_druid_predatoryinstincts,ability_druid_primalagression,ability_bullrush,ability_racial_cannibalize,spell_druid_displacement",
		"spell_nature_healingwavegreater,spell_holy_blessingofagility,spell_nature_healingtouch,spell_frost_windwalkon,spell_nature_wispsplode,ability_eyeoftheowl,spell_nature_protectionformnature,inv_misc_herb_felblossom,spell_holy_elunesgrace,spell_nature_rejuvenation,inv_relics_idolofrejuvenation,spell_nature_ravenform,spell_nature_giftofthewaterspirit,spell_nature_tranquility,spell_nature_resistnature,ability_druid_flourish",
	},
}
-- 이 아이콘이 내 직업 특성 칸 아이콘인가 (배울 기술에서 특성으로 얻는 기술 거르기)
function M.IsTalentIcon(class, icon)
	local src = TREE_ICONS[class]
	if not src or type(icon) ~= "string" then return false end
	icon = icon:lower()
	for _, list in ipairs(src) do
		for name in list:gmatch("[^,]+") do if name == icon then return true end end
	end
	return false
end
-- 곰 탱커 특성 (두꺼운 가죽 · 야성의 본능 · 자연의 반응 · 야성의 충격): 합쳐서 3점 이상이면 수호(곰)
local BEAR_TALENTS = { "inv_misc_pelt_bear_03", "ability_ambush", "ability_bullrush", "ability_druid_bash" }
-- 신성 충격 (성기사 신성 트리)
local HOLY_SHOCK = "spell_holy_searinglight"

local iconProbe
local function IconFileID(name)
	local path = "Interface\\Icons\\" .. name
	if GetFileIDFromPath then
		local ok, id = pcall(GetFileIDFromPath, path)
		if ok and type(id) == "number" and id > 0 then return id end
	end
	iconProbe = iconProbe or CreateFrame("Frame"):CreateTexture()
	if iconProbe.GetTextureFileID then
		iconProbe:SetTexture(path)
		local id = iconProbe:GetTextureFileID()
		if type(id) == "number" and id > 0 then return id end
	end
end
M.IconFileID = IconFileID

local treeMap = {}
local function TreeMap(class)
	if treeMap[class] then return treeMap[class] end
	local src = TREE_ICONS[class]
	if not src then return end
	local map, n = {}, 0
	for t, list in ipairs(src) do
		for name in list:gmatch("[^,]+") do
			local id = IconFileID(name)
			for _, k in ipairs({ id or false, name }) do
				if k then
					if map[k] and map[k] ~= t then map[k] = false else map[k] = t end
				end
			end
			if id then n = n + 1 end
		end
	end
	if n > 0 then treeMap[class] = map end
	return map
end

-- 찍은 특성 칸 아이콘 → 단계 합
local function TraitRanks()
	local T = ns.Talents
	if not (T and T.TraitsMode and T.TraitsMode() and T.TraitNodes) then return end
	local ranks, any = {}, false
	for _, n in ipairs(T.TraitNodes()) do
		if n.icon and (n.rank or 0) > 0 then
			ranks[n.icon] = (ranks[n.icon] or 0) + n.rank
			any = true
		end
	end
	return any and ranks or nil
end

local function RankOf(ranks, name)
	local id = IconFileID(name)
	return (id and ranks[id]) or ranks[name] or 0
end

-- 포에버: { 트리별 점수 }, 가장 많은 트리 key, 곰 여부, 신성 충격 여부
--  트리별 점수는 1.60.1 특성 칸 표(TalentBuilds: 칸 번호 → 트리)로 먼저 센다 → 새 특성도 정확
--  (예전 아이콘 목록은 1.60.1 이전 계산기 기준이라 새 잠행 특성을 못 세서, 잠행 38점인데 암살로 판단한 적이 있다)
local function ForeverTree(class)
	local ranks = TraitRanks()
	if not ranks then return end
	local T = ns.Talents
	local pts = T and T.TreePoints and T.TreePoints(class)
	if not pts then
		local map = TreeMap(class)
		if not map then return end
		pts = { 0, 0, 0 }
		for icon, r in pairs(ranks) do
			local t = map[icon]
			if t then pts[t] = pts[t] + r end
		end
	end
	local best, bestN = nil, 0
	for t = 1, 3 do if pts[t] > bestN then best, bestN = t, pts[t] end end
	if not best then return end
	local key = TABS[class][best]
	if class == "DRUID" and key == "feral" then
		local bear = 0
		for _, nm in ipairs(BEAR_TALENTS) do bear = bear + RankOf(ranks, nm) end
		if bear >= 3 then key = "guardian" end
	end
	local shock = class == "PALADIN" and RankOf(ranks, HOLY_SHOCK) > 0
	return key, pts, shock
end
M.ForeverTree = ForeverTree

local specCache = { at = -100 }
function M:Spec()
	local _, class = UnitClass("player")
	local key = Ink.cdb and Ink.cdb.scoreSpec
	if key and W[class .. ":" .. key] then return class, key end
	local now = GetTime()
	if specCache.class == class and now - specCache.at < 10 then return class, specCache.spec end
	local spec, shock
	if FOREVER then
		local ok, k, pts, sh = pcall(ForeverTree, class)
		if ok and k then spec, shock = k, sh; specCache.pts = pts end
	end
	if not spec and GetTalentTabInfo and TABS[class] then
		local best, bestN = nil, 0
		for t = 1, 3 do
			local a, b, c, d, e = GetTalentTabInfo(t)
			-- 클라이언트마다 반환 순서가 달라서, 숫자 중 포인트로 보이는 값을 쓴다
			local n = (type(c) == "number" and c) or (type(e) == "number" and e) or 0
			if n > bestN then best, bestN = TABS[class][t], n end
		end
		spec = best
	end
	-- 특성을 못 읽으면: 이 특성 묶음에서 고른 특성 가이드 빌드(예: ROGUE:subtlety)를 따른다
	if not spec and FOREVER and Ink.cdb and type(Ink.cdb.talentBuild) == "string" then
		local c, k = Ink.cdb.talentBuild:match("^(%u+):(%a+)")
		if c == class and k and W[class .. ":" .. k] then spec = k end
	end
	if not spec and FOREVER and ns.Talents and ns.Talents.GuessSpec then
		local ok, g = pcall(ns.Talents.GuessSpec, ns.Talents)
		if ok and g and W[class .. ":" .. g] then spec = g end
	end
	if not spec and GetSpecialization and GetSpecializationInfo then
		local i = GetSpecialization()
		local id = i and GetSpecializationInfo(i)
		if id and SPEC_ID[id] then spec = SPEC_ID[id] end
	end
	spec = spec or DEFAULT[class]
	specCache.class, specCache.spec, specCache.shock, specCache.at = class, spec, shock, now
	return class, spec
end

function M:ResetSpec() specCache.at = -100 end

function M:Mode()
	return (Ink.cdb and Ink.cdb.scoreMode) or "pve"
end

-- 지금 적중 % (장비 등급 + 근접은 특성 · 효과 보정). 주문 적중은 장비분만 (클라이언트마다 보정 함수 단위가 달라서)
local function CurHit(spell)
	local v = 0
	if GetCombatRatingBonus then
		local best = 0
		for _, cr in ipairs(spell and { CR_HIT_SPELL or 8, CR_HIT_MELEE or 6 } or { CR_HIT_MELEE or 6 }) do
			local ok, p = pcall(GetCombatRatingBonus, cr)
			p = ok and plain(p)
			if type(p) == "number" and p > best then best = p end
		end
		v = v + best
	end
	if not spell and GetHitModifier then
		local ok, p = pcall(GetHitModifier)
		p = ok and plain(p)
		if type(p) == "number" and p > 0 and p < 15 then v = v + p end
	end
	return v
end

-- 적중 상한: PvE 는 보스 상대 (근접 8% · 주문 17%) · PvP · 육성은 같은 레벨 상대 (근접 5% · 주문 4%)
--  아이템마다 "그 칸 장비를 뺐을 때의 적중"을 기준으로 상한까지 남은 만큼만 제값, 넘는 부분은 조금만 친다.
--  (예전엔 지금 적중이 상한을 넘었는지만 봐서, 적중 장비를 끼면 그 장비의 적중이 깎여
--   방금 벗은 장비가 더 좋아 보이고 → 바꾸면 다시 반대가 되는 반복이 생겼다)
--  쌍수(도적 · 분노 전사)는 상한을 넘어도 흰 공격 빗나감이 줄어서 넘친 적중도 절반은 쳐준다
local function HitCap(class, spec, prof)
	local spell = SPELL_HIT[class] or SPELL_HIT[(class or "") .. ":" .. (spec or "")]
	return prof == "pve" and (spell and 17 or 8) or (spell and 4 or 5), spell and true or false
end
local DW_SPEC = { ["ROGUE:assassination"] = true, ["ROGUE:combat"] = true, ["ROGUE:subtlety"] = true, ["WARRIOR:fury"] = true }
local HIT_SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
	INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
	INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
	INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
	INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
	INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
M.HIT_SLOTS = HIT_SLOTS

-- 가중치 만들기: 특성 표 → 적중 상한 (기준마다) → PvP · 육성이면 그 기준 가중치
--  기준(prof): "pve" 레이드 · "pvp" · "lvl" 육성(레벨업)
local profCache = { pvp = {}, lvl = {} }
local function Build(class, spec, wkey, prof)
	local w = W[wkey]
	if not w then return end
	local sig = ""                                -- 적중 상한은 아이템마다 M:Score 에서 (HitRoom)
	local sk = wkey:match(":(.+)$")
	if prof == "pvp" then
		profCache.pvp[w] = profCache.pvp[w] or PvP(w, class, sk)
		w = profCache.pvp[w]
	elseif prof == "lvl" then
		profCache.lvl[w] = profCache.lvl[w] or Lvl(w, class, sk)
		w = profCache.lvl[w]
	end
	return w, wkey .. sig .. "#" .. prof
end

-- 지금 기준: 점수 방식이 PvP 면 PvP, 아니면 만렙 전엔 육성 · 만렙이면 PvE(레이드)
function M:Profile()
	if self:Mode() == "pvp" then return "pvp" end
	if (UnitLevel("player") or 60) < 60 then return "lvl" end
	return "pve"
end

local function WKey(class, spec)
	local wkey = (class or "") .. ":" .. (spec or "")
	if class == "PALADIN" and spec == "ret" and specCache.shock and not (Ink.cdb and Ink.cdb.scoreSpec) then wkey = "PALADIN:retshock" end
	return wkey
end

local weightSig = ""
function M:Weights()
	local class, spec = self:Spec()
	local prof = self:Profile()
	local w, sig = Build(class, spec, WKey(class, spec), prof)
	if not w then return end
	weightSig = sig
	return w, class, spec, prof
end

-- 특성 뒤에 "#pvp" · "#pve" · "#lvl" 을 붙이면 그 기준으로 (BIS 판 보기: PvP · PvE · 육성)
local function SplitProfile(spec)
	if type(spec) == "string" then
		local base, prof = spec:match("^(.-)#(%a+)$")
		if base and (prof == "pvp" or prof == "pve" or prof == "lvl") then return base, prof end
	end
	return spec, nil
end
M.SplitProfile = SplitProfile
M.SplitPvP = function(spec) local b, p = SplitProfile(spec) return b, p == "pvp" end

function M:WeightsFor(spec)
	local prof
	spec, prof = SplitProfile(spec)
	local class, cur = self:Spec()
	if (not spec or spec == "" or spec == cur) and not prof then
		local w = self:Weights()
		return w, weightSig
	end
	if not spec or spec == "" then spec = cur end
	local wkey = spec == cur and WKey(class, spec) or ((class or "") .. ":" .. spec)
	return Build(class, spec, wkey, prof or self:Profile())
end

function M:ProfileName()
	local _, class, spec = self:Weights()
	local name = SPEC_NAME[spec or ""] or ""
	if class == "PALADIN" and spec == "ret" and specCache.shock then name = name .. "(신성 충격)" end
	if class == "DRUID" and spec == "guardian" then name = "야성(곰)" end
	local prof = self:Profile()
	return name .. " " .. (UnitClass("player") or "") .. " · " .. (prof == "pvp" and "PvP" or (prof == "lvl" and "육성" or "PvE"))
end

-------------------------------------------------------------------------------
-- 툴팁 읽기: 못 쓰는 장비 / 요구 레벨 / 장착 효과(적중 · 치명 · 공격력 · 주문력 …)
-------------------------------------------------------------------------------
local LEVEL_PAT
local function LevelPattern()
	if LEVEL_PAT == nil then
		LEVEL_PAT = ITEM_MIN_LEVEL and ("^" .. ITEM_MIN_LEVEL:gsub("%%d", "(%%d+)") .. "$") or false
	end
	return LEVEL_PAT
end

-- 직업별로 무기 전문가에게 배워서 쓸 수 있는 무기 (아이템 무기 종류 번호) · 워크래프트 태번 포에버 표
--  0 한손 도끼 · 1 양손 도끼 · 2 활 · 3 총 · 4 한손 둔기 · 5 양손 둔기 · 6 장창 · 7 한손 도검 · 8 양손 도검
--  10 지팡이 · 13 장착 무기 · 15 단검 · 16 투척 무기 · 18 석궁 · 19 마법봉
local function Set(...) local t = {} for _, v in ipairs({ ... }) do t[v] = true end return t end
local WEAPON_OK = {
	WARRIOR = Set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18),
	PALADIN = Set(0, 1, 4, 5, 6, 7, 8),
	HUNTER = Set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18),
	ROGUE = Set(0, 2, 3, 4, 7, 13, 15, 16, 18),
	PRIEST = Set(4, 10, 15, 19),
	SHAMAN = Set(0, 1, 4, 5, 10, 13, 15),
	MAGE = Set(7, 10, 15, 19),
	WARLOCK = Set(7, 10, 15, 19),
	DRUID = Set(4, 5, 6, 10, 13, 15),
}
ns.WEAPON_OK = WEAPON_OK
-- 이 무기 종류를 내 직업이 배워서 쓸 수 있나 (nil = 무기가 아님)
local function CanLearnWeapon(link)
	local _, _, _, _, _, classID, subID = GetItemInfoInstant(link)
	if classID ~= 2 then return nil end
	local _, cls = UnitClass("player")
	return (WEAPON_OK[cls] or {})[subID] and true or false, subID
end
M.CanLearnWeapon = CanLearnWeapon

local function IsRed(c)
	return c and c.r and c.r > 0.95 and c.g < 0.2 and c.b < 0.2
end

-------------------------------------------------------------------------------
-- 착용 · 사용 · 적중 시 효과 문장 읽기
--  포에버는 클래식 장비의 능력치형 착용 효과(전투력 +40, 적중 +1% …)를 대부분 초록 능력치 줄로 바꿨다 (GetItemStats).
--  남은 착용 효과(게임 자료 861개 아이템, 2026-11-16 추출)는 아래 종류로 읽는다:
--   능력치 문장 · 지역 / 상태 조건 문장 · 파티 오라 · 발동(확률) · 사용 효과(장신구) · 이동 속도 · 은신 · 군중 제어 저항 ·
--   소환수 강화 · 반사 피해 · 위협 수준 · 직업 주문 강화(직업 전용 장비)
--  사실만 기억해 두고(ReadTooltip), 점수는 기준(PvE · PvP · 육성)마다 따로 계산한다 (EffectPoints).
-------------------------------------------------------------------------------
-- 능력치 문장 (위에서부터 먼저 맞는 것) · { 한글, 영어, 키, % 단위 }
local STAT_PATS = {
	{ "변신 상태일 때 전투력", "in cat, bear", "fap" },
	{ "원거리 전투력", "ranged attack power", "rap" },
	{ "전투력", "attack power", "ap" },
	{ "주문 극대화", "spell critical", "scrit", true },
	{ "극대화율", "critical strike", "crit", true },
	{ "치명타", "critical strike", "crit", true },
	{ "주문의 적중", "hit with spells", "shit", true },
	{ "주문 적중", "spell hit", "shit", true },
	{ "적중", "chance to hit", "hit", true },
	{ "숙련", "expertise", "exp", true },
	{ "피해와 치유", "damage and healing", "sp" },
	{ "치유량", "healing done", "heal" },
	{ "주문 및 효과에 의한 피해", "damage done by spells", "sdmg" },
	{ "주문 및 효과에 의한 공격력", "spell damage", "sdmg" },
	{ "주문과 효과의 피해", "spell damage", "sdmg" },
	{ "회피", "dodge", "dodge", true },
	{ "무기 막기", "parry", "parry", true },
	{ "방패로 공격을 막을", "block attacks", "block", true },
	{ "방패 막기 확률", "chance to block", "block", true },
	{ "피해 방어량", "block value", "bv" },
	{ "방어 숙련", "defense", "def" },
	{ "방어도", "armor", "armor" },
	{ "주문 시전 속도", "casting speed", "haste", true },
	{ "공격 속도", "attack speed", "haste", true },
	{ "모든 능력치", "all stats", "all" },
	{ "정신력", "spirit", "spi" },
	{ "지능", "intellect", "int" },
	{ "민첩", "agility", "agi" },
	{ "체력", "stamina", "sta" },
	{ "힘", "strength", "str" },
}
M.STAT_PATS = STAT_PATS
local SCHOOLS = { { "비전", "arcane" }, { "화염", "fire" }, { "냉기", "frost" }, { "자연", "nature" }, { "암흑", "shadow" }, { "신성", "holy" } }
local WEAPON_SKILL = { "단검", "도검", "도끼", "둔기", "장착 무기", "장창", "지팡이", "활", "총", "석궁", "양손" }

local function Num(t)
	return tonumber(t:match("(%d+%.?%d*)%%")) or tonumber(t:match("([%d%.]+)만큼")) or tonumber(t:match("%+%s*(%d+%.?%d*)"))
		or tonumber(t:match("(%d+%.?%d*)"))
end

-- 문장 하나에서 능력치 하나 (키, 값) · 감소 문장은 버린다 (단, 주문 관통은 "저항력을 … 감소")
local function StatOf(t)
	local low = t:lower()
	if t:find("마법 저항력을 [%d%.]+만큼 관통") or t:find("저항력을 관통") or t:find("주문 관통") or (t:find("대상의") and t:find("저항력을") and t:find("감소"))
		or low:find("spell penetration") then
		return "spen", Num(t)
	end
	if (t:find("매초마다") or t:find("매 초마다")) and t:find("마나") then return "mp5", (Num(t) or 0) * 5 end
	if t:find("5초마다") or t:find("5초 마다") or low:find("per 5") or low:find("every 5 sec") then
		if t:find("마나") or low:find("mana") then return "mp5", Num(t:gsub("5초", "")) end
		if t:find("생명력") or low:find("health") then return "hp5", Num(t:gsub("5초", "")) end
	end
	local neg = t:find("감소") or t:find("걸리는") or t:find("받는") or low:find("decreas") or low:find("reduc")
	if neg then return nil end
	if not (t:find("증가") or t:find("향상") or t:find("%+") or low:find("increas") or low:find("improv")) then return nil end
	-- 계열 주문 공격력 ("화염 주문과 효과에 의한 공격력이 최대 N")
	if t:find("주문") and (t:find("공격력") or t:find("피해")) and not t:find("치유") then
		for _, sc in ipairs(SCHOOLS) do
			if t:find(sc[1] .. "%s*주문") or low:find(sc[2] .. " spells", 1, true) then return "sch_" .. sc[2], Num(t) end
		end
	end
	-- 무기 숙련도 (+N) · 자물쇠 따기 · 낚시 같은 전문 기술은 빼고
	if t:find("숙련도") and not t:find("방어") then
		for _, w in ipairs(WEAPON_SKILL) do
			if t:find(w, 1, true) then return "wskill", Num(t) end
		end
		return nil
	end
	for _, e in ipairs(STAT_PATS) do
		if t:find(e[1], 1, true) or low:find(e[2], 1, true) then
			local n = e[4] and tonumber(t:match("(%d+%.?%d*)%%")) or Num(t)
			if e[4] and not t:find("%%") then n = nil end
			if n then return e[3], n end
			return nil
		end
	end
end
M.StatOf = StatOf

-- 특정 종족 상대로만 ("악마에 대한 전투력이 21만큼 증가") · 육성 중 그 종족을 만나는 비율만큼만 친다
--  예전엔 이걸 일반 전투력으로 쳐서, 악마 상대 전투력 21 장신구가 전투력 · 적중 장신구보다 위("최고")에 올라갔다
local VERSUS = {
	{ "언데드", 0.2 }, { "인간형", 0.25 }, { "야수", 0.25 }, { "악마", 0.12 }, { "정령", 0.12 }, { "용족", 0.08 }, { "거인", 0.08 },
	{ "undead", 0.2 }, { "humanoid", 0.25 }, { "beast", 0.25 }, { "demon", 0.12 }, { "elemental", 0.12 }, { "dragonkin", 0.08 }, { "giant", 0.08 },
}
local function Versus(t)
	local low = t:lower()
	if not (t:find("에 대한") or t:find("에게 주는") or t:find("상대") or low:find("against") or low:find("versus")) then return nil end
	for _, v in ipairs(VERSUS) do
		if t:find(v[1], 1, true) or low:find(v[1], 1, true) then return v[2] end
	end
end
M.Versus = Versus

-- 지역 · 상태 조건 (그때만 켜지는 효과는 일부만 친다)
local function Condition(t)
	local vs = Versus(t)
	if vs then return vs end
	if t:find("지역에서") or t:find("숲 및 초원") or t:find("숲과 초원") or t:find("에서는") then return 0.25 end
	if t:find("변신 상태일 때") then return 1 end -- 야성 전투력 (드루이드는 늘 변신해서 싸운다)
	if t:find("활성화된 동안") or t:find("걸리면") or t:find("상태일 때") or t:find("체력이 %d+%%") then return 0.5 end
	return 1
end

local function Sentences(t)
	local out = {}
	for raw in (t .. " "):gmatch("(.-%.)%s") do
		local part = raw:gsub("^%s+", "")
		if part ~= "" then out[#out + 1] = part end
	end
	if #out == 0 then out[1] = t end
	return out
end

-- 효과 한 줄 → r (effects · utils · procs · uses)
local PROC_WORDS = { "확률로", "일정 확률", "공격 시", "적중 시", "시전 시", "가격 당했을 때", "가격당했을 때", "공격을 받을 때", "공격을 받으면",
	"성공했을 때", "했을 경우", "성공하면", "막기에 성공", "적중 당했을 때", "자동 공격이", "의 추가", "chance on hit", "when struck" }
local function IsProc(t)
	for _, w in ipairs(PROC_WORDS) do if t:find(w, 1, true) then return true end end
	return false
end

local function ParseProc(t, r, kind)
	local p = { chance = tonumber(t:match("(%d+%.?%d*)%%의 확률")) }
	local extra = t:find("추가 공격") or t:find("추가로 %d* ?회 공격") or t:find("회의 추가")
	-- 확률 없이 매번 ("근접 공격 시 N의 추가 화염 피해" · "모든 원거리 자동 공격이 …") — 착용 효과 줄만
	--  "발동 효과"(적중 시 일정 확률) 줄은 확률이 안 적혀 있어도 매번이 아니다
	--  (도리깨 검 "다음 근접 공격 시 1회의 추가 공격" 이 "의 추가"에 걸려 매번 추가 공격으로 쳐서 점수가 5배로 뛰었다)
	if not p.chance and kind ~= "proc" and not extra and not t:find("일정 확률") and (t:find("의 추가") or t:find("자동 공격이")) then p.chance = 100 end
	-- 확률이 안 적힌 적중 시 효과: 분당 1회쯤 (무기 속도로 한 번 칠 때 확률을 구한다)
	if not p.chance then p.ppm = 1 end
	-- 특정 지역에서만 ("악몽의 영향을 받는 지역 바깥에서는 효과를 발휘하지 않습니다")
	p.cond = (t:find("지역 바깥에서는") or t:find("지역에서만") or t:find("에서는 효과를 발휘하지")) and 0.25 or 1
	local defensive = t:find("가격 당했을 때") or t:find("가격당했을 때") or t:find("공격을 받") or t:find("공격자") or t:find("막기에 성공") or t:find("적중 당했을 때")
	if extra then
		p.kind, p.n = "extra", tonumber(t:match("(%d+)회")) or 1
	elseif t:find("초 동안") and not defensive then
		local body = t:gsub("^.-초 동안", "")
		body = body:match("^(.-%.)%s") or body -- 첫 문장만 (뒤의 "…영향을 받는 지역 바깥에서는" 같은 조건 문장 빼고)
		local k, n = StatOf(body)
		if k and n then p.kind, p.stat, p.n, p.dur = "buff", k, n, tonumber(t:match("(%d+)초 동안")) end
	end
	if not p.kind then
		local lo, hi = t:match("(%d+)%s*~%s*(%d+)의 [가-힣 ]-피해")
		local d = (lo and (tonumber(lo) + tonumber(hi)) / 2) or tonumber(t:match("(%d+)의 [가-힣 ]-피해")) or tonumber(t:match("(%d+)의 추가"))
		if d and not defensive then
			p.kind, p.n = "dmg", d
			p.spell = (t:find("주문") and (t:find("시전") or t:find("적중하여"))) and true or nil
		elseif t:find("마나를 회복") then
			p.kind, p.n = "mana", tonumber(t:match("(%d+)의 마나")) or 0
		elseif defensive then
			p.kind = "def"
		end
	end
	if p.kind then r.procs[#r.procs + 1] = p return true end
	return false
end

local function ParseUtility(t, r, cond)
	local function U(kind, v) r.utils[#r.utils + 1] = { kind, (v or 1) * cond } end
	if t:find("은신 감지") then U("detect", Num(t) or 1) return true end
	if t:find("은신") and (t:find("증가") or t:find("효과가")) and not t:find("감소") then U("stealth", Num(t) or 1) return true end
	if t:find("탈것") and t:find("속도") then U("mount", Num(t) or 0) return true end
	if t:find("이동") and t:find("속도") and t:find("증가") then U("speed", Num(t) or 3) return true end
	if t:find("자신에게 걸리는") or (t:find("지속시간이") and t:find("감소")) or t:find("면역") then U("ccres", Num(t) or 5) return true end
	if t:find("소환수의") then U("pet", Num(t) or 3) return true end
	if t:find("공격자에게") then U("reflect", Num(t) or 0) return true end
	if t:find("위협 수준") then U(t:find("감소") and "threat-" or "threat+", Num(t) or 0) return true end
	if t:find("전투장") or t:find("검투장") then U("pvpdr", Num(t) or 0) return true end
	if t:find("저항력") and t:find("증가") then U("res", Num(t) or 0) return true end
	return false
end

local function ParseLine(t, kind, r, classItem)
	t = t:gsub("^[^:]*:%s*", "", 1)
	if kind == "use" then
		local dur = tonumber(t:match("(%d+)초 동안")) or tonumber(t:lower():match("for (%d+) sec"))
		local cd = tonumber(t:match("(%d+)분 재사용")) or tonumber(t:match("재사용 대기시간[^%d]*(%d+)분"))
		cd = cd and cd * 60 or tonumber(t:match("(%d+)초 재사용")) or 120
		if dur then
			local body = t:gsub("^.-초 동안", "")
			local k, n = StatOf(body)
			if k and n then r.uses[#r.uses + 1] = { stat = k, n = n, dur = dur, cd = cd } return end
		end
		return
	end
	local sents = Sentences(t)
	local first = sents[1]
	local function ClassMod()
		if classItem and (first:find("증가") or first:find("감소") or first:find("방지") or first:find("받지 않") or first:find("단축")
			or first:find("되돌려") or first:find("추가로 생성") or first:find("치유합니다")) then
			r.utils[#r.utils + 1] = { "classmod", 1 }
		end
	end
	if kind == "proc" or IsProc(t) then
		if not ParseProc(t, r, kind) then ClassMod() end
		return
	end
	local cond = Condition(first)
	-- 파티 오라: 나에게도 걸린다 ("주위 X미터 반경에 있는 모든 파티원의 …")
	local k, n = StatOf(first)
	if k and n then
		if k == "all" then
			for _, s in ipairs({ "str", "agi", "sta", "int", "spi" }) do r.effects[s] = (r.effects[s] or 0) + n * cond end
		else
			r.effects[k] = (r.effects[k] or 0) + n * cond
		end
		-- 포에버 지형 보너스 ("숲 및 초원 지역에서는 효과가 3배로 증가합니다"): 늘어나는 몫은 그 지역에 있는 동안만 → 30%
		local mult = k ~= "all" and t:match("효과가%s*(%d+)배")
		if mult and (t:find("지역에서는") or t:find("지역에서")) and tonumber(mult) and tonumber(mult) > 1 then
			r.effects[k] = (r.effects[k] or 0) + n * cond * (tonumber(mult) - 1) * 0.3
		end
		-- "…공격력이 N만큼, 방어도가 N만큼" 같이 한 문장에 둘: 쉼표 뒤를 한 번 더
		local rest = first:match("만큼,%s*(.+)$")
		if rest then
			local k2, n2 = StatOf(rest)
			if k2 and n2 and k2 ~= "all" then r.effects[k2] = (r.effects[k2] or 0) + n2 * cond end
		end
		return
	end
	if ParseUtility(first, r, cond) then return end
	-- 직업 전용 장비의 직업 주문 강화 ("일제 사격의 공격력이 N%만큼 증가" 등)
	ClassMod()
end
M.ParseLine = ParseLine

-- 툴팁 줄: 못 쓰면 "no", 레벨이 모자라면 요구 레벨, 장착 효과 능력치
local tipCache = {}
local PCT_KEYS = { "hit", "crit", "shit", "scrit", "haste", "exp", "dodge", "parry", "block" }
-- 아이템 정보가 게임에 들어와 있나 (번호만 보고 판단 · 서버에 묻지 않음)
local function ItemCached(link)
	if not (C_Item and C_Item.IsItemDataCachedByID) then return true end
	local id = GetItemInfoInstant(link)
	if not id then return true end
	local ok, c = pcall(C_Item.IsItemDataCachedByID, id)
	return not ok or c ~= false
end
M.ItemCached = ItemCached
local function ReadTooltip(link)
	local c = tipCache[link]
	if c then return c end
	local r = { effects = {}, pcts = {}, utils = {}, procs = {}, uses = {} }
	if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then r.complete = true return r end
	-- 정보가 없는 아이템의 툴팁을 만들면 게임이 서버에 그 아이템을 묻는다.
	--  BIS 순위처럼 수백 개를 훑을 때 그렇게 되면 요청이 폭주해서 착용 중인 장비 정보까지 밀려났다
	--  (툴팁 착용 대비가 100% ↔ 32% 로 깜빡이고 비교 툴팁이 "아이템 정보 검색"으로 바뀌던 문제)
	if not ItemCached(link) then M.missed = true return r end
	local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
	if not ok or not data or not data.lines then return r end
	-- 아이템 정보가 아직 안 왔으면 (줄이 거의 없음) 기억하지 않는다
	local complete = #data.lines >= 2 and GetItemInfo(link) ~= nil
	local lp = LevelPattern()
	local onEquip = ITEM_SPELL_TRIGGER_ONEQUIP or "착용 효과:"
	local onUse = ITEM_SPELL_TRIGGER_ONUSE or "사용 효과:"
	local onProc = ITEM_SPELL_TRIGGER_ONPROC or "적중 시:"
	local classLine = ITEM_CLASSES_ALLOWED and ITEM_CLASSES_ALLOWED:gsub("%%s", ""):gsub("[:%s]+$", "") or "직업"
	local classItem = false
	for i2, line in ipairs(data.lines) do
		local t2 = plain(line.leftText)
		if i2 > 1 and type(t2) == "string" and t2:find(classLine, 1, true) == 1 then classItem = true end
	end
	-- 아직 안 배운 무기 종류는 빨간 줄로 나오지만, 무기 전문가에게 배우면 쓸 수 있는 종류면 못 쓰는 걸로 치지 않는다
	local learnable, subID = CanLearnWeapon(link)
	local subName = subID and GetItemSubClassInfo and GetItemSubClassInfo(2, subID)
	-- 세트 효과 줄 ("(5) 세트 효과: … 치명타 및 극대화율이 20초 동안 2%만큼 증가" · 갖춘 세트는 "세트 효과: …")
	--  아이템 자체 능력치가 아니다. 예전엔 이 줄의 % 를 아이템의 치명타로 읽어서
	--  데피아즈단 집행자의 어깨덧대(치명타 0.5%)가 치명타 2% 로 계산돼 PvP 계급 견장보다 위로 올라갔다
	local setPrefix = (type(ITEM_SET_BONUS) == "string" and ITEM_SET_BONUS:gsub("%%s.*$", ""):gsub("%s+$", "")) or "세트 효과:"
	local function SetLine(t)
		return t:find("^%s*%(%d+%)") or t:find(setPrefix, 1, true) or t:find("세트 효과", 1, true) or t:lower():find("^%s*set:")
	end
	local function SkillLine(t)
		return learnable and type(t) == "string" and subName and (t == subName or t:find(subName, 1, true))
	end
	for i, line in ipairs(data.lines) do
		local t = plain(line.leftText)
		if i > 1 and type(t) == "string" then
			local rt = plain(line.rightText)
			if IsRed(line.leftColor) then
				local lv = lp and tonumber(t:match(lp))
				if lv then r.level = lv
				elseif SkillLine(t) then r.skill = true
				elseif not (DURABILITY_TEMPLATE and t:find(DURABILITY_TEMPLATE:gsub("%%d", "%%d+"):gsub("%%s", ".-"))) then
					r.no = true
				end
			end
			if type(rt) == "string" and IsRed(line.rightColor) then
				if SkillLine(rt) then r.skill = true else r.no = true end
			end
			-- 무기 속도 ("속도 2.70") · 적중 시 효과 확률 계산용
			if type(rt) == "string" and not r.speed and (rt:find("속도", 1, true) or rt:lower():find("speed", 1, true)) then
				local sp = rt:match("(%d+[%.,]%d+)")
				r.speed = sp and tonumber((sp:gsub(",", "."))) or nil
			end
			if t:find(onEquip, 1, true) == 1 then pcall(ParseLine, t, "equip", r, classItem)
			elseif t:find(onUse, 1, true) == 1 then pcall(ParseLine, t, "use", r, classItem)
			elseif t:find(onProc, 1, true) == 1 then pcall(ParseLine, t, "proc", r, classItem)
			elseif t:find("%%") and not SetLine(t) then
				-- 포에버 능력치 줄의 % ("적중률 0.3%") → 등급을 % 로 바꿀 때 그대로 쓴다
				local n = tonumber(t:match("(%d+%.?%d*)%%"))
				if n then
					local lo = t:lower()
					local key = (t:find("주문.-적중") or lo:find("spell.-hit")) and "shit"
						or ((t:find("주문.-치명") or t:find("극대화")) and not t:find("치명타 및") or lo:find("spell.-crit")) and "scrit"
						or (t:find("적중") or lo:find("hit")) and "hit"
						or (t:find("치명") or lo:find("crit")) and "crit"
						or (t:find("가속") or lo:find("haste")) and "haste"
						or (t:find("숙련") or lo:find("expertise")) and "exp"
						or (t:find("회피") or lo:find("dodge")) and "dodge"
						or (t:find("무기 막기") or lo:find("parry")) and "parry"
						or (t:find("방패 막기") or lo:find("block")) and "block"
					if key and not r.pcts[key] then r.pcts[key] = n end
				end
			end
		end
	end
	-- 착용 효과 문장에 % 로 적힌 능력치 ("치명타 및 극대화율이 0.5%만큼 증가")가 곧 그 아이템의 % 값
	--  (GetItemStats 가 같은 능력치를 등급 수로 줄 때 % 로 바꾸는 기준)
	for _, k in ipairs(PCT_KEYS) do
		if r.pcts[k] == nil and type(r.effects[k]) == "number" then r.pcts[k] = r.effects[k] end
	end
	r.complete = complete
	if complete then tipCache[link] = r else M.missed = true end
	return r
end

-- 내 캐릭터가 쓸 수 있는 장비인가 (빨간 줄 없음 · 레벨만 모자란 건 쓸 수 있다고 본다)
function M:Usable(link)
	return not ReadTooltip(link).no
end

-- 무기 전문가에게 무기 기술을 배워야 쓸 수 있는 장비인가
function M:NeedsSkill(link)
	return ReadTooltip(link).skill == true
end

-------------------------------------------------------------------------------
-- 점수
-------------------------------------------------------------------------------
local RANGED = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
local OFFHAND_FACTOR = 0.5

local scoreCache = {}
-- 등급 → % (내 레벨 기준)
RATING_IDX = {
	hit = CR_HIT_MELEE or 6, crit = CR_CRIT_MELEE or 9, shit = CR_HIT_SPELL or 8,
	scrit = CR_CRIT_SPELL or 11, haste = CR_HASTE_MELEE or 18,
	-- 숙련 · 회피 · 무기 막기 · 방패 막기도 등급 → % (예전엔 등급 1점을 1% 로 쳐서 크게 부풀었다)
	exp = CR_EXPERTISE or 24, dodge = CR_DODGE or 3, parry = CR_PARRY or 4, block = CR_BLOCK or 5,
}
RatingPct = function(cr, v)
	if v ~= math.floor(v) then return v end
	if GetCombatRatingBonusForCombatRatingValue then
		local ok, p = pcall(GetCombatRatingBonusForCombatRatingValue, cr, v)
		p = ok and plain(p)
		if type(p) == "number" and p >= 0 and p < v + 1 then return p end
	end
	return v > 5 and v / 14 or v
end

-- 주장비 무기 종류: 잠행은 매복 · 뒤치기가 주장비 단검이어야 써져서 단검이 아니면 크게 깎고,
--  암살도 뒤치기 위주라 단검을 먼저 (깎는 폭은 작게) · 보조장비 · 전투 특성은 그대로
--  (예전엔 특성 가중치만 봐서 잠행 BIS 주장비에 도검이 1등으로 떴다)
--  단검을 고집하지 않는 경우 (설정 "도적 주장비 단검": 자동 · 항상 단검 · 상관없음)
--   · 과다출혈을 배웠다 (뒤치기 · 매복 대신 과다출혈로 기력을 쓰는 빌드는 무기 종류 상관없음)
--   · 특성 가이드에서 그 보기(PvP · PvE · 육성)의 빌드를 과다출혈 빌드로 골라 뒀다 (아직 안 찍었어도 계획대로)
local MH_DAGGER = { ["ROGUE:subtlety"] = 0.3, ["ROGUE:assassination"] = 0.6 }
M.MH_DAGGER = MH_DAGGER
local MH_LOC = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_2HWEAPON = true }
local HEMO = { node = 105748, spells = { 16511, 17347, 17348 }, at = -10, known = false }
local function KnowsHemo()
	local now = GetTime()
	if now - HEMO.at < 5 then return HEMO.known end
	HEMO.at = now
	local k = false
	for _, id in ipairs(HEMO.spells) do
		if IsPlayerSpell then
			local ok, v = pcall(IsPlayerSpell, id)
			if ok and v then k = true break end
		end
	end
	if not k and C_Traits and C_Traits.GetNodeInfo then
		local T = Ink.modules.Talents
		local cfg = T and T.ConfigID and T.ConfigID()
		if cfg then
			local ok, n = pcall(C_Traits.GetNodeInfo, cfg, HEMO.node)
			if ok and n and ((n.currentRank or n.ranksPurchased or 0) > 0) then k = true end
		end
	end
	HEMO.known = k
	return k
end
local function PlanHemo(prof, spec)
	local ck = (prof or "") .. ":" .. (spec or "")
	local c = HEMO.plan and HEMO.plan[ck]
	local now = GetTime()
	if c and now - c[2] < 2 then return c[1] end
	local r = false
	local T = Ink.modules.Talents
	if T and T.LoadBuilds then pcall(T.LoadBuilds) end
	local pick = Ink.cdb and Ink.cdb.talentPick and Ink.cdb.talentPick[prof or ""]
	if not pick and prof == "lvl" then pick = Ink.cdb and Ink.cdb.talentBuild end
	local b = pick and ns.TalentData and ns.TalentData.builds and ns.TalentData.builds[pick]
	if b and spec and b.spec and b.spec ~= spec then b = nil end   -- 다른 전문화 빌드를 골라 둔 건 이 보기와 상관없음
	for _, st in ipairs(b and b.steps or {}) do
		if st[8] == HEMO.node or st[6] == "Hemorrhage" then r = true break end
	end
	HEMO.plan = HEMO.plan or {}
	HEMO.plan[ck] = { r, now }
	return r
end
-- 단검을 고집하지 않는 까닭 (고집하면 nil)
function M:DaggerFree(prof, spec)
	local mode = Ink.db and Ink.db.mhDagger or "auto"
	if mode == "off" then return "설정: 상관없음" end
	if mode == "on" then return end
	if KnowsHemo() then return "과다출혈을 배워서" end
	if PlanHemo(prof or self:Profile(), spec) then return "특성 가이드의 과다출혈 빌드" end
end
function M:MainHandRule(spec)
	local base, prof = SplitProfile(spec)
	if base == "" then base = nil end
	local class, cur = self:Spec()
	local f = MH_DAGGER[(class or "") .. ":" .. (base or cur or "")]
	if not f then return end
	local why = self:DaggerFree(prof, base or cur)
	if why then return nil, why end
	return f
end

-- 착용 · 사용 · 발동 효과 점수 (기준마다)
--  단위(unit) = 그 특성 주 능력치 1점의 값 (민첩 · 힘 · 주문력 · 치유량 · 탱커 체력 중 큰 것)
--  이동 속도 · 은신 · 군중 제어 저항 같은 효용은 "주 능력치 몇 점어치"로 친다 (PvP · 육성에서 크게, 레이드에선 작게)
local UTIL = {
	--          레이드  PvP  육성   (값 1당 · 단위 배수)
	speed    = { 0.15, 1.5, 1.2 },  -- 이동 속도 %
	mount    = { 0,    0.1, 0.3 },  -- 탈것 속도 %
	stealth  = { 0.5,  3,   1.5 },  -- 은신 수준 (도적 · 드루이드)
	detect   = { 0.2,  1,   0.2 },  -- 은신 감지
	ccres    = { 0.3,  1.5, 0.3 },  -- 군중 제어 저항 %
	pet      = { 2,    2,   2 },    -- 소환수 강화 % (사냥꾼 · 흑마법사)
	reflect  = { 0.05, 0.15, 0.25 }, -- 반사 피해 (점)
	["threat-"] = { 1, 0,   0 },    -- 위협 감소 % (딜러 레이드)
	["threat+"] = { 0, 0,   0 },
	pvpdr    = { 0,    3,   0 },    -- 전장 · 투기장 피해 감소 %
	res      = { 0.1,  0.3, 0.05 }, -- 모든 저항력 (점)
	classmod = { 8,    8,   8 },    -- 직업 전용 장비의 주문 강화 (한 줄당)
}
M.UTIL = UTIL
local PI = { pve = 1, pvp = 2, lvl = 3 }
local STEALTHY = { ROGUE = true, DRUID = true }
local PETS = { HUNTER = true, WARLOCK = true }
local TANK_SPEC = { ["WARRIOR:prot"] = true, ["PALADIN:prot"] = true, ["DRUID:guardian"] = true }

local function Unit(w)
	return math.max(w.agi or 0, w.str or 0, w.sp or 0, w.heal or 0, (w.sta or 0) >= 1 and w.sta or 0, 0.5)
end

local function EffectPoints(tip, w, prof, class, wkey)
	local pi = PI[prof] or 1
	local unit = Unit(w)
	local pts = 0
	local melee = (w.dps or 0) >= 5 or (w.rdps or 0) >= 5
	local apW = w.ap or ((w.str or 0) / 2) or 0
	local spW = math.max(w.sdmg or 0, w.sp or 0, w.heal or 0)
	-- 무기 숙련도: 1점 ≈ 적중 0.2%
	local ws = tip.effects.wskill
	if ws and melee then pts = pts + ws * 0.2 * (w.hit or 0) end
	-- 사용 효과 (장신구): 지속시간 / 재사용 대기시간 만큼 켜져 있다고 보고 평균 · 레벨업 중엔 덜 챙겨 쓴다
	local useEff = prof == "lvl" and 0.6 or (prof == "pvp" and 1.0 or 0.85)
	for _, u in ipairs(tip.uses) do
		local wt = w[u.stat] or (u.stat == "all" and unit) or 0
		pts = pts + u.n * math.min(1, u.dur / math.max(u.cd, u.dur)) * wt * useEff
	end
	-- 발동 효과
	for _, p in ipairs(tip.procs) do
		local before = pts
		-- 확률이 안 적힌 적중 시 효과 = 분당 p.ppm 회 → 한 번 칠 때 확률 = ppm × 무기 속도 / 60
		local chance = p.chance or (p.ppm and tip.speed and (p.ppm * tip.speed / 60 * 100)) or nil
		if p.kind == "extra" and melee then
			-- 추가 공격 1% ≈ 전투력 22 (레벨 60 근접 딜 기준)
			pts = pts + (chance or 1.5) * p.n * 22 * apW
		elseif p.kind == "dmg" then
			local ppm = p.chance and (p.chance / 100 * 25) or p.ppm or 1
			local dps = p.n * ppm / 60
			if p.spell or not melee then pts = pts + dps * 3 * spW else pts = pts + dps * 14 * apW end
		elseif p.kind == "buff" then
			pts = pts + p.n * 0.15 * (w[p.stat] or 0)
		elseif p.kind == "mana" then
			pts = pts + (p.n or 0) / 60 * 5 * (w.mp5 or 0) * 0.5
		elseif p.kind == "def" then
			pts = pts + ((prof == "lvl" or TANK_SPEC[wkey]) and 2 or 0.5) * unit
		end
		if (p.cond or 1) < 1 then pts = before + (pts - before) * p.cond end
	end
	-- 효용
	for _, u in ipairs(tip.utils) do
		local kind, v = u[1], u[2] or 0
		local row = UTIL[kind]
		if row then
			local ok = true
			if kind == "stealth" then ok = STEALTHY[class] end
			if kind == "pet" then ok = PETS[class] end
			if kind == "threat-" and TANK_SPEC[wkey] then ok = false end
			if ok then pts = pts + v * row[pi] * unit end
		end
	end
	return pts
end
M.EffectPoints = EffectPoints

-- 아이템 하나의 적중 % (툴팁의 % → 없으면 등급을 내 레벨 기준 % 로)
local function ItemHitPct(link, key)
	local v = ReadTooltip(link).pcts[key]
	if v == nil then
		local stats = GetItemStats(link)
		local r = stats and stats[K[key]]
		if r and r ~= 0 then v = RatingPct(RATING_IDX[key], r) end
	end
	return type(v) == "number" and v or 0
end
-- 이 아이템이 들어가면 빠질 장비의 적중 (그 아이템을 이미 끼고 있으면 자기 자신 · 반지 · 장신구는 적중 적은 쪽)
--  self = 그 칸에 끼고 있는 같은 아이템 번호 (있으면 그 장비의 적중을 뺀다)
local function SlotsFor(loc, asOffhand)
	local slots = HIT_SLOTS[loc]
	if loc == "INVTYPE_WEAPON" then slots = asOffhand and { 17 } or { 16 } end
	return slots
end
local function ReplacedHit(slots, key, selfId)
	if not slots then return 0 end
	local low
	for _, sl in ipairs(slots) do
		local el = GetInventoryItemLink("player", sl)
		if selfId then
			if el and GetItemInfoInstant(el) == selfId then return ItemHitPct(el, key) end
		else
			local h = el and ItemHitPct(el, key) or 0
			if not low or h < low then low = h end
		end
	end
	return low or 0
end
-- 상한까지 남은 적중 (그 칸 장비를 뺀 기준)
--  칸마다 0.5초 동안 기억 (BIS 판이 수천 개를 한꺼번에 매길 때) · 그 칸에 끼고 있는 아이템이면 자기 적중을 빼서 따로
local roomMemo, roomAt = {}, -10
local function HitRoom(link, loc, asOffhand, key, cap, spellCls)
	local now = GetTime and GetTime() or 0
	if now - roomAt > 0.5 then wipe(roomMemo); roomAt = now end
	local slots = SlotsFor(loc, asOffhand)
	local mk = (loc or "") .. (asOffhand and "#oh" or "") .. key .. cap
	local m = roomMemo[mk]
	if not m then
		local cur = CurHit(spellCls or key == "shit")
		m = { cur = cur, room = math.max(0, cap - math.max(0, cur - ReplacedHit(slots, key))), worn = {} }
		for _, sl in ipairs(slots or {}) do
			local el = GetInventoryItemLink("player", sl)
			local id = el and GetItemInfoInstant(el)
			if id then m.worn[id] = true end
		end
		roomMemo[mk] = m
	end
	local id = GetItemInfoInstant(link)
	if id and m.worn[id] then
		return math.max(0, cap - math.max(0, m.cur - ReplacedHit(slots, key, id)))
	end
	return m.room
end
M.HitRoom = HitRoom

-- spec: 다른 특성 기준으로 점수 (BIS · 던전 전리품에서 특성 아이콘을 눌렀을 때). 없으면 지금 내 특성
function M:Score(link, asOffhand, spec)
	if not link then return 0 end
	local w, sig
	if spec then w, sig = self:WeightsFor(spec) else w = self:Weights(); sig = weightSig end
	if not w then return end
	local loc = select(4, GetItemInfoInstant(link))
	-- 적중 상한 (칸 기준): 남은 적중이 점수에 들어가므로 기억 열쇠에도 넣는다
	local class = UnitClass and select(2, UnitClass("player"))
	local prof = (sig and sig:match("#(%a+)$")) or self:Profile()
	local wkey = sig and sig:match("^(%u+:%a+)") or ""
	local wspec = wkey:match(":(%a+)$")
	local cap, spellCls = HitCap(class, wspec, prof)
	local roomH = HitRoom(link, loc, asOffhand, "hit", cap, spellCls)
	local roomS = HitRoom(link, loc, asOffhand, "shit", spellCls and cap or (prof == "pve" and 17 or 4), true)
	local overF = DW_SPEC[wkey] and 0.5 or 0.15
	local mhf = (not asOffhand and MH_LOC[loc]) and self:MainHandRule(spec) or nil
	local key = link .. (asOffhand and "#oh" or "") .. self:Mode() .. sig .. string.format("#r%.1f/%.1f", roomH, roomS) .. (mhf and ("#d" .. mhf) or "")
	if scoreCache[key] then return scoreCache[key] end
	local stats = GetItemStats(link)
	if not stats then M.missed = true return end
	local total = 0
	local hitAcc
	for short, full in pairs(K) do
		local v = stats[full]
		if v and v ~= 0 then
			if short == "dps" then
				if RANGED[loc] then total = total + v * (w.rdps or 0)
				else total = total + v * (w.dps or 0) * (asOffhand and OFFHAND_FACTOR or 1) end
			elseif short == "armor" then
				-- 방어도는 가중치가 없는 특성도 아주 조금 쳐준다 (나머지가 같을 때 방어도 높은 쪽)
				total = total + v * (w.armor or 0.004)
			else
				-- 적중 · 치명타 · 가속은 1% 단위로 바꿔서 계산
				--  포에버는 등급 수치(정수)로 온다 → 게임이 내 레벨 기준으로 % 로 바꿔 준다 (툴팁의 "적중률 0.3%")
				--  소수면 이미 % · 바꿔 주는 함수가 없으면 예전처럼 대략 1% = 14
				local cr = RATING_IDX[short]
				if cr then
					local tp = ReadTooltip(link).pcts[short]
					v = tp or RatingPct(cr, v)
				end
				if short == "hit" or short == "shit" then
					hitAcc = hitAcc or {}
					hitAcc[short] = (hitAcc[short] or 0) + v
				else
					total = total + v * (w[short] or 0)
				end
			end
		end
	end
	-- 툴팁에만 있는 효과 (GetItemStats 가 못 읽는 것): 능력치 문장 · 사용 · 발동 · 효용
	local tip = ReadTooltip(link)
	for short, v in pairs(tip.effects) do
		if short ~= "wskill" and not stats[K[short] or ""] then
			if (short == "hit" or short == "shit") and type(v) == "number" then
				hitAcc = hitAcc or {}
				hitAcc[short] = (hitAcc[short] or 0) + v
			else
				total = total + v * (w[short] or 0)
			end
		end
	end
	-- 적중: 상한까지 남은 만큼은 제값, 넘는 부분은 overF 배
	if hitAcc then
		for k, v in pairs(hitAcc) do
			local room = k == "shit" and roomS or roomH
			local full = math.min(v, room)
			total = total + (w[k] or 0) * (full + (v - full) * overF)
		end
	end
	total = total + EffectPoints(tip, w, prof, class, wkey)
	-- 주장비로 쓸 무기가 단검이 아니면 (잠행 · 암살)
	if mhf then
		local _, _, _, _, _, classID, subID = GetItemInfoInstant(link)
		if classID == 2 and subID ~= 15 then total = total * mhf end
	end
	-- 툴팁 줄(장착 효과 · 적중 %)이 덜 왔으면 기억하지 않는다 → 도착 후 다시 계산
	--  (예전엔 이것 때문에 아이템이 도착할 때마다 점수 기억을 통째로 지웠다)
	if tip.complete then scoreCache[key] = total end
	return total
end

local function Equipped(slot) return GetInventoryItemLink("player", slot) end

-- 본섭: 주 능력치 + 2차 능력치(특화 · 가속 · 치명 · 유연)를 전문화마다 다른 비중으로
--  비중은 그 전문화 BIS 장비(BISData)에 붙은 2차 능력치 합에서 뽑는다 → BIS 가 좋아하는 능력치가 높게.
--  내 전문화 주 능력치가 아닌 장비는 비교하지 않는다. 장신구는 사용 · 발동 효과가 핵심이라 따로 본다.
local PRIMARY = { [1] = "ITEM_MOD_STRENGTH_SHORT", [2] = "ITEM_MOD_AGILITY_SHORT", [4] = "ITEM_MOD_INTELLECT_SHORT" }
local SECONDARY = { "ITEM_MOD_MASTERY_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_VERSATILITY" }
local SEC_NAME = { ITEM_MOD_MASTERY_RATING_SHORT = "특화", ITEM_MOD_HASTE_RATING_SHORT = "가속", ITEM_MOD_CRIT_RATING_SHORT = "치명", ITEM_MOD_VERSATILITY = "유연" }

local function RetailSpec()
	if not (GetSpecialization and GetSpecializationInfo) then return end
	local i = GetSpecialization()
	if not i then return end
	local id, name, _, _, _, primary = GetSpecializationInfo(i)
	local _, class = UnitClass("player")
	return id, name, primary, class
end

local retailW = {}
function M:RetailWeights()
	local id, _, _, class = RetailSpec()
	if not id then return end
	local key = class .. ":" .. id
	if retailW[key] then return retailW[key] end
	local spec = ns.BIS and ns.BIS.specs and ns.BIS.specs[key]
	local sum, total, missing = {}, 0, false
	if spec and spec.g then
		for _, itemID in pairs(spec.g) do
			local st = GetItemStats("item:" .. itemID)
			if st then
				for _, k in ipairs(SECONDARY) do
					local v = st[k] or 0
					sum[k] = (sum[k] or 0) + v
					total = total + v
				end
			else
				missing = true
				if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
			end
		end
	end
	local w = { order = {} }
	local top = 0
	for _, k in ipairs(SECONDARY) do top = math.max(top, sum[k] or 0) end
	for _, k in ipairs(SECONDARY) do
		-- 가장 좋아하는 2차 = 0.6, 나머지는 비율대로 (최소 0.2). BIS 정보가 없으면 모두 0.4
		w[k] = (top > 0) and math.max(0.2, 0.6 * (sum[k] or 0) / top) or 0.4
		w.order[#w.order + 1] = k
	end
	table.sort(w.order, function(x, y) return w[x] > w[y] end)
	w.bis = spec and spec.g
	if total > 0 and not missing then retailW[key] = w end
	return w
end

local function RetailScore(link)
	local stats = GetItemStats(link)
	if not stats then M.missed = true return end
	local _, _, my = RetailSpec()
	local hasPrimary, mine = false, 0
	for id, k in pairs(PRIMARY) do
		if stats[k] then
			hasPrimary = true
			if id == my then mine = stats[k] end
		end
	end
	if hasPrimary and my and mine == 0 then return false end
	local w = M:RetailWeights() or {}
	local sc = mine
	for _, k in ipairs(SECONDARY) do sc = sc + (stats[k] or 0) * (w[k] or 0.4) end
	sc = sc + (stats.ITEM_MOD_STAMINA_SHORT or 0) * 0.02
	return sc
end

function M:RetailOrder()
	local w = self:RetailWeights()
	if not w then return "" end
	local t = {}
	for _, k in ipairs(w.order) do t[#t + 1] = SEC_NAME[k] end
	return table.concat(t, " > ")
end

-- 본섭 장신구: 사용 · 발동 효과가 핵심이라 점수 대신 BIS 여부 + 아이템 레벨만
local function RetailTrinket(link)
	local itemID = GetItemInfoInstant(link)
	local w = M:RetailWeights()
	local isBis = false
	if w and w.bis then
		for slot, id in pairs(w.bis) do
			if (slot == 13 or slot == 14) and id == itemID then isBis = true end
		end
	end
	local function lvl(l) return l and C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(l) or 0 end
	local a, b = Equipped(13), Equipped(14)
	local sameID
	for _, e in ipairs({ a, b }) do
		if e and GetItemInfoInstant(e) == itemID then sameID = e end
	end
	local base = sameID and lvl(sameID) or math.min(lvl(a), lvl(b))
	return { trinket = true, bis = isBis, ilvl = lvl(link) - base, same = sameID ~= nil, empty = not a or not b,
		pct = (isBis and not sameID) and 1 or ((sameID and lvl(link) > lvl(sameID)) and 1 or 0) }
end

-------------------------------------------------------------------------------
-- 착용 중인 것과 비교
-------------------------------------------------------------------------------
local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
	INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
	INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
	INVTYPE_WEAPON = { 16, 17 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 },
	INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
	INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}


-- 착용 장비 한 칸 평균 점수 (셔츠 · 겉옷 빼고) · 잠깐 기억
local baseCache, baseAt = 0, -10
function M:SlotBaseline()
	local now = GetTime()
	if now - baseAt < 3 then return baseCache end
	local sum, n, missing = 0, 0, false
	for slot = 1, 18 do
		if slot ~= 4 then
			local l = Equipped(slot)
			local v = l and FOREVER and self:Score(l, slot == 17)
			if l and FOREVER and v == nil then missing = true end
			if type(v) == "number" and v > 0 then sum, n = sum + v, n + 1 end
		end
	end
	-- 착용 장비 정보가 잠깐 비었으면 예전 값을 그대로 (평균이 흔들리면 % 도 흔들린다)
	if missing and baseCache > 0 then baseAt = now return baseCache end
	baseCache, baseAt = (n > 0) and (sum / n) or 0, now
	return baseCache
end

-- 착용 대비 % : 툴팁 · 좋은 장비 알림 · 장비 칸 팝업이 모두 이 계산 하나를 쓴다
--  (예전엔 툴팁만 "착용 장비 한 칸 평균"을 기준으로 나눠서 손목 · 허리처럼 점수가 작은 칸은
--   툴팁 +9% · 알림 +29% 처럼 서로 달랐다)
--  기본: 점수 비율 그대로 → 점수 18 · 지금 14 = +29% (툴팁에 같이 보이는 점수와 맞는다)
--  지금 점수가 아주 작은 칸(원거리 무기 등)만 조금 좋아져도 수천 % 가 나와서,
--  한 칸 평균의 1/4 보다 작으면 그 1/4 을 기준으로 잰다
function M:PctOf(new, old)
	if type(new) ~= "number" or type(old) ~= "number" or old <= 0 then return end
	local floor = FOREVER and self:SlotBaseline() * 0.25 or 0
	return (new - old) / math.max(old, floor, 1) * 100
end

-- 두 칸에 끼는 장비 (반지 · 장신구 · 양손에 드는 한손 무기): 툴팁에서 Shift 를 누르면 두 번째 칸과 비교
local DUAL = {
	INVTYPE_FINGER = { 11, 12, "반지 1", "반지 2" },
	INVTYPE_TRINKET = { 13, 14, "장신구 1", "장신구 2" },
}
-- "…와 / …과" (받침에 맞게)
local WITH = { ["주장비"] = "주장비와", ["보조장비"] = "보조장비와", ["반지 1"] = "반지 1과", ["반지 2"] = "반지 2와",
	["장신구 1"] = "장신구 1과", ["장신구 2"] = "장신구 2와" }
local function With(l) return WITH[l] or (l .. "와") end
function M:DualInfo(link)
	if not link then return end
	local loc = select(4, GetItemInfoInstant(link))
	local d = DUAL[loc]
	if d then
		if not Equipped(d[2]) then return end
		return { slot1 = d[1], slot2 = d[2], l1 = d[3], l2 = d[4] }
	end
	if loc == "INVTYPE_WEAPON" then
		local mh, oh = Equipped(16), Equipped(17)
		if mh and select(4, GetItemInfoInstant(mh)) == "INVTYPE_2HWEAPON" then return end
		local ohLoc = oh and select(4, GetItemInfoInstant(oh))
		if (ohLoc == "INVTYPE_WEAPON" or ohLoc == "INVTYPE_WEAPONOFFHAND") and CanDualWield and CanDualWield() then
			return { slot1 = 16, slot2 = 17, l1 = "주장비", l2 = "보조장비", weapon = true }
		end
	end
end

-- 결과: { pct, new, old, level, empty } 또는 nil (비교할 수 없음)
--  which: 두 칸 장비를 몇 번째 칸과 비교할지 (툴팁 · Shift). 없으면 알아서 (반지 · 장신구는 약한 쪽)
-- spec: "assassination#pve" · "subtlety#pvp" 처럼 주면 그 특성 · 기준으로 (툴팁의 다른 특성 · PvP 비교 줄)
function M:Compare(link, which, spec)
	if not link or Ink.db.itemCompare == false or self:Mode() == "off" then return end
	local loc = select(4, GetItemInfoInstant(link))
	local slots = loc and SLOTS[loc]
	if not slots then return end
	local tip = ReadTooltip(link)
	if tip.no then return end
	if not FOREVER and loc == "INVTYPE_TRINKET" then
		local r = RetailTrinket(link)
		local lvl = tip.level
		if lvl and lvl <= (UnitLevel("player") or 0) then lvl = nil end
		r.level = lvl
		return r
	end
	local score = FOREVER and function(l, oh) return self:Score(l, oh, spec) end or function(l) return RetailScore(l) end
	-- 착용 중인 것의 점수: 칸이 비었으면 0, 정보가 아직 없으면 nil (예전엔 nil 도 0 으로 쳐서
	--  무기 정보가 잠깐 밀려난 순간 "착용 대비 +100%" 로 튀었다) · 내 주 능력치가 아닌 장비(본섭 false)는 0
	local function Of(l, oh)
		if not l then return 0 end
		local v = score(l, oh)
		if v == false then return 0 end
		return v
	end
	local new
	local old
	local emptySlot = false -- 그 칸에 착용한 게 정말 없을 때만 "빈 칸"
	local dual = which and self:DualInfo(link)
	if dual then
		local slot = which == 2 and dual.slot2 or dual.slot1
		local asOH = dual.weapon and which == 2
		local e = Equipped(slot)
		new = score(link, asOH)
		old = Of(e, asOH)
		emptySlot = not e
		if new == false or old == false or new == nil or old == nil then return end
		local pct
		if emptySlot then pct = 100
		elseif old <= 0 then pct = (new > 0) and 100 or 0
		else pct = self:PctOf(new, old) or 0 end
		local lvl = tip.level
		if lvl and lvl <= (UnitLevel("player") or 0) then lvl = nil end
		return { pct = pct, new = new, old = old, level = lvl, empty = emptySlot,
			vs = which == 2 and dual.l2 or dual.l1, other = which == 2 and dual.l1 or dual.l2, which = which }
	end
	if loc == "INVTYPE_2HWEAPON" then
		new = score(link)
		local mh, oh = Equipped(16), Equipped(17)
		emptySlot = not mh and not oh
		local a = Of(mh)
		local b = Of(oh, true)
		if a == nil or b == nil then return end
		old = a + (FOREVER and b or 0)
	elseif loc == "INVTYPE_WEAPON" then
		local mh, oh = Equipped(16), Equipped(17)
		local mhLoc = mh and select(4, GetItemInfoInstant(mh))
		if mhLoc == "INVTYPE_2HWEAPON" then
			-- 양손 → 한손: 한손 + 지금 보조장비 없음
			new, old = score(link), Of(mh)
		else
			local ohIsWeapon = oh and select(4, GetItemInfoInstant(oh)) == "INVTYPE_WEAPON"
			local dual = CanDualWield and CanDualWield()
			local sm = Of(mh)
			if sm == nil then return end
			if dual and ohIsWeapon then
				local so = Of(oh, true)
				if so == nil then return end
				-- 약한 쪽과 비교
				if FOREVER and so < sm * OFFHAND_FACTOR then new, old = score(link, true), so else new, old = score(link), sm end
			elseif dual and not oh then
				new, old = score(link, true), 0
				emptySlot = true
				if not mh then new, old = score(link), 0 end
			else
				new, old = score(link), sm
				emptySlot = not mh
			end
		end
	elseif loc == "INVTYPE_FINGER" or loc == "INVTYPE_TRINKET" then
		new = score(link)
		local a, b = Equipped(slots[1]), Equipped(slots[2])
		if not a or not b then old = 0; emptySlot = true
		else
			local sa, sb = score(a), score(b)
			if sa == nil or sb == nil then return end
			old = math.min(sa or 0, sb or 0)
		end
	elseif loc == "INVTYPE_WEAPONOFFHAND" or loc == "INVTYPE_SHIELD" or loc == "INVTYPE_HOLDABLE" then
		local mh = Equipped(16)
		if mh and select(4, GetItemInfoInstant(mh)) == "INVTYPE_2HWEAPON" then return end
		new = score(link, loc == "INVTYPE_WEAPONOFFHAND")
		local oh = Equipped(17)
		old = Of(oh, loc == "INVTYPE_WEAPONOFFHAND")
		emptySlot = not oh
	else
		new = score(link)
		local cur = Equipped(slots[1])
		old = Of(cur)
		emptySlot = not cur
	end
	if new == false or old == false then return end
	if new == nil or old == nil then return end
	local empty = emptySlot
	local pct
	if empty then pct = 100
	elseif old <= 0 then pct = (new > 0) and 100 or 0 -- 둘 다 점수 0 (예: 방어도만 다른 천 장갑) → 비슷
	else
		pct = self:PctOf(new, old) or 0
	end
	local lvl = tip.level
	if lvl and lvl <= (UnitLevel("player") or 0) then lvl = nil end
	return { pct = pct, new = new, old = old, level = lvl, empty = empty }
end

-- 가방 칸: 더 좋은 장비인가 (화살표 표시용)
function M:BagUpgrade(bag, slot)
	local link = C_Container.GetContainerItemLink(bag, slot)
	if not link then return end
	local ok, r = pcall(self.Compare, self, link)
	if not ok or not r then return end
	if r.trinket then
		if r.pct > 0 then return r end
	elseif r.empty or r.pct > 0.5 then
		return r
	end
end

-- 점수는 그대로 두고 화면(가방 화살표 · 퀘스트 보상 화살표)만 다시
function M:Refresh()
	self.version = (self.version or 0) + 1
	local bags = Ink.modules.Bags
	if bags and bags.Schedule then pcall(bags.Schedule, bags) end
	pcall(self.UpdateQuestRewards, self)
end

local lastTip = {}
function M:Invalidate()
	wipe(scoreCache)
	roomAt = -10                                 -- 칸별 적중 기준도 다시
	wipe(lastTip)
	specCache.at = -100
	baseAt = -10
	self:Refresh()
end

-------------------------------------------------------------------------------
-- 툴팁 줄
-------------------------------------------------------------------------------
local function Line(tt, r)
	local txt
	if r.trinket then
		-- 본섭 장신구
		if r.bis then txt = "|cffFFF468BIS 장신구|r"
		else txt = "|cff9EA3AB장신구 · 사용/발동 효과로 판단|r" end
		if r.same and r.ilvl > 0 then txt = txt .. string.format("  |cff6FD39A같은 장신구 아이템 레벨 +%d|r", r.ilvl)
		elseif r.ilvl ~= 0 and not r.empty then txt = txt .. string.format("  |cff9EA3AB아이템 레벨 %+d|r", r.ilvl) end
		if r.level then txt = txt .. string.format("  |cffFFF468%d레벨부터|r", r.level) end
		tt:AddLine(txt)
		return
	end
	local vs = r.vs or "착용"
	if r.empty then
		txt = r.vs and string.format("|cff6FD39A▲ %s 빈 칸에 착용 가능|r", r.vs) or "|cff6FD39A▲ 빈 칸에 착용 가능|r"
	else
		local p = math.floor(r.pct + (r.pct >= 0 and 0.5 or -0.5))
		if p > 0 then txt = string.format("|cff6FD39A▲ %s 대비 +%d%%|r", vs, p)
		elseif p < 0 then txt = string.format("|cffD9776B▼ %s 대비 %d%%|r", vs, p)
		else txt = r.vs and string.format("|cff9EA3AB= %s 비슷|r", With(r.vs)) or "|cff9EA3AB= 착용한 것과 비슷|r" end
	end
	if r.level then txt = txt .. string.format("  |cffFFF468%d레벨부터|r", r.level) end
	local right = FOREVER and M:ProfileName() or M:RetailOrder()
	-- 아이템 점수 (FOA 가중치 합) · 착용 중인 것의 점수와 같이
	local sc = ""
	if r.new and r.new > 0 then
		sc = string.format("|cffE3C07A점수 %d|r", math.floor(r.new + 0.5))
		if r.old and r.old > 0 and not r.empty then sc = sc .. string.format(" |cff5E636B(지금 %d)|r", math.floor(r.old + 0.5)) end
		sc = sc .. "  "
	end
	-- 칸 순위: 이 칸에서 몇 점짜리인지 (지금 레벨 최고템 = 100 · 장비 도우미)
	local rk = ""
	if r.slotRank then
		if r.slotRank >= 100 then
			rk = "|cffFFD24D칸 최고|r  "
		else
			local c = (r.slotRank >= 80 and "6FD39A") or (r.slotRank >= 60 and "DCE0E6") or "D9776B"
			rk = string.format("|cff%s칸 %d|r|cff5E636B/100|r  ", c, r.slotRank)
		end
	end
	-- 한 줄로 붙여서 (오른쪽 정렬이면 툴팁이 넓을 때 가운데가 크게 빈다)
	tt:AddLine(txt .. "   " .. sc .. rk .. string.format("|cff5E636B%s|r", right or ""))
	-- 다른 특성 · PvP(또는 PvE) 기준이면 몇 %인지 한 줄
	if r.extra then tt:AddLine(r.extra) end
	-- 두 칸 장비: Shift 로 다른 칸과 비교
	if r.which == 1 and r.other then
		tt:AddLine(string.format("|cff8E939BShift|r |cff5E636B누르고 있으면 %s 비교|r", With(r.other)))
	end
end

function M:HookTooltip()
	if not (TooltipDataProcessor and Enum.TooltipDataType) then return end
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
		pcall(M.OnTooltip, M, tt)
	end)
end

-- 다른 특성 · 다른 기준 비교 한 줄: "다른 특성  암살 +8% · 전투 -3%    PvP +15%"
--  같은 칸 · 같은 비교 방식으로 특성 가중치만 바꿔서 (그 특성으로 바꾸면 이 템이 몇 %인지)
local function PctText(r)
	if not r then return nil end
	if r.empty then return "|cff6FD39A빈 칸|r" end
	local p = math.floor(r.pct + (r.pct >= 0 and 0.5 or -0.5))
	if p > 0 then return string.format("|cff6FD39A+%d%%|r", p) end
	if p < 0 then return string.format("|cffD9776B%d%%|r", p) end
	return "|cff9EA3AB=|r"
end
function M:ExtraLine(link, which)
	if not FOREVER or Ink.db.compareAll == false then return nil end
	local class, cur = self:Spec()
	local tabs = class and TABS[class]
	if not tabs then return nil end
	local list = {}
	for _, k in ipairs(tabs) do list[#list + 1] = k end
	if class == "DRUID" and W["DRUID:guardian"] then list[#list + 1] = "guardian" end
	local prof = self:Profile()
	local parts = {}
	for _, k in ipairs(list) do
		if k ~= cur and W[class .. ":" .. k] then
			local r = self:Compare(link, which, k .. "#" .. prof)
			local t = PctText(r)
			if t then parts[#parts + 1] = (SPEC_NAME[k] or k) .. " " .. t end
		end
	end
	-- 지금 특성으로 다른 기준: PvE 로 보고 있으면 PvP, PvP 로 보고 있으면 PvE (육성 중이면 PvP)
	local other = (prof == "pvp") and ((UnitLevel("player") or 60) < 60 and "lvl" or "pve") or "pvp"
	local ro = self:Compare(link, which, (cur or "") .. "#" .. other)
	local to = PctText(ro)
	local txt = ""
	if #parts > 0 then txt = "|cff5E636B다른 특성|r  " .. table.concat(parts, "|cff5E636B · |r") end
	if to then
		txt = txt .. (txt ~= "" and "    " or "") .. "|cff5E636B" .. (other == "pvp" and "PvP" or (other == "lvl" and "육성" or "PvE")) .. "|r " .. to
	end
	return txt ~= "" and txt or nil
end

-- 세트 장비: 지금 특성 BIS 가 같은 세트 여러 부위를 같이 낀 기준이면 한 줄 (포에버)
--  점수는 아이템 하나의 능력치만 보고 세트 효과는 넣지 않는다 → 폭풍안개 갑옷처럼 세트로 BIS 가 된 장비는
--  하나만 보면 점수가 낮게 나온다 (예: wowf.io 전투 도적 BiS 의 검은장막 T0.5 6세트)
local SET_SLOT = { [1] = "머리", [2] = "목", [3] = "어깨", [5] = "가슴", [6] = "허리", [7] = "다리", [8] = "발", [9] = "손목",
	[10] = "손", [11] = "반지", [12] = "반지", [13] = "장신구", [14] = "장신구", [15] = "등", [16] = "주장비", [17] = "보조장비", [18] = "원거리" }
function M:SetNote(link)
	if not (FOREVER and ns.BIS_FOREVER and C_Item and C_Item.GetItemInfo) then return end
	local id = tonumber(link:match("item:(%d+)"))
	local setID = id and select(16, C_Item.GetItemInfo(id))
	if type(setID) ~= "number" or setID == 0 then return end
	local class, cur = self:Spec()
	local D3 = Ink.modules.Dungeon
	local skey = class and cur and (class .. ":" .. cur)
	-- 레이드 공략(티어 1 세트) 먼저, 없으면 레이드 전 공략(T0.5 세트 등)
	local slots, raid = {}, false
	for _, kind in ipairs({ "raid", "specs" }) do
		local spec = skey and ((D3 and D3.FacGuide and D3.FacGuide(kind, skey)) or (ns.BIS_FOREVER[kind] or {})[skey])
		if spec and spec.g then
			wipe(slots)
			for inv, bid in pairs(spec.g) do
				local s2 = select(16, C_Item.GetItemInfo(bid))
				if s2 == nil and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, bid) end
				if s2 == setID then slots[#slots + 1] = inv end
			end
			if #slots >= 2 then raid = kind == "raid"; break end
		end
	end
	if #slots < 2 then return end
	table.sort(slots)
	local names = {}
	for _, inv in ipairs(slots) do names[#names + 1] = SET_SLOT[inv] or tostring(inv) end
	return string.format("|cffE3C07A세트|r |cffDCE0E6%sBIS는 이 세트 %d부위(%s)를 같이 낀 기준|r |cff8E939B· 점수엔 세트 효과가 빠져 있어서 하나만 보면 낮게 나와요|r",
		raid and "레이드 " or "", #slots, table.concat(names, "·"))
end

function M:OnTooltip(tt)
	do
		if Ink.db.itemCompare == false or not tt.AddLine or not tt.GetItem then return end
		-- 비교용 보조 툴팁(착용 중 표시)에는 안 붙인다
		local name = tt.GetName and tt:GetName() or ""
		if name:find("Shopping") or name:find("Compare") then return end
		local ok, _, link = pcall(tt.GetItem, tt)
		link = ok and plain(link)
		if not link then return end
		local sig = {}
		for s = 1, 19 do
			local e = Equipped(s)
			if e == link then return end
			sig[#sig + 1] = e or ""
		end
		local dual = M:DualInfo(link)
		local which = dual and (IsShiftKeyDown() and 2 or 1) or nil
		sig = table.concat(sig, ",") .. M:Mode() .. weightSig .. "#" .. (which or 0)
		local r = M:Compare(link, which)
		if tt == GameTooltip then pcall(M.ShowCompare2, M, tt, link, which == 2 and dual or nil) end
		-- 툴팁은 열려 있는 동안 0.2초마다 다시 그려진다. 그 사이 정보가 잠깐 비어도(서버 응답 대기)
		--  같은 장비 · 같은 가중치면 마지막으로 낸 결과를 그대로 써서 줄이 깜빡이지 않게
		local lkey = link .. "#" .. (which or 0)
		local last = lastTip[lkey]
		if last and last.sig ~= sig then last = nil end
		if r then
			r.slotRank = FOREVER and ns.GearSlotRank and ns.GearSlotRank(link) or nil
			if not r.slotRank and last then r.slotRank = last.r.slotRank end
			local okX, ex = pcall(M.ExtraLine, M, link, which)
			r.extra = okX and ex or nil
			if not r.extra and last then r.extra = last.r.extra end
			lastTip[lkey] = { r = r, sig = sig }
		elseif last then
			r = last.r
		end
		if r then Line(tt, r) end
		if r then
			local okS, note = pcall(M.SetNote, M, link)
			if okS and note then tt:AddLine(note, 1, 1, 1, true) end
		end
		-- 아직 안 배운 무기 종류: 무기 전문가에게 배우면 쓸 수 있다
		if ReadTooltip(link).skill then
			tt:AddLine("|cffE3C07A무기 전문가에게 배우면 쓸 수 있어요|r |cff8E939B· P(주문책) 옆 목록에서 위치|r")
		end
	end
end

-------------------------------------------------------------------------------
-- 두 칸 장비 · Shift: 두 번째 칸(보조장비 · 반지 2 · 장신구 2) 비교창
--  블리자드 비교창은 첫 번째 칸만 보여 준다 → 그 바깥쪽에 FOA 비교창을 하나 더
--  (블리자드 비교창 자체는 건드리지 않는다)
-------------------------------------------------------------------------------
local cmp2
local function Compare2Tip()
	if cmp2 then return cmp2 end
	local ok, f = pcall(CreateFrame, "GameTooltip", "FOACompareTooltip", UIParent, "ShoppingTooltipTemplate")
	if not ok or not f then ok, f = pcall(CreateFrame, "GameTooltip", "FOACompareTooltip", UIParent, "GameTooltipTemplate") end
	if not ok or not f then return end
	f:SetFrameStrata("TOOLTIP")
	f:SetClampedToScreen(true)
	cmp2 = f
	local T = Ink.modules.Tooltip
	if T and T.SkinTip then pcall(T.SkinTip, f) end
	return f
end

local function PlaceCompare2(tt)
	local f = cmp2
	if not (f and f:IsShown() and tt and tt:IsShown()) then return end
	f:ClearAllPoints()
	local s1 = ShoppingTooltip1
	local base = (s1 and s1:IsShown()) and s1 or tt
	local sw = UIParent:GetWidth()
	local tl, tr = tt:GetLeft() or 0, tt:GetRight() or 0
	local bl, br = base:GetLeft() or 0, base:GetRight() or 0
	local w = f:GetWidth() or 300
	local left
	if base ~= tt then left = bl < tl else left = ((tt:GetCenter()) or 0) > sw / 2 end
	-- 화면 밖으로 나가면 반대쪽(툴팁 옆)으로
	if left and bl - w < 0 then base, left = tt, false; bl, br = tl, tr end
	if not left and br + w > sw then base, left = tt, true; bl, br = tl, tr end
	-- 블리자드 비교창과 같은 높이 (머리말 "장착" 탭이 위에 붙는다)
	if left then f:SetPoint("TOPRIGHT", base, "TOPLEFT", -2, 0) else f:SetPoint("TOPLEFT", base, "TOPRIGHT", 2, 0) end
end

function M:ShowCompare2(tt, link, dual)
	local f = Compare2Tip()
	if not f then return end
	if not (dual and Ink.db.itemCompare ~= false) then f:Hide() return end
	if ShoppingTooltip2 and ShoppingTooltip2:IsShown() then f:Hide() return end -- 블리자드가 이미 두 칸 다 보여 줌
	f:SetOwner(tt, "ANCHOR_NONE")
	if not pcall(f.SetInventoryItem, f, "player", dual.slot2) or f:NumLines() == 0 then f:Hide() return end
	if f.CompareHeader and f.CompareHeader.Label then
		f.CompareHeader:Show()
		f.CompareHeader.Label:SetText((EQUIPPED or "장착") .. " · " .. dual.l2)
		f.CompareHeader:SetWidth(f.CompareHeader.Label:GetWidth() + 30)
	end
	-- 바뀌는 능력치 (블리자드 비교창과 같은 계산)
	if C_TooltipComparison and C_TooltipComparison.GetItemComparisonDelta and C_Item and C_Item.GetItemGUID and ItemLocation then
		local okg, guid = pcall(C_Item.GetItemGUID, ItemLocation:CreateFromEquipmentSlot(dual.slot2))
		if okg and guid then
			local okd, delta = pcall(C_TooltipComparison.GetItemComparisonDelta, { hyperlink = link }, { guid = guid }, nil, false)
			if okd and type(delta) == "table" and #delta > 0 then
				f:AddLine(" ")
				f:AddLine(ITEM_DELTA_DESCRIPTION or "아이템 교체 시 나타나는 변화:", 1, 0.82, 0)
				for _, line in ipairs(delta) do f:AddLine(plain(line) or "", 1, 1, 1) end
			end
		end
	end
	f:Show()
	PlaceCompare2(tt)
	C_Timer.After(0, function() PlaceCompare2(tt) end)
end

-- Shift 를 누르고 떼면 툴팁을 다시 그린다 (두 칸 장비일 때만)
function M:OnShift()
	local tt = GameTooltip
	if not (tt and tt:IsShown() and tt.GetItem) then return end
	local ok, _, link = pcall(tt.GetItem, tt)
	link = ok and plain(link)
	if not link or not self:DualInfo(link) then
		if cmp2 then cmp2:Hide() end
		return
	end
	local owner = tt:GetOwner()
	if not owner then return end
	if type(owner.UpdateTooltip) == "function" then
		pcall(owner.UpdateTooltip, owner)
	elseif owner.GetScript and owner:GetScript("OnEnter") then
		pcall(owner:GetScript("OnEnter"), owner)
	end
end

-------------------------------------------------------------------------------
-- 퀘스트 보상: 더 좋은 장비에 화살표
-------------------------------------------------------------------------------
function M:UpdateQuestRewards()
	if Ink.db.itemCompare == false then return end
	local frame = QuestInfoRewardsFrame
	if not frame or not frame:IsVisible() then return end
	local buttons = frame.RewardButtons or {}
	for i = 1, 10 do
		local b = buttons[i] or _G["QuestInfoRewardsFrameQuestInfoItem" .. i]
		if b and b:IsShown() then
			local link
			local kind = b.type or "choice"
			if QuestInfoFrame and QuestInfoFrame.questLog and GetQuestLogItemLink then
				link = GetQuestLogItemLink(kind, b:GetID())
			elseif GetQuestItemLink then
				link = GetQuestItemLink(kind, b:GetID())
			end
			local r = link and self:Compare(link)
			if not b.foaUp then
				b.foaUp = b:CreateTexture(nil, "OVERLAY", nil, 7)
				b.foaUp:SetTexture(Ink.icon("Up"))
				b.foaUp:SetSize(14, 14)
				local icon = b.Icon or b.icon or _G[(b:GetName() or "") .. "IconTexture"]
				b.foaUp:SetPoint("TOPLEFT", icon or b, "TOPLEFT", -2, 2)
			end
			local show = r and ((r.trinket and r.pct > 0) or (not r.trinket and (r.empty or r.pct > 0.5)))
			b.foaUp:SetShown(show and true or false)
			if show then
				if r.level then b.foaUp:SetVertexColor(C.accent[1], C.accent[2], C.accent[3]) else b.foaUp:SetVertexColor(0.44, 0.83, 0.6) end
			end
		elseif b and b.foaUp then
			b.foaUp:Hide()
		end
	end
end

-------------------------------------------------------------------------------
function M:Init()
	self:HookTooltip()
	if GameTooltip and GameTooltip.HookScript then
		GameTooltip:HookScript("OnHide", function() if cmp2 then cmp2:Hide() end end)
		GameTooltip:HookScript("OnTooltipCleared", function() if cmp2 then cmp2:Hide() end end)
	end
	local mod = CreateFrame("Frame")
	mod:RegisterEvent("MODIFIER_STATE_CHANGED")
	mod:SetScript("OnEvent", function(_, _, key)
		if key == "LSHIFT" or key == "RSHIFT" then pcall(M.OnShift, M) end
	end)
	if QuestInfo_Display then
		hooksecurefunc("QuestInfo_Display", function() C_Timer.After(0, function() pcall(M.UpdateQuestRewards, M) end) end)
	end
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE",
		"ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED", "SKILL_LINES_CHANGED", "GET_ITEM_INFO_RECEIVED",
		"TRAIT_CONFIG_UPDATED" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	local skillN = GetNumSkillLines and GetNumSkillLines() or 0
	ev:SetScript("OnEvent", function(_, event)
		if event == "GET_ITEM_INFO_RECEIVED" then
			-- 아이템 정보가 늦게 와서 점수를 못 낸 칸이 있으면 잠깐 뒤에 다시 (못 낸 점수는 기억하지 않아서 지울 것 없음)
			if M.retryQueued or not M.missed then return end
			M.missed = nil
			M.retryQueued = true
			C_Timer.After(0.5, function() M.retryQueued = nil; M:Refresh() end)
			return
		end
		if event == "PLAYER_EQUIPMENT_CHANGED" then
			-- 적중은 칸마다 "그 칸 장비를 뺀 적중" 기준이라 칸 기준만 새로 (점수 기억 열쇠에 남은 적중이 들어 있어서 지울 것 없음)
			baseAt = -10
			roomAt = -10
			M:Refresh()
			return
		end
		if event == "SKILL_LINES_CHANGED" then
			-- 무기 숙련이 1 오를 때마다 오는 이벤트라 (전투 중 수십 번) 새 기술을 배웠을 때만 다시 읽는다
			local n = GetNumSkillLines and GetNumSkillLines() or -1
			if n == skillN and n >= 0 then return end
			skillN = n
			wipe(tipCache)
		end
		if event == "PLAYER_LEVEL_UP" then wipe(tipCache) end
		M:Invalidate()
	end)
end
