-- FOA UI · 앵벌이 정산
--  던전을 돌 때 판마다 · 한 시간마다 얼마 버는지 저절로 계산하고, 인스 입장 제한(한 시간 5번)과 귀속 초기화를 추적한다.
--  · 판 = 한 번 만들어진 인스턴스 하나 (죽어서 뛰어오거나 잠깐 나갔다 와도 같은 판)
--    새 판: 다른 던전 · 초기화 메시지 · 몹 GUID 의 인스턴스 번호(zoneUID)가 바뀜 · 나온 지 한 시간 넘음
--  · 수익 = 안에 있던 동안의 골드 변화 + 가방 · 착용 아이템 변화 (들어갈 때 → 나올 때, 여러 번 들락거리면 합)
--    밖에서 판 것 · 수리비 · 은행에 넣은 것은 안 셈
--    늘어난 아이템: 귀속이 아니면 FOA 경매장 시세(가격 스캔 · 수수료 5% 뺌)와 상인가 중 큰 값 · 귀속 · 회색 · 시세 없음 = 상인가
--      매물이 3개 미만(또는 매물 수를 모르는 예전 스캔)이면 상인가 25배 · 5골드까지만 (혼자 터무니없게 올린 최저가 막기)
--    들어갈 때 · 나올 때 가방은 로딩 전에 다 읽힌 묶음으로 (로딩 중엔 가방 · 착용 · 돈이 비어 보일 수 있다)
--    줄어든 아이템(물약 · 음식 · 화살): 상인가만큼 빼기 · 안에서 상인에게 판 것은 골드로 들어오고 아이템은 빠져서 맞는다
--  · 정산 = 판 여러 개 묶음. 첫 판에 저절로 시작 · 두 시간 넘게 안 돌면 다음 판에서 새로 · "정산 새로" 로 직접
--    시간당 = 정산 합계 ÷ 정산 시작부터 (안에 있으면 지금 · 밖이면 마지막으로 나온 때)까지 · 판 사이 걷는 시간 포함
--  · 입장 제한: 새 인스턴스에 들어간 시각을 기억 → 최근 한 시간 몇 번 · 다음 자리가 언제 나는지
--    포에버: 2026-11-20 핫픽스로 한 시간 5번 (전에는 10번) · 하루 제한 없음
--    캐릭터 기준인지 계정 기준인지 발표가 없어서 이 캐릭터 · 계정 전체(FOA 를 쓴 캐릭터) 둘 다 보여 준다
--    이미 있던 인스턴스에 다시 들어가는 건 안 센다 (초기화를 못 봤으면 몹 GUID 로 같은 인스턴스인지 확인)
--    게임이 "너무 많은 인스턴스"로 막으면 그 시각도 기록 · 자리가 다시 나면 알림
--  · 가방이 꽉 차서 못 주운 보스템(우편으로 온다)도 그 판에 넣는다
--    ① 보스가 준 전리품 알림(ENCOUNTER_LOOT_RECEIVED) · 주사위 획득 · "우편" 메시지 ② 혼자일 때 연 보스 시체 창에 있던 것
--    → 끝날 때 가방에 안 들어온 만큼 = 우편으로 올 보스템 (안에서 상인에게 팔거나 버려도 "주웠다" 메시지로 두 번 세지 않는다)
--    ③ 그래도 모르면: 우편함을 열 때 시스템 우편 속 보스템을 그 던전 전리품 표로 확인 → 도착 시각(보관 30일 기준)이 걸친 판에 더한다
--    우편함이 열려 있는 동안(안에서 우편 가방을 써도) 가방 변화는 판에 안 센다
--  · FOA 를 켜기 전에 돈 판: 창의 "이번 정산 합계" 칸 - + 나 /앵벌 판 3 으로 판 수를 맞춘다 (값은 FOA 가 본 판만)
--    입장 제한도 입장 칸 - + 나 /앵벌 입장 +2 [몇 분 전] 으로 더하고 뺀다 (시각을 모르면 FOA 가 본 첫 입장 바로 앞으로 · 늦게 풀리는 쪽)
--  · 공격대: 기본은 판 정산에서 뺀다 (입장 수는 센다) · 귀속(처치 수 · 초기화 시각) · 주간 · 일일 초기화까지 남은 시간
--  · 12.x: 보안 제한 중 숨겨진 값(GUID · 메시지)은 건너뛴다
--  열기: /앵벌 · /foafarm · 키 설정 > FOA UI · 설정 > 던전 > 앵벌이 정산 · 던전 안 작은 표시줄 클릭

local _, ns = ...
local Ink = ns.Ink
local M = Ink:Module("Farm")
local F, C = Ink.font, Ink.c
local plain, issecret = Ink.plain, Ink.issecret

local LIMIT, WINDOW = 5, 3600
local CONTINUE = 3600     -- 나온 지 이만큼 안에 같은 던전에 다시 들어가면 같은 판 (초기화 · 인스턴스 번호가 바뀌면 새 판)
local IDLE = 7200         -- 이만큼 안 돌면 다음 판에서 정산을 새로
local ZKEEP = 6 * 3600    -- 던전마다 마지막으로 본 인스턴스 번호를 이만큼 기억
local PENDING_MAX = 90    -- 몹 GUID 를 못 보면 이만큼 뒤에 새 인스턴스로 친다
local MAX_RUNS, MAX_HIST, ROWS = 100, 20, 9
local AH_CUT = 0.95
local NO_AH = { [1] = true, [4] = true, [7] = true }   -- 획득 시 귀속 · 퀘스트 · 계정 귀속
M.LIMIT, M.WINDOW = LIMIT, WINDOW

local function Say(msg) print("|cffFFF468FOA|r " .. msg) end
local function Now() return time() end

-------------------------------------------------------------------------------
-- 글자
-------------------------------------------------------------------------------
local function Coin(c)
	c = math.floor(math.abs(c or 0) + 0.5)
	if c == 0 then return "0" end
	if GetCoinTextureString then return GetCoinTextureString(c) end
	local g, s, b = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local out = {}
	if g > 0 then out[#out + 1] = g .. "g" end
	if s > 0 then out[#out + 1] = s .. "s" end
	if b > 0 then out[#out + 1] = b .. "c" end
	return table.concat(out, " ")
end
-- 부호 붙인 돈 (1골드 넘으면 실버까지만)
local function Money(c, plus)
	c = math.floor((c or 0) + 0.5)
	local a = math.abs(c)
	if a >= 10000 then a = math.floor(a / 100 + 0.5) * 100 end
	local s = Coin(a)
	if c < 0 then return "|cffFF6B5E-|r" .. s end
	return ((plus and c > 0) and "+" or "") .. s
end
M.Money = Money

local function Dur(sec)
	sec = math.max(0, math.floor(sec or 0))
	local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
	if h >= 48 then return math.floor(h / 24) .. "일 " .. (h % 24) .. "시간" end
	if h > 0 then return h .. "시간 " .. m .. "분" end
	if m >= 10 or (m > 0 and s == 0) then return m .. "분" end
	if m > 0 then return m .. "분 " .. s .. "초" end
	return s .. "초"
end
M.Dur = Dur

local function Clock(sec)
	sec = math.max(0, math.floor(sec or 0))
	local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
	if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
	return string.format("%d:%02d", m, s)
end

local function HM(t) return date("%H:%M", t) end
local WDAY = { "일", "월", "화", "수", "목", "금", "토" }
local function When(t)
	local d = date("*t", t)
	local today = date("*t", Now())
	local hm = string.format("%02d:%02d", d.hour, d.min)
	if d.year == today.year and d.yday == today.yday then return hm end
	return string.format("%d/%d(%s) %s", d.month, d.day, WDAY[d.wday] or "", hm)
end
M.When = When

-------------------------------------------------------------------------------
-- 저장 자료 (캐릭터별: 판 · 정산 · 인스턴스 번호 / 계정 전체: 입장 기록)
-------------------------------------------------------------------------------
function M:DB()
	local f = Ink.cdb.farm
	if type(f) ~= "table" then f = { v = 2 }; Ink.cdb.farm = f end
	if (f.v or 1) < 2 then
		-- 0.79.0 ~ 0.79.1: 로딩 중 읽은 가방 · 터무니없는 경매 최저가로 값이 부풀 수 있었다 → 판 · 정산 기록만 새로 (입장 기록은 그대로)
		f.bak079 = { runs = f.runs, hist = f.hist, sess = f.sess, cur = f.cur, t = time() }
		f.runs, f.hist, f.sess, f.cur, f.v = {}, {}, nil, nil, 2
	end
	f.runs = f.runs or {}
	f.hist = f.hist or {}
	f.zmap = f.zmap or {}
	f.resets = f.resets or {}
	return f
end
local function Entries()
	if type(Ink.db.farmIn) ~= "table" then Ink.db.farmIn = {} end
	return Ink.db.farmIn
end
local function CharKey()
	return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
end
M.CharKey = CharKey

-------------------------------------------------------------------------------
-- 가방 · 착용 아이템 (아이템 번호 → 개수) + 골드
--  화살 칸(0)은 가방 속 화살을 가리킬 뿐이라 세지 않는다
-------------------------------------------------------------------------------
--  ok: 다 읽혔나 (가방 칸 수 - 빈 칸 수 = 읽은 아이템 칸) · eq: 착용 칸 수
local function Snapshot()
	local items = {}
	local function add(id, n) if id then items[id] = (items[id] or 0) + (n or 1) end end
	local last = (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0)
	local total, used, expect, eq = 0, 0, 0, 0
	if C_Container and C_Container.GetContainerNumSlots then
		for bag = 0, last do
			local n = C_Container.GetContainerNumSlots(bag) or 0
			total = total + n
			local free = C_Container.GetContainerNumFreeSlots and C_Container.GetContainerNumFreeSlots(bag)
			if type(free) == "number" then expect = expect + math.max(0, n - free) end
			for slot = 1, n do
				local info = C_Container.GetContainerItemInfo(bag, slot)
				local id = info and plain(info.itemID)
				if id then add(id, plain(info.stackCount) or 1); used = used + 1 end
			end
		end
	end
	if GetInventoryItemID then
		for inv = 1, 19 do
			local id = plain(GetInventoryItemID("player", inv))
			if id then add(id, 1); eq = eq + 1 end
		end
	end
	return { m = (GetMoney and GetMoney()) or 0, i = items }, total > 0 and used >= expect, eq
end
M.Snapshot = Snapshot

-- 화면 넘어갈 때(로딩) 게임이 가방 · 착용 · 돈을 다시 받는 동안 읽으면 비어 보일 수 있다
--  → 로딩 밖에서 다 읽힌 마지막 묶음(stable)을 들어갈 때 · 나올 때 기준으로 쓴다
function M:Stabilize()
	if self.loading then return end
	local snap, ok, eq = Snapshot()
	if not ok then return end
	local prev = self.stable
	if prev then
		if (prev.eq or 0) >= 5 and eq == 0 then return end
		if (snap.m or 0) == 0 and (prev.snap.m or 0) > 10000 then return end
	end
	self.stable = { snap = snap, t = Now(), eq = eq }
	local cur = self:DB().cur
	if cur and cur.inside and cur.baseLate then cur.sE, cur.baseLate = snap, nil end
	if cur and not cur.inside and cur.pendExit then self:ResolveExit(cur, snap) end
end
function M:Fresh()
	if self.loading and self.stable then return self.stable.snap end
	return Snapshot()
end

-- a → b 개수 변화 (0 은 빼고)
local function RawDiff(a, b)
	local d = { m = (b.m or 0) - (a.m or 0), i = {} }
	local ai, bi = a.i or {}, b.i or {}
	for id, n in pairs(bi) do
		local x = n - (ai[id] or 0)
		if x ~= 0 then d.i[id] = x end
	end
	for id, n in pairs(ai) do
		if bi[id] == nil and n ~= 0 then d.i[id] = -n end
	end
	return d
end
local function AddRaw(acc, d)
	acc.m = (acc.m or 0) + (d.m or 0)
	acc.i = acc.i or {}
	for id, n in pairs(d.i or {}) do
		local x = (acc.i[id] or 0) + n
		acc.i[id] = (x ~= 0) and x or nil
	end
	return acc
end
M.RawDiff, M.AddRaw = RawDiff, AddRaw

local function ItemInfo(id)
	local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not f then return end
	local name, link, q, _, _, _, _, _, _, tex, sell, _, _, bind = f(id)
	if not name then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		return
	end
	return name, q, sell or 0, bind, link, tex
end

-- 한 개 값: 상인가 · 경매장(수수료 뺀 값 · 못 파는 것은 nil) · 이름 · 등급 · 매물이 적어 낮춰 셌나
--  경매 최저가는 매물이 3개 이상일 때만 그대로 · 한두 개뿐이거나 매물 수를 모르면(예전 스캔)
--  상인가 25배 · 5골드 중 큰 값까지만 (혼자 999만 골드에 올린 것 같은 터무니없는 값이 판을 부풀리지 않게)
local THIN_N, THIN_MUL, THIN_MIN = 3, 25, 50000
function M:Unit(id)
	local name, q, sell, bind = ItemInfo(id)
	if not name then return end
	local ah, thin
	if Ink.db.farmValue ~= "vendor" and not NO_AH[bind or 0] and (q or 0) >= 1 and ns.AHPrice then
		local ok, p, _, _, n = pcall(ns.AHPrice, id)
		if ok and type(p) == "number" and p > 0 then
			if not (type(n) == "number" and n >= THIN_N) then
				local cap = math.max((sell or 0) * THIN_MUL, THIN_MIN)
				if p > cap then p, thin = cap, true end
			end
			ah = p * AH_CUT
		end
	end
	return sell, ah, name, q, thin
end

-- 개수 변화 → 값: 골드 · 아이템(높게) · 아이템(상인가) · 줄(값 큰 순: 번호 · 개수 · 값 · 경매 시세였나 · 우편)
--  mailed: 가방에 안 들어온 보스템 (우편으로 온다) → 아이템 값에 같이 넣는다
function M:Value(raw, mailed)
	local best, vend, unknown, lines, mail, mailN = 0, 0, 0, {}, 0, 0
	for id, n in pairs(mailed or {}) do
		local sell, ah, _, _, thin = self:Unit(id)
		local l = { id, n, 0, nil, true }
		if not sell then
			unknown = unknown + 1
		elseif n > 0 then
			local useAh = ah and ah > sell
			l[3] = math.floor((useAh and ah or sell) * n + 0.5)
			l[4] = useAh and (thin and 2 or 1) or nil
			best, vend, mail, mailN = best + l[3], vend + sell * n, mail + l[3], mailN + n
		end
		lines[#lines + 1] = l
	end
	for id, n in pairs(raw.i or {}) do
		local sell, ah, _, _, thin = self:Unit(id)
		local l = { id, n, 0 }
		if not sell then
			unknown = unknown + 1
		elseif n > 0 then
			local useAh = ah and ah > sell
			l[3] = math.floor((useAh and ah or sell) * n + 0.5)
			l[4] = useAh and (thin and 2 or 1) or nil
			best, vend = best + l[3], vend + sell * n
		else
			l[3] = sell * n
			best, vend = best + l[3], vend + l[3]
		end
		lines[#lines + 1] = l
	end
	table.sort(lines, function(x, y)
		if x[3] ~= y[3] then return x[3] > y[3] end
		return x[1] < y[1]
	end)
	local gold = raw.m or 0
	return { gold = gold, best = best, vend = vend, total = gold + best, unknown = unknown, lines = lines, mail = mail, mailN = mailN }
end

local function Top(lines, n)
	local out = {}
	for _, l in ipairs(lines) do
		if #out >= (n or 8) then break end
		if l[3] > 0 then out[#out + 1] = { l[1], l[2], l[3], l[4], l[5] and 1 or nil } end
	end
	return out
end

-------------------------------------------------------------------------------
-- 입장 제한 (최근 한 시간)
-------------------------------------------------------------------------------
function M:Limit(now)
	now = now or Now()
	local me = CharKey()
	local list = Entries()
	for i = #list, 1, -1 do
		if type(list[i]) ~= "table" or now - (list[i].t or 0) > WINDOW * 3 then table.remove(list, i) end
	end
	local mine, all, per, rows = {}, {}, {}, {}
	for _, e in ipairs(list) do
		if now - e.t < WINDOW and e.t <= now + 5 then
			all[#all + 1] = e.t
			rows[#rows + 1] = e
			if e.c == me then
				mine[#mine + 1] = e.t
				per[e.name or "?"] = (per[e.name or "?"] or 0) + 1
			end
		end
	end
	table.sort(mine); table.sort(all)
	table.sort(rows, function(a, b) return a.t < b.t end)
	-- 다음 자리: 꽉 찼으면 (개수 - 5 + 1)번째로 오래된 입장이 한 시간이 되는 때
	local function nextFree(ts) if #ts >= LIMIT then return ts[#ts - LIMIT + 1] + WINDOW end end
	local fm = self:DB()
	local blocked = fm.blockedAt and (now - fm.blockedAt) < WINDOW and fm.blockedAt or nil
	return { n = #mine, all = #all, per = per, rows = rows, oldest = mine[1], next = nextFree(mine), nextAll = nextFree(all), blocked = blocked, me = me }
end

function M:Count(info, t)
	local list = Entries()
	list[#list + 1] = { t = t, c = CharKey(), map = info.map, name = info.name }
	local fm = self:DB()
	local L = self:Limit()
	if L.n >= LIMIT and L.next then
		fm.waitUntil = L.next
		Say(string.format("|cffFFB75A한 시간 안에 %d번째 인스턴스예요|r · 다음 자리 %s (%s 뒤)", L.n, When(L.next), Dur(L.next - Now())))
	elseif L.all >= LIMIT and L.nextAll then
		fm.waitUntil = L.nextAll
		Say(string.format("이 캐릭터는 한 시간 %d번째 · |cffFFB75A계정 전체로는 %d번째|r예요 (계정 기준이면 다음 자리 %s)", L.n, L.all, When(L.nextAll)))
	elseif L.n == LIMIT - 1 then
		Say(string.format("한 시간 안에 %d번째 인스턴스 · 새 인스턴스는 한 번 더 들어갈 수 있어요", L.n))
	end
	self:PaintAll()
end

-- 이 이름의 던전이 t 뒤에 초기화됐나 (초기화 메시지에 던전 이름이 들어 있다)
function M:ResetSince(name, t)
	for _, r in ipairs(self:DB().resets) do
		if r.t > t and name and r.m:find(name, 1, true) then return true end
	end
end

-------------------------------------------------------------------------------
-- 정산
-------------------------------------------------------------------------------
function M:EnsureSession(t)
	local fm = self:DB()
	local s = fm.sess
	if s and (t - (s.last or s.t0 or t)) > IDLE then self:Archive(); s = nil end
	if not s then
		fm.sseq = (fm.sseq or 0) + 1
		s = { t0 = t, sid = fm.sseq, last = t }
		fm.sess = s
	end
	if t > (s.last or 0) then s.last = t end
	return s
end

function M:Touch(t)
	local s = self:DB().sess
	if s and t > (s.last or 0) then s.last = t end
end

function M:SessionRuns()
	local fm, out = self:DB(), {}
	local sid = fm.sess and fm.sess.sid
	if not sid then return out end
	for _, r in ipairs(fm.runs) do if r.sid == sid then out[#out + 1] = r end end
	return out
end

-- 정산 시작부터: 안에 있으면 지금까지 · 밖이면 마지막으로 나온 때까지
function M:SessionSpan()
	local fm = self:DB()
	local s = fm.sess
	if not s then return end
	local cur = fm.cur
	local t1 = (cur and cur.farm and cur.inside) and Now() or (s.last or Now())
	return math.max(0, t1 - s.t0)
end

-- 정산 합계: 끝난 판 + 진행 중인 판
function M:SessionTotal()
	local fm = self:DB()
	local s = fm.sess
	if not s then return end
	local g, b, v, tin = 0, 0, 0, 0
	local items = {}
	local function addLine(l)
		local key = l[1] .. (l[5] and "m" or "")
		local x = items[key]
		if not x then x = { l[1], 0, 0, nil, l[5] and true or nil }; items[key] = x end
		x[2], x[3] = x[2] + l[2], x[3] + l[3]
		if l[4] then x[4] = math.max(x[4] or 0, l[4] == true and 1 or l[4]) end
	end
	for _, r in ipairs(self:SessionRuns()) do
		g, b, v, tin = g + r.gold, b + r.best, v + (r.vend or r.best), tin + (r.tin or 0)
		for _, l in ipairs(r.top or {}) do addLine(l) end
	end
	local cur = fm.cur
	if cur and cur.farm and cur.sid == s.sid then
		local d = self:CurValue(cur)
		g, b, v, tin = g + d.gold, b + d.best, v + d.vend, tin + self:CurTime(cur)
		for _, l in ipairs(d.lines) do if l[3] > 0 then addLine(l) end end
	end
	local lines = {}
	for _, x in pairs(items) do lines[#lines + 1] = x end
	table.sort(lines, function(x, y) if x[3] ~= y[3] then return x[3] > y[3] end return x[1] < y[1] end)
	return { gold = g, best = b, vend = v, total = g + b, tin = tin, lines = lines }, self:SessionSpan()
end

function M:PerHour()
	local d, el = self:SessionTotal()
	if not d or not el or el < 300 then return end
	return d.total * 3600 / el, el
end

function M:Average()
	local runs = self:SessionRuns()
	if #runs == 0 then return end
	local sum, tin = 0, 0
	for _, r in ipairs(runs) do sum, tin = sum + r.gold + r.best, tin + (r.tin or 0) end
	return sum / #runs, tin / #runs, #runs
end

-- 판 번호: FOA 를 켜기 전에 돈 판(base) + FOA 가 본 판
function M:Base()
	local s = self:DB().sess
	return s and s.base or 0
end
function M:LiveInSession()
	local fm = self:DB()
	local cur = fm.cur
	return cur and cur.farm and fm.sess and cur.sid == fm.sess.sid and true or false
end
-- 지금까지 몇 판째 (진행 중인 판 포함)
function M:RunCount()
	return self:Base() + #self:SessionRuns() + (self:LiveInSession() and 1 or 0)
end
-- n 판째로 맞추기 · 바꾼 만큼(+면 FOA 모르는 판) 돌려준다
function M:SetRunCount(n)
	local fm = self:DB()
	local s = fm.sess or self:EnsureSession(Now())
	local known = #self:SessionRuns() + (self:LiveInSession() and 1 or 0)
	local old = s.base or 0
	s.base = math.max(0, math.floor(n) - known)
	local d = s.base - old
	Say(string.format("판 수를 맞췄어요 · 지금 %d판째 (FOA 를 켜기 전 %d판 · 수익 · 판당 평균은 FOA 가 본 %d판으로)", self:RunCount(), s.base, known))
	if d > 0 then
		Say("FOA 를 켜기 전 판이 최근 한 시간 안이었으면 입장 제한에도 넣어 주세요 · 입장 칸 + 또는 /앵벌 입장 +" .. d)
	end
	self:PaintAll()
end

-- 입장 기록 손으로 더하기 · 빼기 (FOA 를 켜기 전 · 다른 컴퓨터에서 들어간 것)
--  mins: 몇 분 전 · 없으면 FOA 가 본 이 캐릭터 첫 입장 바로 앞 (최근 한 시간에 없으면 지금) → 자리가 늦게 나는 쪽으로 어림
function M:AdjustEntries(k, mins)
	local list = Entries()
	local now = Now()
	local me = CharKey()
	if k > 0 then
		local t
		if mins then
			t = now - mins * 60
		else
			local first
			for _, e in ipairs(self:Limit(now).rows) do if e.c == me then first = e.t; break end end
			t = first and (first - 1) or now
		end
		for i = 1, k do list[#list + 1] = { t = t - (i - 1), c = me, name = "직접 더함", guess = true } end
	else
		for _ = 1, -k do
			local idx, best
			for _, guessOnly in ipairs({ true, false }) do
				for i, e in ipairs(list) do
					if e.c == me and now - e.t < WINDOW and (e.guess or not guessOnly) and (not best or e.t > best) then idx, best = i, e.t end
				end
				if idx then break end
			end
			if idx then table.remove(list, idx) end
		end
	end
	local fm = self:DB()
	local L = self:Limit(now)
	if L.n >= LIMIT and L.next then fm.waitUntil = L.next elseif L.n < LIMIT then fm.waitUntil = nil end
	self.miniVal = nil
	self:PaintAll()
	return L
end

function M:Archive()
	local fm = self:DB()
	local s = fm.sess
	if not s then return end
	local runs = self:SessionRuns()
	if #runs > 0 then
		local g, b, tin, count = 0, 0, 0, {}
		-- (FOA 를 켜기 전 판 수는 n 에만 · 돈은 FOA 가 본 판만)
		for _, r in ipairs(runs) do
			g, b, tin = g + r.gold, b + r.best, tin + (r.tin or 0)
			count[r.name or "?"] = (count[r.name or "?"] or 0) + 1
		end
		local where, wn = nil, 0
		for k, n in pairs(count) do if n > wn or (n == wn and k < (where or "")) then where, wn = k, n end end
		local t1 = math.max(s.last or 0, runs[1].t1 or 0)
		local el = t1 - s.t0
		table.insert(fm.hist, 1, { sid = s.sid, t0 = s.t0, t1 = t1, n = #runs + (s.base or 0), base = s.base, gold = g, best = b, total = g + b, tin = tin,
			ph = el >= 300 and (g + b) * 3600 / el or nil, where = where })
		while #fm.hist > MAX_HIST do table.remove(fm.hist) end
	end
	fm.sess = nil
end

-------------------------------------------------------------------------------
-- 판
-------------------------------------------------------------------------------
function M:CurRaw(cur)
	local r = AddRaw({ m = 0, i = {} }, cur.acc or {})
	if (cur.inside or cur.pendExit) and cur.sE and not cur.paused then AddRaw(r, RawDiff(cur.sE, self:Fresh())) end
	return r
end

-- 이 판에서 내 것이 된 보스템 (출처마다 따로 세고 아이템마다 가장 큰 수)
local function Expected(cur)
	local x = cur.exp
	if not x then return end
	local out = {}
	local function mx(id, n) if type(n) == "number" and n > (out[id] or 0) then out[id] = n end end
	for _, k in ipairs({ "enc", "won", "msg", "box" }) do
		for id, n in pairs(x[k] or {}) do mx(id, n) end
	end
	if x.corpse then
		local sum = {}
		for _, items in pairs(x.corpse) do for id, n in pairs(items) do sum[id] = (sum[id] or 0) + n end end
		for id, n in pairs(sum) do mx(id, n) end
	end
	return out
end
-- 가방에 안 들어온 보스템 = 우편으로 올 것 (주웠다는 메시지 · 가방에 는 수 중 큰 쪽만큼 빼고)
function M:Mailed(cur, raw)
	local exp = Expected(cur)
	if not exp then return end
	local out, any = {}, false
	for id, n in pairs(exp) do
		local got = math.max((cur.got and cur.got[id]) or 0, math.max(0, (raw.i or {})[id] or 0))
		if n - got > 0 then out[id] = n - got; any = true end
	end
	return any and out or nil
end
function M:CurValue(cur)
	local raw = self:CurRaw(cur)
	return self:Value(raw, self:Mailed(cur, raw))
end

-- 우편함이 열려 있는 동안은 가방 · 돈 변화를 판에 안 센다
function M:Pause(on)
	local cur = self:DB().cur
	if not (cur and cur.inside) then return end
	if on and not cur.paused then
		if cur.sE then AddRaw(cur.acc, RawDiff(cur.sE, self:Fresh())) end
		cur.paused = true
	elseif not on and cur.paused then
		cur.sE, cur.paused = self:Fresh(), nil
	end
end
function M:CurTime(cur)
	return (cur.tin or 0) + ((cur.inside and cur.tE) and math.max(0, Now() - cur.tE) or 0)
end

-- how: "new" 새 인스턴스가 확실 (센다) · "same" 같은 인스턴스 (안 센다) · nil 몹 GUID 로 판단
function M:StartRun(info, snap, t, how)
	local fm = self:DB()
	local farm = info.kind == "party" or Ink.db.farmRaid == true
	local sid = farm and self:EnsureSession(t).sid or nil
	fm.seq = (fm.seq or 0) + 1
	local cur = { id = fm.seq, name = info.name, map = info.map, kind = info.kind, farm = farm, sid = sid,
		t0 = t, tE = t, sE = snap, inside = true, tin = 0, seen = t, acc = { m = 0, i = {} } }
	fm.cur = cur
	if how == "new" then
		self:Count(info, t)
	elseif how ~= "same" then
		local zm = fm.zmap[info.map]
		if not zm or (t - (zm.t or 0)) > ZKEEP or self:ResetSince(info.name, zm.t or 0) then
			self:Count(info, t)
		else
			cur.pending = true   -- 전에 들어갔던 인스턴스가 아직 남아 있을 수 있다 → 몹 GUID 를 보고 센다
		end
	end
	return cur
end

-- 이번에 안에 있던 동안을 판에 더한다
--  transit: 화면을 넘어온 뒤라 로딩 전 묶음(stable)으로 · 그게 없으면 다 읽힐 때까지 미룬다 (pendExit)
function M:ExitSegment(tx, transit)
	local cur = self:DB().cur
	if not (cur and cur.inside) then return end
	local st = self.stable
	if cur.sE and not cur.paused then
		if not transit then
			AddRaw(cur.acc, RawDiff(cur.sE, self:Fresh()))
		elseif st and st.t >= (cur.tE or 0) then
			AddRaw(cur.acc, RawDiff(cur.sE, st.snap))
		else
			cur.pendExit = true
		end
	end
	cur.tin = (cur.tin or 0) + math.max(0, tx - (cur.tE or tx))
	cur.inside, cur.tx, cur.cand, cur.paused = false, tx, nil, nil
	if not cur.pendExit then cur.sE = nil end
end
-- 미뤄 둔 나온 때 계산 (snap: 그때 가방)
function M:ResolveExit(cur, snap)
	if not (cur and cur.pendExit) then return end
	if cur.sE then AddRaw(cur.acc, RawDiff(cur.sE, snap or self:Fresh())) end
	cur.sE, cur.pendExit = nil, nil
end

function M:Revalue(r, tries)
	tries = tries or 0
	C_Timer.After(3, function()
		if not r.raw then return end
		local v = M:Value(r.raw, r.mailRaw)
		if v.unknown == 0 or tries >= 2 then
			r.gold, r.best, r.vend, r.top, r.raw, r.mailRaw = v.gold, v.best, v.vend, Top(v.lines), nil, nil
			r.mail, r.mailN = v.mailN > 0 and v.mail or nil, v.mailN > 0 and v.mailN or nil
			M:PaintAll()
		else
			M:Revalue(r, tries + 1)
		end
	end)
end

-- 판 끝 (안에서 끝내면 지금까지)
function M:Finish(why)
	local fm = self:DB()
	local cur = fm.cur
	if not cur then return end
	local t = Now()
	if cur.inside then self:ExitSegment(t) end
	self:ResolveExit(cur)
	fm.cur = nil
	if not cur.farm then self:PaintAll(); return end
	local mailed = self:Mailed(cur, cur.acc)
	local v = self:Value(cur.acc, mailed)
	local r = { name = cur.name, map = cur.map, kind = cur.kind, t0 = cur.t0, t1 = cur.tx or t, tin = cur.tin or 0,
		gold = v.gold, best = v.best, vend = v.vend, sid = cur.sid, top = Top(v.lines) }
	if v.mailN > 0 then r.mail, r.mailN = v.mail, v.mailN end
	if mailed then r.mailItems = mailed end
	if v.unknown > 0 then r.raw, r.mailRaw = cur.acc, mailed; self:Revalue(r) end
	table.insert(fm.runs, 1, r)
	while #fm.runs > MAX_RUNS do table.remove(fm.runs) end
	self:Touch(r.t1)
	if Ink.db.farmChat ~= false and why ~= "idle" and (r.tin or 0) >= 30 then
		local per = self:PerHour()
		Say(string.format("앵벌이 · %s %d판째 · %s · 골드 %s · 템 %s%s · 합계 |cffFFF468%s|r%s",
			r.name or "?", self:Base() + #self:SessionRuns(), Dur(r.tin), Money(r.gold, true), Money(r.best, true),
			r.mailN and string.format(" (우편으로 올 보스템 %d개 %s 포함)", r.mailN, Money(r.mail)) or "",
			Money(r.gold + r.best, true), per and (" · 정산 시간당 " .. Money(per)) or ""))
	end
	self:PaintAll()
	return r
end

-- 몹 GUID 로 새 인스턴스가 확인됨: 지난 판은 마지막으로 나왔을 때 끝 · 이번에 들어온 때부터 새 판
function M:Split(zuid)
	local fm = self:DB()
	local cur = fm.cur
	if not (cur and cur.inside) then return end
	if not cur.tx then cur.zuid = zuid; return end    -- 처음 들어온 판에서는 바뀔 일이 없다
	local entry, tE = cur.sE, cur.tE
	local info = { name = cur.name, map = cur.map, kind = cur.kind }
	cur.inside = false                                 -- 이번 들어온 뒤는 새 판 몫
	self:Finish("split")
	self:StartRun(info, entry, tE, "new")
	fm.cur.zuid = zuid
end

function M:OnEnterWorld()
	if Ink.db.farm == false then return end
	local fm = self:DB()
	local cur = fm.cur
	local t = Now()
	local inInst, typ = IsInInstance()
	if inInst and (typ == "party" or typ == "raid") then
		local name, _, _, _, _, _, _, map = GetInstanceInfo()
		name, map = plain(name), plain(map)
		if not map then return end
		local info = { name = name or "?", map = map, kind = typ }
		if cur and cur.inside and cur.map == map then
			-- 리로드 · 같은 인스턴스 안 화면 전환 · 안에서 접속 종료했다가 다시 들어옴
			if cur.seen and t - cur.seen > 120 then
				cur.tin = (cur.tin or 0) + math.max(0, cur.seen - (cur.tE or cur.seen))
				cur.tE = t
			end
			cur.seen = t
			return self:PaintAll()
		end
		if cur and cur.inside then self:ExitSegment(cur.seen or t, true) end   -- 나온 기록 없이 다른 인스턴스로
		local snap, late = self.stable and self.stable.snap, nil
		if not snap then snap, late = Snapshot(), true end
		if cur and cur.map == map and (t - (cur.tx or t)) < CONTINUE then
			self:ResolveExit(cur, snap)
			cur.inside, cur.tE, cur.sE, cur.seen, cur.cand = true, t, snap, t, nil
			if cur.farm then self:Touch(t) end
		else
			if cur then self:Finish("new") end
			self:StartRun(info, snap, t)
		end
		fm.cur.baseLate = late       -- 로딩 전 묶음이 없었다 → 다 읽히면 그걸 기준으로
	elseif cur and cur.inside then
		-- 나옴 (안에서 로그아웃한 채 오래 있었으면 마지막으로 본 시각까지만)
		local tx = t
		if cur.seen and t - cur.seen > 120 then tx = cur.seen end
		self:ExitSegment(tx, true)
		if cur.farm then self:Touch(tx) end
	end
	self:PaintAll()
end

-- 몹 GUID: Creature-0-서버-맵-zoneUID-NPC-스폰 (zoneUID 는 인스턴스마다 다르다)
function M:CheckGUID(unit)
	local fm = self:DB()
	local cur = fm.cur
	if not (cur and cur.inside) then return end
	local ok, g = pcall(UnitGUID, unit)
	g = ok and plain(g)
	if type(g) ~= "string" then return end
	local kind, map, zuid = g:match("^(%a+)%-0%-%d+%-(%d+)%-(%d+)%-%d+%-%x+$")
	if not (kind == "Creature" or kind == "Vehicle") then return end
	map, zuid = tonumber(map), tonumber(zuid)
	if map ~= cur.map or not zuid then return end
	local now = Now()
	local zm = fm.zmap[map]
	if not cur.zuid then
		cur.zuid = zuid
		if cur.pending then
			cur.pending = nil
			if not zm or zm.z ~= zuid then self:Count(cur, cur.t0) end
		end
		fm.zmap[map] = { z = zuid, t = now }
		return
	end
	if cur.zuid == zuid then
		cur.cand = nil
		if zm and zm.z == zuid then zm.t = now else fm.zmap[map] = { z = zuid, t = now } end
		return
	end
	-- 다른 몹 두 마리가 같은 새 번호를 보여 줘야 새 인스턴스로 본다
	local c = cur.cand
	if c and c.z == zuid and c.g ~= g then
		fm.zmap[map] = { z = zuid, t = now }
		self:Split(zuid)
	else
		cur.cand = { z = zuid, g = g }
	end
end

-- 시스템 메시지: 초기화 · 너무 많은 인스턴스
local function Pattern(s)
	if type(s) ~= "string" or s == "" then return end
	s = s:gsub("|1[^;]*;[^;]*;", "\1")                       -- 한글 조사(|1이;가;)는 아무 글자나
	s = s:gsub("%%%d?%$?s", "\2"):gsub("%%%d?%$?d", "\3")   -- %s · %1$s · %d
	s = s:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	s = s:gsub("\1", ".-"):gsub("\2", "(.+)"):gsub("\3", "%%d+")
	return "^" .. s
end
M.Pattern = Pattern

local function Has(msg, s) return type(s) == "string" and s ~= "" and msg:find(s, 1, true) end

function M:IsReset(msg)
	if self.resetPat == nil then self.resetPat = Pattern(_G.INSTANCE_RESET_SUCCESS) or false end
	if self.resetPat and msg:match(self.resetPat) then return true end
	if msg:find("할 수 없", 1, true) or msg:find("annot", 1, true) or msg:find("실패", 1, true) then return end
	return msg:find("초기화되었", 1, true) or msg:find("초기화됐", 1, true) or msg:find("has been reset", 1, true)
end

function M:OnSystem(msg)
	if issecret(msg) or type(msg) ~= "string" or Ink.db.farm == false then return end
	local fm = self:DB()
	local now = Now()
	if msg:find("|Hitem:", 1, true) then return self:MailMsg(msg) end
	if self:IsReset(msg) then
		local list = fm.resets
		for i = #list, 1, -1 do if now - (list[i].t or 0) > ZKEEP then table.remove(list, i) end end
		list[#list + 1] = { m = msg, t = now }
		local cur = fm.cur
		if cur and not cur.inside and cur.name and msg:find(cur.name, 1, true) then
			fm.zmap[cur.map] = nil
			self:Finish("reset")
		end
		return self:PaintAll()
	end
	local too = _G.TRANSFER_ABORT_TOO_MANY_INSTANCES
	if Has(msg, too) or msg:find("너무 많은 인스턴스", 1, true) or msg:find("too many instances", 1, true) then
		if fm.blockedAt and now - fm.blockedAt < 10 then return end
		fm.blockedAt = now
		local L = self:Limit(now)
		local nx = L.next or L.nextAll
		fm.waitUntil = nx or ((L.rows[1] and L.rows[1].t or now) + WINDOW)
		if nx then
			Say(string.format("|cffFF6B5E게임이 입장을 막았어요|r (한 시간 %d번) · 다음 자리 %s (%s 뒤)", LIMIT, When(nx), Dur(nx - now)))
		else
			Say(string.format("|cffFF6B5E게임이 입장을 막았어요|r (한 시간 %d번) · FOA 기록은 %d번뿐이라 정확한 시각은 몰라요 · 늦어도 %s", LIMIT, L.all, When(fm.waitUntil)))
		end
		self:PaintAll()
	end
end

-------------------------------------------------------------------------------
-- 보스템 (가방이 꽉 차서 못 주우면 우편으로 온다)
-------------------------------------------------------------------------------
-- 이 던전 보스 NPC 번호 · 보스 전리품 (FOA 던전 전리품 표 · 날개가 여럿이면 모두)
function M:BossData(map, name)
	self.bossCache = self.bossCache or {}
	local k = tostring(map) .. "|" .. tostring(name)
	local c = self.bossCache[k]
	if c ~= nil then return c or nil end
	local out
	for _, d in ipairs(ns.FOREVER_LOOT and ns.FOREVER_LOOT.list or {}) do
		if not d.soon and ((d.inst and d.inst == map) or (name and (d.ko == name or d.en == name or d.groupKo == name))) then
			out = out or { npc = {}, items = {} }
			for _, b in ipairs(d.bosses or {}) do
				if type(b[3]) == "number" and b[3] > 0 then out.npc[b[3]] = true end
				for _, id in ipairs(type(b[2]) == "table" and b[2] or {}) do out.items[id] = true end
			end
		end
	end
	self.bossCache[k] = out or false
	return out
end

local function IsMe(name)
	name = plain(name)
	if type(name) ~= "string" then return false end
	return (name:gsub("%-.*$", "")) == UnitName("player")
end
local function ItemId(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end

-- 판에 보스템 기대치 더하기 (src: enc 보스 알림 · won 주사위 · msg 우편 메시지 · box 우편함)
function M:Expect(src, id, n)
	local cur = self:DB().cur
	if not (cur and cur.farm and id) then return end
	if not cur.inside and Now() - (cur.tx or 0) > 900 then return end
	cur.exp = cur.exp or {}
	local t = cur.exp[src] or {}
	cur.exp[src] = t
	t[id] = (t[id] or 0) + (n or 1)
	self:PaintAll()
end

function M:OnEncLoot(_, itemID, link, qty, player)
	if not IsMe(player) then return end
	self:Expect("enc", plain(itemID) or ItemId(plain(link)), plain(qty) or 1)
end

-- 전리품 메시지: 내가 주운 것(두 번 세지 않게) · 주사위로 얻은 것 · 우편으로 보냈다는 것
local function CapPattern(s)
	if type(s) ~= "string" or s == "" then return end
	s = s:gsub("|1[^;]*;[^;]*;", "\1"):gsub("%%%d?%$?s", "\2"):gsub("%%%d?%$?d", "\3")
	s = s:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	return "^" .. s:gsub("\1", ".-"):gsub("\2", "(.+)"):gsub("\3", "(%%d+)")
end
local GOT = { "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF" }
local WON = { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "LOOT_ROLL_YOU_WON_NO_SPAM_DE", "LOOT_ROLL_YOU_WON" }
function M:LootPatterns()
	if self.pats then return self.pats end
	local p = { got = {}, won = {} }
	for _, k in ipairs(GOT) do local x = CapPattern(_G[k]); if x then p.got[#p.got + 1] = x end end
	for _, k in ipairs(WON) do local x = CapPattern(_G[k]); if x then p.won[#p.won + 1] = x end end
	self.pats = p
	return p
end
function M:OnLootMsg(msg)
	if issecret(msg) or type(msg) ~= "string" or not msg:find("|Hitem:", 1, true) then return end
	local cur = self:DB().cur
	if not (cur and cur.farm) then return end
	local p = self:LootPatterns()
	for _, pat in ipairs(p.got) do
		local link, n = msg:match(pat)
		local id = ItemId(link)
		if id then
			if cur.inside then
				cur.got = cur.got or {}
				cur.got[id] = (cur.got[id] or 0) + (tonumber(n) or 1)
			end
			return
		end
	end
	for _, pat in ipairs(p.won) do
		local id = ItemId((msg:match(pat)))
		if id then return self:Expect("won", id, 1) end
	end
	self:MailMsg(msg)
end
-- "… 우편으로 …" 메시지에 아이템 링크가 있으면 우편으로 올 것
function M:MailMsg(msg)
	if not (msg:find("우편", 1, true) or msg:lower():find("mail", 1, true)) then return end
	for link, rest in msg:gmatch("(|Hitem:[^|]+|h[^|]*|h)|?r?([^|]*)") do
		local id = ItemId(link)
		if id then self:Expect("msg", id, tonumber(rest:match("^%s*[xX](%d+)")) or 1) end
	end
end

-- 혼자 · 개인 전리품일 때 연 보스 시체 창: 거기 있던 내 보스템 (가방이 꽉 차 못 주워도)
local function SoloOrPersonal()
	if not (IsInGroup and IsInGroup()) then return true end
	if C_PartyInfo and C_PartyInfo.GetLootMethod and Enum and Enum.LootMethod then
		local ok, m = pcall(C_PartyInfo.GetLootMethod)
		if ok and m == Enum.LootMethod.Personal then return true end
	end
	return false
end
function M:OnLootOpened()
	local cur = self:DB().cur
	if not (cur and cur.farm and cur.inside) or not SoloOrPersonal() then return end
	if not (GetNumLootItems and GetLootSlotLink and GetLootSourceInfo) then return end
	local bd = self:BossData(cur.map, cur.name)
	if not bd then return end
	for i = 1, (GetNumLootItems() or 0) do
		local id = ItemId(plain(GetLootSlotLink(i)))
		if id then
			local _, _, qty = GetLootSlotInfo(i)
			local src = { GetLootSourceInfo(i) }
			for j = 1, #src, 2 do
				local g = plain(src[j])
				local npc = type(g) == "string" and tonumber((select(6, strsplit("-", g))))
				if npc and bd.npc[npc] then
					cur.exp = cur.exp or {}
					cur.exp.corpse = cur.exp.corpse or {}
					local c = cur.exp.corpse[g] or {}
					cur.exp.corpse[g] = c
					local q = plain(src[j + 1]) or plain(qty) or 1
					if q > (c[id] or 0) then c[id] = q end
				end
			end
		end
	end
	self:PaintAll()
end

-- 우편함: 시스템 우편 속 보스템 → 도착 시각이 걸친 판에 (이미 "우편으로 올 것"으로 센 것은 짝만 맞춘다)
local MAIL_KEEP = 30 * 86400
local AH_SUBJ = { "AUCTION_EXPIRED_MAIL_SUBJECT", "AUCTION_REMOVED_MAIL_SUBJECT", "AUCTION_OUTBID_MAIL_SUBJECT",
	"AUCTION_WON_MAIL_SUBJECT", "AUCTION_SOLD_MAIL_SUBJECT" }
function M:IsAuctionMail(i, subject)
	if GetInboxInvoiceInfo then
		local ok, kind = pcall(GetInboxInvoiceInfo, i)
		if ok and kind then return true end
	end
	if type(subject) ~= "string" then return false end
	self.ahPats = self.ahPats or {}
	if #self.ahPats == 0 then for _, k in ipairs(AH_SUBJ) do local x = Pattern(_G[k]); if x then self.ahPats[#self.ahPats + 1] = x end end end
	for _, pat in ipairs(self.ahPats) do if subject:match(pat) then return true end end
	return false
end

function M:RunAt(t, items)
	local fm = self:DB()
	local function ok(r)
		local bd = self:BossData(r.map, r.name)
		if not bd then return false end
		for _, it in ipairs(items) do if bd.items[it[1]] then return true end end
		return false
	end
	local cur = fm.cur
	if cur and cur.farm and t >= cur.t0 and t <= Now() + 60 and ok(cur) then return cur, true end
	local tail
	for _, r in ipairs(fm.runs) do               -- 최근 판부터
		if t >= (r.t0 or 0) and t <= (r.t1 or 0) + 900 and ok(r) then
			if t <= (r.t1 or 0) + 60 then return r end
			tail = tail or r
		end
	end
	return tail
end

function M:AddMail(r, items, isCur)
	if isCur then
		for _, it in ipairs(items) do self:Expect("box", it[1], it[2]) end
		return
	end
	local add, any = {}, false
	r.mailClaim = r.mailClaim or {}
	for _, it in ipairs(items) do
		local id, n = it[1], it[2]
		local have = ((r.mailItems or {})[id] or 0) - (r.mailClaim[id] or 0)
		local c = math.min(n, math.max(0, have))
		if c > 0 then r.mailClaim[id] = (r.mailClaim[id] or 0) + c; n = n - c end
		if n > 0 then add[id] = (add[id] or 0) + n; any = true end
	end
	if not any then return end
	local v = self:Value({ m = 0, i = {} }, add)
	if v.mailN == 0 then return end
	r.best, r.vend = r.best + v.best, (r.vend or 0) + v.vend
	r.mail, r.mailN = (r.mail or 0) + v.mail, (r.mailN or 0) + v.mailN
	r.mailItems = r.mailItems or {}
	for id, n in pairs(add) do
		r.mailItems[id] = (r.mailItems[id] or 0) + n
		r.mailClaim[id] = (r.mailClaim[id] or 0) + n
	end
	r.top = r.top or {}
	for _, l in ipairs(v.lines) do
		if l[3] > 0 then r.top[#r.top + 1] = { l[1], l[2], l[3], l[4], 1 } end
	end
	table.sort(r.top, function(x, y) if x[3] ~= y[3] then return x[3] > y[3] end return x[1] < y[1] end)
	while #r.top > 8 do table.remove(r.top) end
	for _, h in ipairs(self:DB().hist) do
		if h.sid and h.sid == r.sid then h.best, h.total = (h.best or 0) + v.best, (h.total or 0) + v.best end
	end
	self:PaintAll()
	return v.mail, v.mailN
end

function M:ScanMail()
	if Ink.db.farm == false or not (GetInboxNumItems and GetInboxHeaderInfo and GetInboxItem) then return end
	local fm = self:DB()
	local now = Now()
	fm.mailDone = fm.mailDone or {}
	for k, t in pairs(fm.mailDone) do if now - t > MAIL_KEEP + 86400 then fm.mailDone[k] = nil end end
	local found = {}
	for i = 1, (GetInboxNumItems() or 0) do
		local _, _, sender, subject, _, cod, daysLeft, hasItem, _, wasReturned, _, canReply, isGM = GetInboxHeaderInfo(i)
		sender, subject, daysLeft = plain(sender), plain(subject), plain(daysLeft)
		if hasItem and (cod or 0) == 0 and not wasReturned and not canReply and not isGM and type(daysLeft) == "number"
			and not self:IsAuctionMail(i, subject) then
			local items, ids = {}, {}
			for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
				local _, itemID, _, count = GetInboxItem(i, a)
				itemID = plain(itemID)
				if itemID then items[#items + 1] = { itemID, plain(count) or 1 }; ids[#ids + 1] = itemID end
			end
			if #items > 0 then
				local expiry = now + daysLeft * 86400
				local key = (sender or "?") .. "|" .. (subject or "?") .. "|" .. math.floor(expiry / 600) .. "|" .. table.concat(ids, ",")
				if not fm.mailDone[key] then found[#found + 1] = { key = key, t = expiry - MAIL_KEEP, items = items } end
			end
		end
	end
	table.sort(found, function(a, b) return a.t < b.t end)
	local sum, n, where, seen = 0, 0, {}, {}
	for _, m in ipairs(found) do
		fm.mailDone[m.key] = now
		local r, isCur = self:RunAt(m.t, m.items)
		if r then
			local v, k = self:AddMail(r, m.items, isCur)
			if v and k and k > 0 then
				sum, n = sum + v, n + k
				local label = (r.name or "?") .. " " .. HM(r.t0)
				if not seen[label] then seen[label] = true; where[#where + 1] = label end
			end
		end
	end
	if n > 0 then
		Say(string.format("우편으로 온 보스템 %d개를 그 판에 더했어요 · %s 판 · %s", n, table.concat(where, " · "), Money(sum, true)))
	end
end

function M:Tick()
	if Ink.db.farm == false then return self:PaintMini() end
	self:Stabilize()
	local fm = self:DB()
	local cur = fm.cur
	local now = Now()
	local s = fm.sess
	if s and not (cur and cur.farm) and now - (s.last or s.t0 or now) > IDLE then self:Archive() end   -- 오래 쉰 정산은 지난 정산으로
	if cur and cur.inside then
		cur.seen = now
		if cur.pending and now - (cur.tE or now) > PENDING_MAX then
			cur.pending = nil
			self:Count(cur, cur.t0)        -- 몹 GUID 를 못 봤다 → 새 인스턴스로 친다
		end
	elseif cur and cur.tx and now - cur.tx > CONTINUE then
		self:Finish("idle")
	end
	if fm.waitUntil and now >= fm.waitUntil then
		fm.waitUntil = nil
		local L = self:Limit(now)
		if Ink.db.farmAlert ~= false and L.n < LIMIT then
			if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.RAID_WARNING or 8959, "Master") end
			Say(string.format("|cff6FD39A인스 입장 자리가 났어요|r · 최근 한 시간 %d / %d", L.n, LIMIT))
		end
	end
	self:PaintAll()
end

-------------------------------------------------------------------------------
-- 귀속 · 초기화
-------------------------------------------------------------------------------
function M:Lockouts()
	local out = {}
	if not (GetNumSavedInstances and GetSavedInstanceInfo) then return out end
	local now = Now()
	local okN, n = pcall(GetNumSavedInstances)
	for i = 1, (okN and plain(n) or 0) do
		local ok, name, _, reset, _, locked, extended, _, isRaid, _, diffName, numEnc, prog = pcall(GetSavedInstanceInfo, i)
		name, reset = ok and plain(name), ok and plain(reset)
		if name and (locked or extended) and type(reset) == "number" and reset > 0 then
			out[#out + 1] = { name = name, at = now + reset, raid = isRaid, enc = plain(numEnc), prog = plain(prog), diff = plain(diffName) }
		end
	end
	table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.name < b.name end)
	return out
end

local function UntilReset(fn)
	if not (C_DateAndTime and C_DateAndTime[fn]) then return end
	local ok, s = pcall(C_DateAndTime[fn])
	if ok and type(s) == "number" and s > 0 then return s end
end

-------------------------------------------------------------------------------
-- 던전별 (최근 판들)
-------------------------------------------------------------------------------
function M:ByDungeon()
	local by, list = {}, {}
	for _, r in ipairs(self:DB().runs) do
		local k = r.name or "?"
		local x = by[k]
		if not x then x = { name = k, n = 0, v = 0, tin = 0 }; by[k] = x; list[#list + 1] = x end
		x.n, x.v, x.tin = x.n + 1, x.v + r.gold + r.best, x.tin + (r.tin or 0)
	end
	table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
	return list
end

-------------------------------------------------------------------------------
-- 작은 표시줄 (던전 안 · 나온 뒤 15분)
-------------------------------------------------------------------------------
function M:BuildMini()
	local f = CreateFrame("Button", "FOAFarmMini", Ink.root)
	f:SetSize(430, 26)
	f:SetFrameStrata("MEDIUM")
	f.bg = Ink:Round(f, "BACKGROUND", true, false)
	f.bg:SetAllPoints()
	f.bg:SetVertexColor(0.04, 0.045, 0.06, 0.82)
	f.t = Ink:Text(f, F.semi, 11, C.text, "CENTER")
	f.t:SetPoint("CENTER")
	f.t:SetWidth(418)
	f:RegisterForClicks("AnyUp")
	f:SetScript("OnClick", function() M:Toggle() end)
	f:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine("앵벌이 정산", 1, 0.96, 0.41)
		GameTooltip:AddLine("클릭: 정산 창 · 편집 모드에서 옮겨요 · 설정 > 던전 > 앵벌이 정산에서 끄기", 0.75, 0.77, 0.8, true)
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f:Hide()
	f.acc = 0
	f:SetScript("OnUpdate", function(self, el)
		self.acc = self.acc + el
		if self.acc >= 1 then self.acc = 0; M:PaintMini(true) end
	end)
	Ink:Movable("farmMini", "앵벌이 정산", f, "center", 745, 76, 430, 26)
	self.mini = f
	return f
end

function M:LimitShort(L)
	local s = string.format("입장 %d/%d", L.n, LIMIT)
	if L.all > L.n then s = s .. string.format(" (계정 %d)", L.all) end
	if L.n >= LIMIT and L.next then return "|cffFFB75A입장 꽉 참 · " .. Dur(L.next - Now()) .. " 뒤|r" end
	if L.n == LIMIT - 1 or L.all >= LIMIT then return "|cffFFB75A" .. s .. "|r" end
	return s
end

function M:PaintMini(clockOnly)
	local f = self.mini
	if not f then return end
	local fm = self:DB()
	local cur = fm.cur
	local now = Now()
	local on = Ink.db.farm ~= false and Ink.db.farmMini ~= false
	local last = fm.runs[1]
	local live = on and cur and cur.farm and (cur.inside or (now - (cur.tx or 0)) < 900)
	local done = on and not live and not (cur and cur.inside) and last and fm.sess and last.sid == fm.sess.sid and (now - (last.t1 or 0)) < 900
	if not (live or done) then f:Hide(); return end
	if not clockOnly or not self.miniVal then
		self.miniVal = live and self:CurValue(cur).total or nil
		self.miniPH = self:PerHour()
		self.miniLim = self:LimitShort(self:Limit(now))
	end
	local ph = self.miniPH and Money(self.miniPH) or "—"
	if live then
		f.t:SetText(string.format("|cffFFF468%s|r %d판 %s%s  ·  이번 판 %s  ·  시간당 %s  ·  %s",
			cur.name or "?", self:RunCount(), Clock(self:CurTime(cur)), cur.inside and "" or " |cff8E939B밖|r", Money(self.miniVal or 0, true), ph, self.miniLim))
	else
		f.t:SetText(string.format("|cffFFF468%s|r %d판 끝 %s (%s)  ·  시간당 %s  ·  %s",
			last.name or "?", self:RunCount(), Money(last.gold + last.best, true), Dur(last.tin), ph, self.miniLim))
	end
	f:Show()
end

-------------------------------------------------------------------------------
-- 창
-------------------------------------------------------------------------------
local W, H = 820, 610
local function Btn(parent, text, w, fn, h)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h or 24)
	b.bg = Ink:Round(b, "BACKGROUND", true, false)
	b.bg:SetAllPoints()
	b.bg:SetVertexColor(1, 1, 1, 0.06)
	b.t = Ink:Text(b, F.semi, 11, C.soft, "CENTER")
	b.t:SetPoint("CENTER")
	b.t:SetText(text)
	b:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0.12)
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(self.tip, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(self) self.bg:SetVertexColor(1, 1, 1, 0.06); GameTooltip:Hide() end)
	b:RegisterForClicks("AnyUp")
	b:SetScript("OnClick", fn)
	return b
end

local function Card(parent, w, h)
	local c = CreateFrame("Frame", nil, parent)
	c:SetSize(w, h)
	c.bg = Ink:Round(c, "BACKGROUND", true, false)
	c.bg:SetAllPoints()
	c.bg:SetVertexColor(1, 1, 1, 0.035)
	c.label = Ink:Text(c, F.semi, 11, C.muted, "LEFT")
	c.label:SetPoint("TOPLEFT", 12, -10)
	c.value = Ink:Text(c, F.bold, 18, C.text, "LEFT")
	c.value:SetPoint("TOPLEFT", c.label, "BOTTOMLEFT", 0, -6)
	c.value:SetWidth(w - 24)
	c.sub = Ink:Text(c, F.sans, 10, C.muted, "LEFT")
	c.sub:SetPoint("TOPLEFT", c.value, "BOTTOMLEFT", 0, -5)
	c.sub:SetWidth(w - 24)
	c:EnableMouse(true)
	c:SetScript("OnEnter", function(self)
		if not self.tipFn then return end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		self.tipFn(GameTooltip)
		GameTooltip:Show()
	end)
	c:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return c
end

local COLS = { { "#", 28, "RIGHT" }, { "던전", 150, "LEFT" }, { "시작", 72, "LEFT" }, { "걸린 시간", 76, "LEFT" },
	{ "골드", 104, "RIGHT" }, { "아이템", 112, "RIGHT" }, { "합계", 116, "RIGHT" }, { "시간당", 104, "RIGHT" } }

function M:Build()
	local f = CreateFrame("Frame", "FOAFarmFrame", Ink.root)
	f:SetSize(W, H)
	f:SetPoint("CENTER", 0, 30)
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
	tinsert(UISpecialFrames, "FOAFarmFrame")

	f.eyebrow = Ink:Text(f, F.semi, 10, C.accent, "LEFT")
	f.eyebrow:SetPoint("TOPLEFT", 20, -16)
	f.eyebrow:SetText("FARMING")
	f.title = Ink:Text(f, F.bold, 18, C.text, "LEFT")
	f.title:SetPoint("TOPLEFT", f.eyebrow, "BOTTOMLEFT", 0, -4)
	f.title:SetText("앵벌이 정산")
	f.sub = Ink:Text(f, F.sans, 11, C.muted, "LEFT")
	f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
	f.sub:SetWidth(W - 330)

	f.close = Btn(f, "닫기", 56, function() f:Hide() end)
	f.close:SetPoint("TOPRIGHT", -16, -16)
	f.newSess = Btn(f, "정산 새로", 76, function() M:NewSession() end)
	f.newSess.tip = "지금까지 판을 지난 정산으로 넘기고 새로 계산해요 (두 시간 넘게 안 돌면 저절로 새로 시작해요)"
	f.newSess:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
	f.endRun = Btn(f, "판 끝내기", 76, function()
		if M:DB().cur then M:Finish("manual") else Say("지금 진행 중인 판이 없어요") end
	end)
	f.endRun.tip = "지금 판을 여기서 끊어요 · 보통은 초기화하면 저절로 끝나요 (초기화 메시지를 못 본 파티원일 때 · 다음에 들어가면 새 판)"
	f.endRun:SetPoint("RIGHT", f.newSess, "LEFT", -6, 0)

	-- 위 카드 4개
	local cw = math.floor((W - 32 - 30) / 4)
	f.cards = {}
	for i = 1, 4 do
		local c = Card(f, cw, 78)
		c:SetPoint("TOPLEFT", 16 + (i - 1) * (cw + 10), -86)
		f.cards[i] = c
	end
	f.cards[1].label:SetText("이번 판")
	f.cards[2].label:SetText("판당 평균")
	f.cards[3].label:SetText("시간당")
	f.cards[4].label:SetText("이번 정산 합계")
	local function Mini(parent, text, fn, tip)
		local b = Btn(parent, text, 20, fn, 18)
		b.tip = tip
		return b
	end
	local c4 = f.cards[4]
	c4.plus = Mini(c4, "+", function() M:SetRunCount(M:RunCount() + 1) end,
		"판 수 +1 · FOA 를 켜기 전에 돈 판을 넣어요 (/앵벌 판 3 처럼 바로 맞출 수도 있어요 · 수익은 FOA 가 본 판만)")
	c4.plus:SetPoint("TOPRIGHT", -8, -6)
	c4.minus = Mini(c4, "-", function() M:SetRunCount(M:RunCount() - 1) end, "판 수 -1")
	c4.minus:SetPoint("RIGHT", c4.plus, "LEFT", -4, 0)

	-- 입장 제한 · 귀속
	local hw = math.floor((W - 32 - 10) / 2)
	local lim = Card(f, hw, 96)
	lim:SetPoint("TOPLEFT", 16, -174)
	lim.label:SetText("인스 입장 · 최근 한 시간")
	lim.plus = Mini(lim, "+", function() M:AdjustEntries(1) end,
		"입장 +1 · FOA 가 모르는 입장 (FOA 를 켜기 전 · 다른 컴퓨터) · 시각은 FOA 가 본 첫 입장 바로 앞으로 어림해요 (/앵벌 입장 +1 20 → 20분 전)")
	lim.plus:SetPoint("TOPRIGHT", -8, -6)
	lim.minus = Mini(lim, "-", function() M:AdjustEntries(-1) end, "입장 -1 · 직접 더한 것부터 빼요")
	lim.minus:SetPoint("RIGHT", lim.plus, "LEFT", -4, 0)
	lim.value:SetWidth(70)
	lim.pips = {}
	for i = 1, LIMIT do
		local p = Ink:Round(lim, "ARTWORK", true, false)
		p:SetSize(18, 8)
		p:SetPoint("LEFT", lim.value, "RIGHT", 6 + (i - 1) * 22, 0)
		lim.pips[i] = p
	end
	lim.sub2 = Ink:Text(lim, F.sans, 10, C.dim, "LEFT")
	lim.sub2:SetPoint("TOPLEFT", lim.sub, "BOTTOMLEFT", 0, -4)
	lim.sub2:SetWidth(hw - 24)
	f.lim = lim
	local lk = Card(f, hw, 96)
	lk:SetPoint("TOPLEFT", lim, "TOPRIGHT", 10, 0)
	lk.label:SetText("귀속 · 초기화")
	lk.value:Hide(); lk.sub:Hide()
	lk.lines = {}
	for i = 1, 4 do
		local t = Ink:Text(lk, F.sans, 11, C.soft, "LEFT")
		t:SetPoint("TOPLEFT", lk.label, "BOTTOMLEFT", 0, -6 - (i - 1) * 16)
		t:SetWidth(hw - 24)
		lk.lines[i] = t
	end
	f.lk = lk

	-- 판 목록
	local top = -284
	f.head = {}
	local x = 16
	for i, col in ipairs(COLS) do
		local t = Ink:Text(f, F.semi, 10, C.muted, col[3])
		t:SetPoint("TOPLEFT", x + 6, top)
		t:SetWidth(col[2] - 8)
		t:SetText(col[1])
		f.head[i] = t
		x = x + col[2]
	end
	f.rows = {}
	for i = 1, ROWS do
		local r = CreateFrame("Button", nil, f)
		r:SetSize(W - 32, 26)
		r:SetPoint("TOPLEFT", 16, top - 18 - (i - 1) * 28)
		r.bg = Ink:Round(r, "BACKGROUND", true, false)
		r.bg:SetAllPoints()
		r.bg:SetVertexColor(1, 1, 1, 0.025)
		r.c = {}
		local cx = 0
		for j, col in ipairs(COLS) do
			local t = Ink:Text(r, j == 2 and F.semi or F.sans, 12, j == 1 and C.dim or C.soft, col[3])
			t:SetPoint("LEFT", cx + 6, 0)
			t:SetWidth(col[2] - 8)
			r.c[j] = t
			cx = cx + col[2]
		end
		r:SetScript("OnEnter", function(self) self.bg:SetVertexColor(1, 1, 1, 0.07); M:RowTip(self) end)
		r:SetScript("OnLeave", function(self) self.bg:SetVertexColor(1, 1, 1, 0.025); GameTooltip:Hide() end)
		f.rows[i] = r
	end
	f.empty = Ink:Text(f, F.sans, 12, C.muted, "LEFT")
	f.empty:SetPoint("TOPLEFT", 30, top - 34)
	f.empty:SetWidth(W - 80)
	f.empty:SetWordWrap(true)
	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, d) M.ofs = math.max(0, (M.ofs or 0) - d * 3); M:Paint() end)

	-- 아래
	f.mode = Btn(f, "", 236, function()
		Ink.db.farmValue = (Ink.db.farmValue == "vendor") and "ah" or "vendor"
		M.miniVal = nil
		M:Paint()
		M:PaintMini()
	end)
	f.mode:SetPoint("BOTTOMLEFT", 16, 14)
	f.mode.tip = "경매장 시세: FOA 경매장 가격 스캔으로 기억한 최저 단가에서 수수료 5%를 뺀 값 (상인가보다 낮으면 상인가) · 매물이 3개 미만이면 상인가 25배 · 5골드 중 큰 값까지만 · 귀속 · 회색 아이템은 늘 상인가 · 끝난 판은 끝날 때 값으로 남아요"
	f.foot = Ink:Text(f, F.sans, 10, C.dim, "LEFT")
	f.foot:SetPoint("LEFT", f.mode, "RIGHT", 12, 0)
	f.foot:SetWidth(W - 290)
	f.foot:SetWordWrap(true)
	f.foot:SetText("같은 인스턴스 = 한 판 (죽거나 잠깐 나와도) · 초기화하면 새 판 · 두 시간 쉬면 정산 새로 · 밖에서 판 것 · 수리비는 안 셈 · |cffE3C07A*|r 우편으로 오는 보스템 포함")
	self.frame = f
	return f
end

local function Paint3(t, col) t:SetTextColor(col[1], col[2], col[3]) end

function M:Paint()
	local f = self.frame
	if not (f and f:IsShown()) then return end
	local fm = self:DB()
	local cur = fm.cur
	local now = Now()
	local farmCur = cur and cur.farm and cur or nil

	local status
	if Ink.db.farm == false then
		status = "|cffFF6B5E꺼져 있어요 · 설정 > 던전 > 앵벌이 정산|r"
	elseif farmCur and farmCur.inside then
		status = "지금 |cffFFF468" .. (farmCur.name or "?") .. "|r 안 · 나와서 초기화하면 이 판이 끝나요"
	elseif farmCur then
		status = (farmCur.name or "?") .. "에서 나옴 · 초기화하고 들어가면 새 판 (그대로 들어가면 같은 판)"
	elseif cur and cur.inside then
		status = (cur.name or "?") .. " (공격대) · 판 정산에서 빼요 · 설정에서 \"공격대도 앵벌이로\""
	else
		status = "던전에 들어가면 저절로 시작해요"
	end
	f.sub:SetText(status)
	f.mode.t:SetText(Ink.db.farmValue == "vendor" and "아이템 값: 상인가만" or "아이템 값: 경매장 시세 (없으면 상인가)")

	-- 카드 1: 이번 판
	local c1 = f.cards[1]
	if farmCur then
		local d, tin = self:CurValue(farmCur), self:CurTime(farmCur)
		c1.value:SetText(Money(d.total, true))
		c1.sub:SetText((farmCur.name or "?") .. " · " .. self:RunCount() .. "판째 · " .. Dur(tin) .. (farmCur.inside and "" or " · 밖"))
		c1.tipFn = function(tt) M:LootTip(tt, farmCur.name, d.gold, d.best, d.vend, d.lines, tin) end
	else
		c1.value:SetText("—")
		c1.sub:SetText("진행 중인 판 없음")
		c1.tipFn = nil
	end
	-- 카드 2: 판당 평균
	local avg, avgT, nr = self:Average()
	f.cards[2].value:SetText(avg and Money(avg, true) or "—")
	f.cards[2].sub:SetText(avg and ("끝낸 판 " .. nr .. "개 · 한 판 " .. Dur(avgT)) or "판을 하나 끝내면 나와요")
	f.cards[2].tipFn = function(tt)
		tt:AddLine("던전별 (최근 " .. #fm.runs .. "판)", 1, 0.96, 0.41)
		local list = M:ByDungeon()
		if #list == 0 then tt:AddLine("아직 끝낸 판이 없어요", 0.7, 0.72, 0.75) end
		for i = 1, math.min(8, #list) do
			local x = list[i]
			tt:AddDoubleLine(string.format("%s %d판 · 한 판 %s", x.name, x.n, Dur(x.tin / x.n)),
				string.format("판당 %s%s", Money(x.v / x.n, true), x.tin >= 300 and ("  · 시간당 " .. Money(x.v * 3600 / x.tin)) or ""),
				0.85, 0.86, 0.88, 0.95, 0.94, 0.9)
		end
		tt:AddLine("시간당 = 던전 안에 있던 시간 기준", 0.56, 0.58, 0.61)
	end
	-- 카드 3 · 4: 정산
	local st, el = self:SessionTotal()
	local ph = (st and el and el >= 300) and st.total * 3600 / el or nil
	f.cards[3].value:SetText(ph and Money(ph, true) or "—")
	f.cards[3].sub:SetText(st and ("정산 " .. Dur(el) .. "째" .. (el < 300 and " · 5분 지나면 나와요" or " · 걷는 시간 포함")) or "정산 전")
	f.cards[3].tipFn = function(tt)
		tt:AddLine("시간당 = 이번 정산 합계 ÷ 정산 시작부터 걸린 시간", 1, 1, 1, true)
		tt:AddLine("판 사이 초기화하러 걷는 시간까지 들어가요 · 밖에서 오래 쉬는 동안은 멈춰 있어요", 0.7, 0.72, 0.75, true)
		if st and st.tin >= 300 then tt:AddLine("던전 안에 있던 시간만 치면 시간당 " .. Money(st.total * 3600 / st.tin, true), 0.44, 0.83, 0.6) end
	end
	f.cards[4].value:SetText(st and Money(st.total, true) or "—")
	f.cards[4].sub:SetText(st and ("골드 " .. Money(st.gold, true) .. " · 템 " .. Money(st.best, true)) or "첫 판에 시작해요")
	f.cards[4].tipFn = function(tt)
		if st then
			M:LootTip(tt, "이번 정산 (" .. M:RunCount() .. "판)", st.gold, st.best, st.vend, st.lines, el)
			if M:Base() > 0 then tt:AddLine("FOA 를 켜기 전 " .. M:Base() .. "판은 판 수에만 · 돈은 FOA 가 본 판만", 0.56, 0.58, 0.61, true) end
		end
		local h = fm.hist
		if #h > 0 then
			tt:AddLine(" ")
			tt:AddLine("지난 정산", 0.89, 0.75, 0.48)
			for i = 1, math.min(6, #h) do
				local x = h[i]
				tt:AddDoubleLine(When(x.t0) .. " · " .. (x.where or "") .. " " .. x.n .. "판 · " .. Dur(x.t1 - x.t0),
					Money(x.total, true) .. (x.ph and ("  (시간당 " .. Money(x.ph) .. ")") or ""), 0.75, 0.77, 0.8, 0.95, 0.94, 0.9)
			end
		end
	end

	-- 입장 제한
	local L = self:Limit(now)
	local lim = f.lim
	local full = L.n >= LIMIT
	local warn = full or L.all >= LIMIT
	lim.value:SetText(string.format("%d / %d", L.n, LIMIT))
	Paint3(lim.value, full and C.orange or C.text)
	for i, p in ipairs(lim.pips) do
		local col = full and C.orange or C.accent
		if i <= L.n then p:SetVertexColor(col[1], col[2], col[3], 0.9) else p:SetVertexColor(1, 1, 1, 0.1) end
	end
	if full and L.next then
		lim.sub:SetText("|cffFFB75A꽉 찼어요|r · 다음 자리 " .. When(L.next) .. " (" .. Dur(L.next - now) .. " 뒤)")
	elseif L.n > 0 then
		lim.sub:SetText(string.format("새 인스턴스 %d번 더 · 가장 오래된 입장이 %s에 빠져요", LIMIT - L.n, When(L.oldest + WINDOW)))
	else
		lim.sub:SetText("최근 한 시간 동안 새로 들어간 인스턴스가 없어요")
	end
	local extra = {}
	if L.all > L.n then
		extra[#extra + 1] = (warn and not full and "|cffFFB75A" or "") .. "계정 전체 " .. L.all .. "번" .. ((L.all >= LIMIT and L.nextAll) and (" · 계정 기준이면 " .. When(L.nextAll)) or "") .. (warn and not full and "|r" or "")
	end
	if L.blocked then extra[#extra + 1] = "|cffFF6B5E게임이 막음 " .. Dur(now - L.blocked) .. " 전|r" end
	local parts = {}
	for name, n in pairs(L.per) do parts[#parts + 1] = name .. " " .. n end
	table.sort(parts)
	if #parts > 0 then extra[#extra + 1] = table.concat(parts, " · ") end
	lim.sub2:SetText(#extra > 0 and table.concat(extra, "  ·  ") or "이미 있던 인스턴스에 다시 들어가는 건 안 세요")
	lim.tipFn = function(tt)
		tt:AddLine("인스 입장 제한 (포에버)", 1, 0.96, 0.41)
		tt:AddLine("새 인스턴스에 들어갈 때마다 하나 · 한 시간이 지나면 하나씩 빠져요 (2026-11-20 핫픽스부터 한 시간 5번 · 하루 제한 없음)", 0.85, 0.86, 0.88, true)
		tt:AddLine("캐릭터 기준인지 계정 기준인지 발표가 없어서 이 캐릭터와 계정 전체(FOA 를 쓴 캐릭터)를 같이 보여 줘요", 0.7, 0.72, 0.75, true)
		if #L.rows > 0 then
			tt:AddLine(" ")
			for _, e in ipairs(L.rows) do
				local who = e.c == L.me and "" or (" |cff8E939B" .. (e.c or "?"):gsub("%-.*$", "") .. "|r")
				tt:AddDoubleLine(When(e.t) .. "  " .. (e.name or "?") .. who, When(e.t + WINDOW) .. "에 빠짐 (" .. Dur(e.t + WINDOW - now) .. " 뒤)",
					0.85, 0.86, 0.88, 0.7, 0.72, 0.75)
			end
		end
		tt:AddLine(" ")
		tt:AddLine("FOA 를 켜기 전이나 다른 컴퓨터에서 들어간 건 몰라요 · 게임이 막으면 그 시각도 기록해요", 0.56, 0.58, 0.61, true)
	end

	-- 귀속 · 초기화
	local lines = {}
	for _, x in ipairs(self:Lockouts()) do
		local prog = (x.enc and x.enc > 0) and string.format(" %d/%d", x.prog or 0, x.enc) or ""
		lines[#lines + 1] = string.format("|cffF3F2EE%s|r%s · %s (%s 뒤)", x.name, prog, When(x.at), Dur(x.at - now))
		if #lines >= 3 then break end
	end
	if #lines == 0 then lines[1] = "귀속된 인스턴스 없음" end
	local wk, dy = UntilReset("GetSecondsUntilWeeklyReset"), UntilReset("GetSecondsUntilDailyReset")
	local rl = {}
	if wk then rl[#rl + 1] = "주간 초기화 " .. When(now + wk) .. " (" .. Dur(wk) .. " 뒤)" end
	if dy then rl[#rl + 1] = "일일 " .. When(now + dy) end
	if #rl > 0 then lines[#lines + 1] = "|cff8E939B" .. table.concat(rl, " · ") .. "|r" end
	for i, t in ipairs(f.lk.lines) do t:SetText(lines[i] or "") end

	-- 판 목록 (진행 중인 판이 맨 위)
	local list = {}
	if farmCur then
		local cd = self:CurValue(farmCur)
		list[1] = { live = true, name = farmCur.name, t0 = farmCur.t0, tin = self:CurTime(farmCur), gold = cd.gold, best = cd.best, vend = cd.vend,
			lines = cd.lines, inside = farmCur.inside, mailN = cd.mailN > 0 and cd.mailN or nil }
	end
	local runs = self:SessionRuns()
	for _, r in ipairs(runs) do list[#list + 1] = r end
	self.ofs = math.min(self.ofs or 0, math.max(0, #list - ROWS))
	for i, row in ipairs(f.rows) do
		local idx = (self.ofs or 0) + i
		local r = list[idx]
		row:SetShown(r ~= nil)
		row.r = r
		if r then
			local v = r.gold + r.best
			row.c[1]:SetText(r.live and ("▶" .. self:RunCount()) or tostring(self:Base() + #runs - (idx - (farmCur and 2 or 1))))
			row.c[2]:SetText(r.name or "?")
			Paint3(row.c[2], r.live and C.accent or C.text)
			row.c[3]:SetText(HM(r.t0))
			row.c[4]:SetText(Dur(r.tin) .. (r.live and not r.inside and " · 밖" or ""))
			row.c[5]:SetText(Money(r.gold, true))
			row.c[6]:SetText(Money(r.best, true) .. (r.mailN and "|cffE3C07A*|r" or ""))
			row.c[7]:SetText(Money(v, true))
			row.c[8]:SetText((r.tin or 0) >= 60 and Money(v * 3600 / r.tin) or "—")
		end
	end
	f.empty:SetShown(#list == 0)
	f.empty:SetText("아직 정산할 판이 없어요.\n던전에 들어가면 저절로 판이 시작되고, 나와서 초기화하면 한 판으로 정리돼요.")
end

function M:LootTip(tt, title, gold, best, vend, lines, sec)
	tt:AddDoubleLine(title or "", Money(gold + best, true), 1, 0.96, 0.41, 1, 0.96, 0.41)
	tt:AddDoubleLine("골드 (주운 돈 · 안에서 판 돈)", Money(gold, true), 0.75, 0.77, 0.8, 0.95, 0.94, 0.9)
	tt:AddDoubleLine("아이템 (늘어난 것 - 쓴 것)", Money(best, true), 0.75, 0.77, 0.8, 0.95, 0.94, 0.9)
	local mail = 0
	for _, l in ipairs(lines or {}) do if l[5] then mail = mail + (l[3] or 0) end end
	if mail > 0 then tt:AddDoubleLine("  그중 우편으로 오는 보스템", Money(mail, true), 0.89, 0.75, 0.48, 0.89, 0.75, 0.48) end
	if vend and math.floor(vend + 0.5) ~= math.floor(best + 0.5) then
		tt:AddDoubleLine("  다 상인에게 팔면", Money(vend, true), 0.56, 0.58, 0.61, 0.7, 0.72, 0.75)
	end
	if sec and sec > 0 then tt:AddDoubleLine("시간", Dur(sec), 0.56, 0.58, 0.61, 0.7, 0.72, 0.75) end
	local shown = 0
	for _, l in ipairs(lines or {}) do
		if shown >= 12 then break end
		if (l[3] or 0) ~= 0 then
			local _, _, name, q = self:Unit(l[1])
			local col = ITEM_QUALITY_COLORS and q and ITEM_QUALITY_COLORS[q]
			if shown == 0 then tt:AddLine(" ") end
			tt:AddDoubleLine((name or ("아이템 " .. l[1])) .. (l[2] ~= 1 and (" x" .. l[2]) or "") .. (l[4] == 2 and " |cff8E939B경매 · 매물 적어 낮춤|r" or l[4] and " |cff8E939B경매|r" or "") .. (l[5] and " |cffE3C07A우편|r" or ""),
				Money(l[3], true), col and col.r or 0.85, col and col.g or 0.85, col and col.b or 0.85, 0.95, 0.94, 0.9)
			shown = shown + 1
		end
	end
end

function M:RowTip(row)
	local r = row.r
	if not r then return end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	if r.live then
		self:LootTip(GameTooltip, (r.name or "?") .. " (진행 중)", r.gold, r.best, r.vend, r.lines, r.tin)
	else
		self:LootTip(GameTooltip, r.name or "?", r.gold, r.best, r.vend, r.top, r.tin)
		GameTooltip:AddLine(When(r.t0) .. " ~ " .. When(r.t1) .. " · 안에 있던 시간 " .. Dur(r.tin) .. " · 아이템은 값 큰 8개까지", 0.56, 0.58, 0.61)
		if r.mailN then GameTooltip:AddLine("* 가방이 꽉 차서 못 주운 보스템(우편으로 옴) " .. r.mailN .. "개 포함", 0.89, 0.75, 0.48, true) end
	end
	GameTooltip:Show()
end

function M:PaintAll()
	self.miniVal = nil
	self:PaintMini()
	if self.frame and self.frame:IsShown() then
		if self.paintQueued then return end
		self.paintQueued = true
		C_Timer.After(0.25, function() M.paintQueued = nil; M:Paint() end)
	end
end

function M:NewSession()
	local fm = self:DB()
	local cur = fm.cur
	local inside = cur and cur.farm and cur.inside
	local info = inside and { name = cur.name, map = cur.map, kind = cur.kind }
	local zuid = inside and cur.zuid
	if cur and cur.farm then self:Finish("end") end
	self:Archive()
	if inside then
		self:StartRun(info, self:Fresh(), Now(), "same")   -- 안에 있으면 지금부터 새 판 (같은 인스턴스라 입장은 안 센다)
		fm.cur.zuid = zuid
	end
	Say("정산을 새로 시작해요")
	self:PaintAll()
end

function M:Open()
	local f = self.frame or self:Build()
	f:Show()
	if RequestRaidInfo then pcall(RequestRaidInfo) end
	self:Paint()
end

function M:Toggle()
	local f = self.frame or self:Build()
	if f:IsShown() then f:Hide() else self:Open() end
end

function M:SayLimit()
	local L = self:Limit()
	local s = string.format("인스 입장 최근 한 시간 %d / %d", L.n, LIMIT)
	if L.n >= LIMIT and L.next then s = s .. " · 다음 자리 " .. When(L.next) .. " (" .. Dur(L.next - Now()) .. " 뒤)"
	elseif L.oldest then s = s .. " · 가장 오래된 입장이 " .. When(L.oldest + WINDOW) .. "에 빠져요" end
	if L.all > L.n then s = s .. " · 계정 전체 " .. L.all end
	Say(s)
end

-------------------------------------------------------------------------------
function M:Init()
	self:DB()
	self:BuildMini()
	local e = CreateFrame("Frame")
	local evs = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE", "BAG_UPDATE_DELAYED", "PLAYER_MONEY",
		"PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "UPDATE_INSTANCE_INFO", "GET_ITEM_INFO_RECEIVED",
		"ENCOUNTER_LOOT_RECEIVED", "CHAT_MSG_LOOT", "LOOT_OPENED", "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE",
		"LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED", "PLAYER_EQUIPMENT_CHANGED" }
	for _, ev in ipairs(evs) do pcall(e.RegisterEvent, e, ev) end
	local function enter() local ok, err = pcall(M.OnEnterWorld, M); if not ok then Ink:LogError("Farm.Enter: " .. tostring(err)) end end
	e:SetScript("OnEvent", function(_, ev, a1, a2, a3, a4, a5)
		if Ink.db.farm == false and ev ~= "UPDATE_INSTANCE_INFO" then return end
		local c = M:DB().cur
		if c and c.inside and ev ~= "PLAYER_ENTERING_WORLD" and ev ~= "ZONE_CHANGED_NEW_AREA" then c.seen = Now() end
		local ok, err = pcall(function()
			if ev == "PLAYER_ENTERING_WORLD" then
				-- 로딩 직후 몇 초는 가방 · 착용 · 돈을 다시 받는 중일 수 있다 → 그동안은 로딩 전 묶음을 쓴다
				M.loading = true
				M.loadSeq = (M.loadSeq or 0) + 1
				local seq = M.loadSeq
				C_Timer.After(1, enter)
				C_Timer.After(2.5, function() if M.loadSeq == seq then M.loading = false; pcall(M.Stabilize, M) end end)
				C_Timer.After(4, enter)
			elseif ev == "LOADING_SCREEN_ENABLED" then
				M.loading = true
			elseif ev == "LOADING_SCREEN_DISABLED" then
				local seq = M.loadSeq
				C_Timer.After(2.5, function() if M.loadSeq == seq then M.loading = false; pcall(M.Stabilize, M) end end)
			elseif ev == "ZONE_CHANGED_NEW_AREA" then
				C_Timer.After(1, enter)
			elseif ev == "CHAT_MSG_SYSTEM" then
				M:OnSystem(a1)
			elseif ev == "UI_ERROR_MESSAGE" then
				M:OnSystem(type(a2) == "string" and a2 or a1)
			elseif ev == "PLAYER_TARGET_CHANGED" then
				M:CheckGUID("target")
			elseif ev == "UPDATE_MOUSEOVER_UNIT" then
				M:CheckGUID("mouseover")
			elseif ev == "NAME_PLATE_UNIT_ADDED" then
				if type(a1) == "string" then M:CheckGUID(a1) end
			elseif ev == "GET_ITEM_INFO_RECEIVED" then
				if M.frame and M.frame:IsShown() then M:PaintAll() end
			elseif ev == "ENCOUNTER_LOOT_RECEIVED" then
				M:OnEncLoot(a1, a2, a3, a4, a5)
			elseif ev == "CHAT_MSG_LOOT" then
				M:OnLootMsg(a1)
			elseif ev == "LOOT_OPENED" then
				M:OnLootOpened()
			elseif ev == "MAIL_SHOW" then
				M:Pause(true)
			elseif ev == "MAIL_CLOSED" then
				M:Pause(false)
			elseif ev == "MAIL_INBOX_UPDATE" then
				if not M.mailQueued then
					M.mailQueued = true
					C_Timer.After(0.5, function() M.mailQueued = nil; local ok2, err2 = pcall(M.ScanMail, M); if not ok2 then Ink:LogError("Farm.Mail: " .. tostring(err2)) end end)
				end
			else
				-- 가방 · 돈 · 착용 변화
				M:Stabilize()
				M:PaintAll()
			end
		end)
		if not ok then Ink:LogError("Farm." .. ev .. ": " .. tostring(err)) end
	end)
	C_Timer.NewTicker(15, function() local ok, err = pcall(M.Tick, M); if not ok then Ink:LogError("Farm.Tick: " .. tostring(err)) end end)
	C_Timer.After(5, function()
		if RequestRaidInfo then pcall(RequestRaidInfo) end
		for _, r in ipairs(M:DB().runs) do if r.raw then M:Revalue(r, 2) end end
	end)
	local key = CreateFrame("Button", "FOAFarmKey", UIParent)
	key:Hide()
	key:SetScript("OnClick", function() M:Toggle() end)
	SLASH_FOAFARM1 = "/앵벌"
	SLASH_FOAFARM2 = "/앵벌이"
	SLASH_FOAFARM3 = "/foafarm"
	SlashCmdList.FOAFARM = function(msg)
		msg = strtrim and strtrim(msg or "") or (msg or "")
		if msg == "끝" or msg == "end" then
			if M:DB().cur then M:Finish("manual") else Say("지금 진행 중인 판이 없어요") end
		elseif msg == "새로" or msg == "new" then M:NewSession()
		elseif msg == "입장" or msg == "limit" then M:SayLimit()
		elseif msg:match("^판%s*[%+%-]?%d+$") or msg:match("^runs?%s*[%+%-]?%d+$") then
			local sign, n = msg:match("([%+%-]?)(%d+)$")
			n = tonumber(n)
			if sign == "+" then n = M:RunCount() + n elseif sign == "-" then n = M:RunCount() - n end
			M:SetRunCount(n)
		elseif msg:match("^입장%s*[%+%-]%d+") or msg:match("^limit%s*[%+%-]%d+") then
			local sign, n, mins = msg:match("([%+%-])(%d+)%s*(%d*)")
			local L = M:AdjustEntries((sign == "-" and -1 or 1) * tonumber(n), tonumber(mins))
			M:SayLimit()
		else M:Toggle() end
	end
end
_G["BINDING_NAME_CLICK FOAFarmKey:LeftButton"] = "앵벌이 정산 열기 · 닫기"
