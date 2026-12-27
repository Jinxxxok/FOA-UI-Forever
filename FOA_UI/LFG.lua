-- FOA UI · 파티찾기 도우미
--  채팅 채널(파티찾기 · 공개 · 거래 · 지역 채널)과 길드 대화에 올라오는 파티 모집 글을 모아 한 창에 정리한다.
--  · 글마다 던전을 알아본다 (줄임말 포함: 하층 · 상층 · 스칼 · 언스트 · 동혈 · 오닉 · 하정 …) · 탱 · 힐 · 딜 · 직업 · 인원(3/5)
--  · 같은 사람이 다시 올리면 한 줄로 합쳐 맨 위로 · 정한 시간(기본 20분)이 지나면 사라진다
--  · 키워드(띄어 쓰면 모두 포함) · 던전 칩 · 내 역할 · 직업 글만
--  · [귓]: 정해 둔 문구를 바로 보낸다 ({던전} {특성} {직업} {레벨} {템렙} {기스} {역할} 이 내 것으로 바뀜)
--    줄 클릭: 같은 문구를 귓 입력칸에 채워만 준다 (고쳐서 Enter) · Shift+클릭 파티 초대 · Alt+클릭 이 사람 숨기기
--  · 귓 보낸 사람은 캐릭터별로 기억해 둔다 (최근 60명 · 다시 귓 · 직접 귓)
--  · 알림 키워드: 저장해 둔 말이 들어간 새 글이 오면 화면 위 알림 + 소리
--  · 12.x: 보안 제한 중(인스턴스 전투 등)에는 게임이 채팅 내용을 숨기고 애드온 귓을 막는다
--    → 그동안 온 글은 못 모으고, [귓]은 입력칸만 열어 준다 (Enter 는 직접)
--  열기: /파찾 · /foalfg · 키 설정 > FOA UI > 파티찾기 도우미 · 설정 > 던전 > 파티찾기 도우미

local _, ns = ...
local Ink = ns.Ink
local M = Ink:Module("LFG")
local F, C = Ink.font, Ink.c
local plain, issecret = Ink.plain, Ink.issecret

local MAX_POSTS, MAX_SENT, ROWS = 200, 60, 13
local function Say(msg) print("|cffFFF468FOA|r " .. msg) end

-------------------------------------------------------------------------------
-- 던전 · 레이드 줄임말 (공백 없앤 소문자 글에서 찾는다 · 긴 말부터 · 찾은 자리는 지워서 짧은 말이 또 걸리지 않게)
--  par = 묶음 (하층 · 상층 → 검은바위 첨탑) · 묶음 칩을 고르면 그 안 것도 같이 보인다
-------------------------------------------------------------------------------
local DUNGEONS = {
	{ "thanes", "영주의 전당", { "영주의전당", "영주전당" } },
	{ "ragefire", "성난불길", { "성난불길협곡", "성난불길", "성불", "rfc" } },
	{ "lordaeron", "로데론 폐허", { "로데론의폐허", "로데론폐허", "로폐" } },
	{ "wailing", "통곡", { "통곡의동굴", "통곡", "통동" } },
	{ "deadmines", "폐광", { "죽음의폐광", "폐광", "데드마인" } },
	{ "shadowfang", "그송", { "그림자송곳니성채", "그림자송곳니", "송곳니", "그송", "sfk" } },
	{ "blackfathom", "검심", { "검은심연의나락", "검은심연", "검심", "bfd" } },
	{ "stockade", "지하감옥", { "스톰윈드지하감옥", "지하감옥", "스톰감옥", "감옥" } },
	{ "excavation", "발굴 현장", { "발굴현장", "발굴" } },
	{ "dalaran", "달라란", { "달라란" } },
	{ "kraul", "가우", { "가시덩굴우리", "가우", "rfk" } },
	{ "gnomeregan", "놈리건", { "놈리건", "놈리", "gnomer" } },
	{ "sm_gy", "묘지", { "수도원묘지", "묘지", "수묘" }, "sm" },
	{ "sm_lib", "도서관", { "수도원도서관", "도서관", "수도" }, "sm" },
	{ "sm_arm", "무기고", { "수도원무기고", "무기고", "수무" }, "sm" },
	{ "sm_cath", "대성당", { "수도원대성당", "대성당", "성당", "수성" }, "sm" },
	{ "sm", "수도원", { "붉은십자군수도원", "붉은십자군", "수도원", "붉수" } },
	{ "drowned", "가라앉은 도시", { "가라앉은도시" } },
	{ "downs", "가구", { "가시덩굴구릉", "구릉", "rfd" } },
	{ "kroldok", "크롤도크", { "크롤도크보루", "크롤도크", "크롤" } },
	{ "uldaman", "울다만", { "울다만", "울다" } },
	{ "zulfarrak", "줄파락", { "줄파락", "줄파", "zf" } },
	{ "maraudon", "마라우돈", { "마라우돈", "마라" } },
	{ "sunken", "아탈", { "아탈학카르", "가라앉은사원", "아탈", "침사" } },
	{ "brd", "검나", { "검은바위나락", "검바나락", "검나", "나락", "brd" } },
	{ "dm_east", "동혈", { "혈투의전장동쪽", "혈투동쪽", "동쪽혈투", "동혈", "혈동", "dme" }, "dm" },
	{ "dm_west", "서혈", { "혈투의전장서쪽", "혈투서쪽", "서쪽혈투", "서혈", "혈서", "dmw" }, "dm" },
	{ "dm_north", "북혈", { "혈투의전장북쪽", "혈투북쪽", "북쪽혈투", "북혈", "혈북", "공물런", "공물", "dmn" }, "dm" },
	{ "dm", "혈투", { "혈투의전장", "혈투", "혈전" } },
	{ "lbrs", "하층", { "검은바위첨탑하층", "검첨하층", "첨탑하층", "검첨하", "하층", "lbrs" }, "brs" },
	{ "ubrs", "상층", { "검은바위첨탑상층", "검첨상층", "첨탑상층", "검첨상", "상층", "ubrs" }, "brs" },
	{ "brs", "검첨", { "검은바위첨탑", "검첨", "첨탑" } },
	{ "strat_live", "정문 스트", { "스트라솔름정문", "스트정문", "정문스트", "살스트", "산스트", "정문" }, "strat" },
	{ "strat_ud", "언스트", { "스트라솔름정비용", "정비용입구", "언데드스트", "언스트", "뒷문스트", "뒷문" }, "strat" },
	{ "strat", "스트라솔름", { "스트라솔름", "스트랏", "스트렛", "strat" } },
	{ "scholo", "스칼", { "스칼로맨스", "스칼로", "스칼", "scholo" } },
	{ "alcaz", "알카즈", { "알카즈감옥", "알카즈" } },
	{ "blackmaw", "검은아귀", { "검은아귀요새", "검은아귀", "아귀요새", "아귀" } },
	{ "shapers", "구체자", { "구체자의정원", "구체자정원", "구체자" } },
	{ "onyxia", "오닉", { "오닉시아의둥지", "오닉시아", "오닉", "ony" }, nil, true },
	{ "barrow", "지하굴", { "지하심굴", "지하굴", "barrow" }, nil, true },
	{ "hyjal", "하이잘", { "하이잘정상", "하정", "하이잘" }, nil, true },
	{ "mc", "화심", { "화산심장부", "화심" }, nil, true },
	{ "bwl", "검둥", { "검은날개둥지", "검둥", "bwl" }, nil, true },
	{ "zg", "줄구룹", { "줄구룹", "줄구" }, nil, true },
}
local DG, ALIAS = {}, {}
for i, d in ipairs(DUNGEONS) do
	DG[d[1]] = { key = d[1], label = d[2], par = d[4], raid = d[5], ord = i }
	for _, a in ipairs(d[3]) do ALIAS[#ALIAS + 1] = { a, d[1] } end
end
table.sort(ALIAS, function(a, b) if #a[1] ~= #b[1] then return #a[1] > #b[1] end return a[1] < b[1] end)
M.DG = DG

local ROLE_WORDS = {
	{ "탱커", "T" }, { "탱구", "T" }, { "탱", "T" }, { "tank", "T" },
	{ "힐러", "H" }, { "힐", "H" }, { "heal", "H" },
	{ "근딜", "D" }, { "원딜", "D" }, { "딜러", "D" }, { "딜", "D" }, { "dps", "D" },
}
local CLASS_WORDS = {
	{ "흑마법사", "WARLOCK" }, { "흑마", "WARLOCK" }, { "마법사", "MAGE" }, { "법사", "MAGE" },
	{ "성기사", "PALADIN" }, { "성기", "PALADIN" }, { "전사", "WARRIOR" }, { "사냥꾼", "HUNTER" }, { "냥꾼", "HUNTER" },
	{ "도적", "ROGUE" }, { "사제", "PRIEST" }, { "주술사", "SHAMAN" }, { "술사", "SHAMAN" }, { "드루이드", "DRUID" }, { "드루", "DRUID" },
}
local RECRUIT = { "구함", "구해", "구합", "모집", "파티", "파뤼", "팟", "자리", "인원", "가실", "갈분", "가요", "출발", "lfg", "lfm", "lf1m", "lf2m", "lf3m" }
local TRADE = { "팝니다", "삽니다", "판매", "구매", "팜", "wts", "wtb", "골드", "작업장" }
local GUILD_AD = { "길드원", "길드모집", "길원" }
local ROLE_KO = { T = "탱", H = "힐", D = "딜" }
local ROLE_OF = { TANK = "T", HEALER = "H", DAMAGER = "D" }

-------------------------------------------------------------------------------
-- 글 다듬기
-------------------------------------------------------------------------------
local function Clean(s)
	s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	s = s:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|K.-|k", "")
	s = s:gsub("{[^}]*}", " "):gsub("%s+", " ")
	return (s:gsub("^ ", ""):gsub(" $", ""))
end
local function Norm(s) return (s:lower():gsub("%s+", "")) end
M.Norm = Norm

local function Has(low, list)
	for _, w in ipairs(list) do if low:find(w, 1, true) then return true end end
	return false
end

-- 공백 없앤 글에서 던전을 찾는다 (긴 말부터 · 찾은 자리는 지운다)
local function Tags(low)
	local found, seen = {}, {}
	for _, a in ipairs(ALIAS) do
		local s, e = low:find(a[1], 1, true)
		while s do
			if not seen[a[2]] then seen[a[2]] = true; found[#found + 1] = a[2] end
			low = low:sub(1, s - 1) .. string.rep("\1", e - s + 1) .. low:sub(e + 1)
			s, e = low:find(a[1], e + 1, true)
		end
	end
	-- 하층이 있으면 "검첨"(묶음)은 뺀다
	local out = {}
	for _, k in ipairs(found) do
		local keep = true
		for _, o in ipairs(found) do if DG[o].par == k then keep = false end end
		if keep then out[#out + 1] = k end
	end
	table.sort(out, function(a, b) return DG[a].ord < DG[b].ord end)
	return out
end
M.Tags = Tags

local function Words(low, list)
	local out, seen = {}, {}
	for _, w in ipairs(list) do
		local s, e = low:find(w[1], 1, true)
		if s then
			if not seen[w[2]] then seen[w[2]] = true; out[#out + 1] = w[2] end
			low = low:sub(1, s - 1) .. string.rep("\1", e - s + 1) .. low:sub(e + 1)
		end
	end
	return out, seen
end

-- 파티 모집 글인지 (던전이 있으면 거의 다 · 없으면 역할 · 직업 + 모집 말이 있어야)
local function Judge(text)
	local low = Norm(text)
	local tags = Tags(low)
	local roles, rset = Words(low, ROLE_WORDS)
	local cls, cset = Words(low, CLASS_WORDS)
	local need = text:match("(%d+%s*/%s*%d+)")
	if need then
		local a, b = need:match("(%d+)%s*/%s*(%d+)")
		a, b = tonumber(a), tonumber(b)
		if not (b and (b == 5 or b == 10 or b == 20 or b == 25 or b == 40) and a and a <= b) then need = nil
		else need = a .. "/" .. b end
	end
	local recruit = Has(low, RECRUIT) or need ~= nil
	local ok
	if #tags > 0 then
		ok = true
	else
		ok = recruit and (#roles > 0 or #cls > 0 or need ~= nil) and not Has(low, TRADE) and not Has(low, GUILD_AD)
	end
	return ok, { low = low, tags = tags, roles = rset, roleList = roles, cls = cset, need = need }
end
M.Judge = Judge

-------------------------------------------------------------------------------
-- 저장 자료
-------------------------------------------------------------------------------
local posts = {}      -- [이름] = 글
M.posts = posts
local function Keep() return (tonumber(Ink.db.lfgKeep) or 20) * 60 end
local function Blocked() Ink.db.lfgBlock = Ink.db.lfgBlock or {}; return Ink.db.lfgBlock end
local function Watch() Ink.db.lfgWatch = Ink.db.lfgWatch or {}; return Ink.db.lfgWatch end
local function Sent() Ink.cdb.lfgSent = Ink.cdb.lfgSent or {}; return Ink.cdb.lfgSent end

local function Short(name)
	if Ambiguate then
		local ok, s = pcall(Ambiguate, name, "short")
		if ok and type(s) == "string" then return s end
	end
	return (name:gsub("%-.*", ""))
end

local function ClassOf(guid)
	if not guid or guid == "" or not GetPlayerInfoByGUID then return end
	local ok, _, cls = pcall(GetPlayerInfoByGUID, guid)
	return ok and plain(cls) or nil
end

local function ClassRGB(c)
	local col = c and (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(c) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]))
	if col then return col.r, col.g, col.b end
	return 0.85, 0.85, 0.85
end
local function ClassHex(c)
	local r, g, b = ClassRGB(c)
	return string.format("%02x%02x%02x", r * 255, g * 255, b * 255)
end

local function Ago(t)
	local d = math.max(0, time() - (t or 0))
	if d < 60 then return "방금" end
	if d < 3600 then return math.floor(d / 60) .. "분" end
	return math.floor(d / 3600) .. "시간"
end

-- UTF-8 이 깨지지 않게 자르기
local function Cut(s, n)
	if #s <= n then return s end
	local i = n
	while i > 0 do
		local b = s:byte(i + 1)
		if not b or b < 0x80 or b >= 0xC0 then break end
		i = i - 1
	end
	return s:sub(1, i) .. "…"
end

local function TagLabel(p)
	local t = {}
	for _, k in ipairs(p.tags or {}) do t[#t + 1] = DG[k] and DG[k].label or k end
	return table.concat(t, " · ")
end
M.TagLabel = TagLabel

-------------------------------------------------------------------------------
-- 내 정보 · 귓 문구
-------------------------------------------------------------------------------
local DEFAULT_MSG = "{던전} {특성} {직업} {레벨} 가능할까요?"
M.DEFAULT_MSG = DEFAULT_MSG

local function MyRole()
	local r
	pcall(function() r = plain(UnitGroupRolesAssigned("player")) end)
	if r == "TANK" or r == "HEALER" or r == "DAMAGER" then return ROLE_OF[r] end
	pcall(function()
		local i = GetSpecialization and GetSpecialization()
		r = i and GetSpecializationRole and plain(GetSpecializationRole(i))
	end)
	return ROLE_OF[r or ""] or "D"
end

local function Me()
	local me = {}
	me.cls, me.clsFile = UnitClass("player")
	me.lvl = UnitLevel("player")
	pcall(function()
		local i = GetSpecialization and GetSpecialization()
		if i then
			local _, name = GetSpecializationInfo(i)
			me.spec = plain(name)
		end
	end)
	pcall(function()
		local _, eq = GetAverageItemLevel()
		if type(eq) == "number" then me.ilvl = math.floor(eq) end
	end)
	pcall(function()
		local G = ns.GearScore or (Ink.modules and Ink.modules.GearScore)
		if G and G.UnitScore then
			local s = G.UnitScore("player")
			if type(s) == "number" and s > 0 then me.gs = s end
		end
	end)
	me.role = MyRole()
	return me
end

function M:Fill(p, tmpl)
	local me = Me()
	local tag = p and p.tags and p.tags[1] and DG[p.tags[1]] and DG[p.tags[1]].label or ""
	local s = tmpl or Ink.cdb.lfgMsg or DEFAULT_MSG
	local map = {
		["던전"] = tag, ["특성"] = me.spec or "", ["직업"] = me.cls or "", ["레벨"] = me.lvl and tostring(me.lvl) or "",
		["템렙"] = me.ilvl and ("템렙 " .. me.ilvl) or "", ["기스"] = me.gs and ("기스 " .. me.gs) or "",
		["역할"] = ROLE_KO[me.role] or "",
	}
	s = s:gsub("{([^}]+)}", function(k) return map[k] or ("{" .. k .. "}") end)
	return (s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function Lockdown()
	if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
		local ok, v = pcall(C_ChatInfo.InChatMessagingLockdown)
		if ok and v == true then return true end
	end
	return false
end

local function OpenTell(name, text)
	if ChatFrameUtil and ChatFrameUtil.SendTellWithMessage then
		pcall(ChatFrameUtil.SendTellWithMessage, name, text or "")
	elseif ChatFrame_SendTell then
		pcall(ChatFrame_SendTell, name)
	end
end

local function Remember(p, msg)
	local list = Sent()
	for i = #list, 1, -1 do if list[i].name == p.name then table.remove(list, i) end end
	table.insert(list, 1, { name = p.name, cls = p.cls, t = time(), tag = TagLabel(p), txt = Cut(p.text or "", 120), msg = msg })
	while #list > MAX_SENT do table.remove(list) end
end

-- 정해 둔 문구를 바로 보낸다 (보안 제한 중이면 입력칸만)
function M:Whisper(p)
	if not p or not p.name then return end
	local msg = self:Fill(p)
	if msg == "" then OpenTell(p.name, ""); return end
	if Lockdown() then
		OpenTell(p.name, msg)
		Say("지금은 게임이 애드온 귓을 막아서 입력칸만 열었어요 · Enter 를 누르면 보내져요")
		return
	end
	local ok
	if C_ChatInfo and C_ChatInfo.SendChatMessage then
		ok = pcall(C_ChatInfo.SendChatMessage, msg, "WHISPER", nil, p.name)
	elseif SendChatMessage then
		ok = pcall(SendChatMessage, msg, "WHISPER", nil, p.name)
	end
	if not ok then
		OpenTell(p.name, msg)
		Say("귓을 바로 못 보내서 입력칸을 열었어요 · Enter 를 누르면 보내져요")
		return
	end
	p.sent = time()
	Remember(p, msg)
	self:Repaint()
end

function M:Invite(p)
	if not p then return end
	local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
	if fn and pcall(fn, p.name) then Say(Short(p.name) .. " 님을 파티에 초대했어요") end
end

function M:Block(p)
	if not p then return end
	Blocked()[p.name] = true
	posts[p.name] = nil
	Say(Short(p.name) .. " 님 글을 숨겼어요 · 창 아래 \"숨김 풀기\"로 되돌려요")
	self:Repaint()
end

-------------------------------------------------------------------------------
-- 글 모으기
-------------------------------------------------------------------------------
local function Prune()
	local cut = time() - Keep()
	local n = 0
	for k, p in pairs(posts) do
		if p.t < cut then posts[k] = nil else n = n + 1 end
	end
	if n > MAX_POSTS then
		local arr = {}
		for _, p in pairs(posts) do arr[#arr + 1] = p end
		table.sort(arr, function(a, b) return a.t > b.t end)
		for i = MAX_POSTS + 1, #arr do posts[arr[i].name] = nil end
	end
end
M.Prune = Prune

-- 검색어: 띄어 쓴 말마다 모두 들어 있어야 (글 · 던전 이름 · 보낸 사람)
local function Terms(q)
	local t = {}
	for w in (q or ""):gmatch("%S+") do t[#t + 1] = Norm(w) end
	return t
end
local function Hay(p)
	if not p.hay then
		p.hay = p.low .. Norm(TagLabel(p)) .. Norm(p.short or "")
		for _, k in ipairs(p.tags or {}) do
			local par = DG[k] and DG[k].par
			if par then p.hay = p.hay .. Norm(DG[par].label) end
		end
	end
	return p.hay
end
local function MatchTerms(p, terms)
	local h = Hay(p)
	for _, w in ipairs(terms) do if not h:find(w, 1, true) then return false end end
	return true
end
M.MatchTerms = function(p, q) return MatchTerms(p, Terms(q)) end

function M:Add(text, name, guid, chan, now)
	if type(text) ~= "string" or type(name) ~= "string" or text == "" or name == "" then return end
	if Blocked()[name] then return end
	local clean = Clean(text)
	local ok, info = Judge(clean)
	if not ok then return end
	now = now or time()
	local p = posts[name]
	local fresh = not p or (now - p.t) > 300 or p.low ~= info.low
	if not p then
		p = { name = name, short = Short(name), first = now, cnt = 0 }
		posts[name] = p
	end
	p.t, p.cnt = now, p.cnt + 1
	p.text, p.low, p.tags, p.roles, p.roleList, p.cls_w, p.need = clean, info.low, info.tags, info.roles, info.roleList, info.cls, info.need
	p.hay = nil
	p.ch = chan
	p.cls = p.cls or ClassOf(guid)
	Prune()
	if fresh then self:Alert(p) end
	self:Repaint()
	return p
end

function M:OnChat(ev, text, name, _, chanName, _, _, _, _, chanBase, _, _, guid)
	if Ink.db.lfg == false then return end
	if issecret(text) or issecret(name) then return end
	if type(text) ~= "string" or type(name) ~= "string" then return end
	local me = UnitName("player")
	if Short(name) == me then return end
	local ch
	if ev == "CHAT_MSG_GUILD" then
		ch = "길드"
	else
		ch = plain(chanBase)
		if not ch or ch == "" then ch = (plain(chanName) or ""):gsub("^%d+%.%s*", "") end
		if ch:find("방어", 1, true) then return end   -- 지역 방어 · 세계 방어
		ch = ch:gsub("%s*%-.*$", "")
	end
	self:Add(text, name, plain(guid), ch)
end

-------------------------------------------------------------------------------
-- 알림 (저장한 키워드가 들어간 새 글)
-------------------------------------------------------------------------------
function M:WatchHit(p)
	for _, q in ipairs(Watch()) do
		if MatchTerms(p, Terms(q)) then return q end
	end
end

function M:Alert(p)
	if Ink.db.lfgAlert == false then return end
	local q = self:WatchHit(p)
	if not q then return end
	if p.alerted and time() - p.alerted < 300 then return end
	p.alerted = time()
	if self.frame and self.frame:IsShown() then return end
	if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.TELL_MESSAGE or 3081, "Master") end
	local t = self.toast or self:BuildToast()
	t.p = p
	t.a:SetText("|cffFFF468파티찾기|r  ★ " .. q .. "  ·  " .. (TagLabel(p) ~= "" and TagLabel(p) or "모집"))
	t.b:SetText("|cff" .. ClassHex(p.cls) .. p.short .. "|r  " .. Cut(p.text, 90))
	t:Show()
	t.hideAt = GetTime() + 9
	C_Timer.After(9.1, function() if t.hideAt and GetTime() >= t.hideAt then t:Hide() end end)
end

function M:BuildToast()
	local t = CreateFrame("Button", "FOALFGToast", Ink.root)
	t:SetSize(460, 48)
	t:SetPoint("TOP", 0, -150)
	t:SetFrameStrata("HIGH")
	t:Hide()
	t.bg = Ink:Round(t, "BACKGROUND", false, false)
	t.bg:SetAllPoints()
	t.bg:SetVertexColor(0.05, 0.055, 0.075, 0.95)
	t.bd = Ink:Round(t, "BORDER", false, true)
	t.bd:SetAllPoints()
	t.bd:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.35)
	t.a = Ink:Text(t, F.semi, 11, C.soft, "LEFT")
	t.a:SetPoint("TOPLEFT", 14, -9)
	t.a:SetWidth(432)
	t.a:SetWordWrap(false)
	t.b = Ink:Text(t, F.sans, 12, C.text, "LEFT")
	t.b:SetPoint("TOPLEFT", t.a, "BOTTOMLEFT", 0, -4)
	t.b:SetWidth(432)
	t.b:SetWordWrap(false)
	t:RegisterForClicks("AnyUp")
	t:SetScript("OnClick", function(self, btn)
		self:Hide()
		if btn == "LeftButton" then M:Open() end
	end)
	t:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine("클릭: 파티찾기 도우미 열기 · 오른쪽 클릭: 닫기", 1, 1, 1)
		GameTooltip:Show()
	end)
	t:SetScript("OnLeave", function() GameTooltip:Hide() end)
	self.toast = t
	return t
end

-------------------------------------------------------------------------------
-- 창
-------------------------------------------------------------------------------
local W, H = 760, 612
local function Btn(parent, text, w, fn, h)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h or 24)
	b.bg = Ink:Round(b, "BACKGROUND", true, false)
	b.bg:SetAllPoints()
	b.bg:SetVertexColor(1, 1, 1, 0.06)
	b.t = Ink:Text(b, F.semi, 11, C.soft, "CENTER")
	b.t:SetPoint("CENTER")
	b.t:SetText(text)
	b.SetOn = function(self, on)
		self.on = on
		if on then
			self.bg:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.2)
			self.t:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
		else
			self.bg:SetVertexColor(1, 1, 1, 0.06)
			self.t:SetTextColor(C.soft[1], C.soft[2], C.soft[3])
		end
	end
	b:SetScript("OnEnter", function(self)
		if not self.on then self.bg:SetVertexColor(1, 1, 1, 0.12) end
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(self.tip, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(self) self:SetOn(self.on); GameTooltip:Hide() end)
	b:RegisterForClicks("AnyUp")
	b:SetScript("OnClick", fn)
	return b
end

local function Edit(parent, w, hint)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetSize(w, 26)
	e:SetAutoFocus(false)
	e:SetFont(F.sans, 12, "")
	e:SetTextColor(C.text[1], C.text[2], C.text[3])
	e:SetTextInsets(10, 8, 0, 0)
	e.bg = Ink:Round(e, "BACKGROUND", true, false)
	e.bg:SetAllPoints()
	e.bg:SetVertexColor(1, 1, 1, 0.05)
	e.bd = Ink:Round(e, "BORDER", true, true)
	e.bd:SetAllPoints()
	e.bd:SetVertexColor(1, 1, 1, 0.08)
	e.hint = Ink:Text(e, F.sans, 12, C.dim, "LEFT")
	e.hint:SetPoint("LEFT", 10, 0)
	e.hint:SetText(hint)
	e:SetScript("OnEditFocusGained", function(self) self.bd:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.6) end)
	e:SetScript("OnEditFocusLost", function(self) self.bd:SetVertexColor(1, 1, 1, 0.08) end)
	return e
end

function M:Build()
	local f = CreateFrame("Frame", "FOALFGFrame", Ink.root)
	f:SetSize(W, H)
	f:SetPoint("CENTER", 0, 40)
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
	tinsert(UISpecialFrames, "FOALFGFrame")

	f.eyebrow = Ink:Text(f, F.semi, 10, C.accent, "LEFT")
	f.eyebrow:SetPoint("TOPLEFT", 20, -16)
	f.eyebrow:SetText("LOOKING FOR GROUP")
	f.title = Ink:Text(f, F.bold, 18, C.text, "LEFT")
	f.title:SetPoint("TOPLEFT", f.eyebrow, "BOTTOMLEFT", 0, -4)
	f.title:SetText("파티찾기 도우미")
	f.sub = Ink:Text(f, F.sans, 11, C.muted, "LEFT")
	f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
	f.sub:SetWidth(W - 220)
	f.sub:SetWordWrap(false)

	f.close = Btn(f, "닫기", 56, function() f:Hide() end)
	f.close:SetPoint("TOPRIGHT", -16, -16)
	f.tabSent = Btn(f, "귓 보낸 사람", 112, function() M.tab = "sent"; M.ofs = 0; M:Paint() end)
	f.tabSent:SetPoint("RIGHT", f.close, "LEFT", -10, 0)
	f.tabPosts = Btn(f, "모집 글", 86, function() M.tab = "posts"; M.ofs = 0; M:Paint() end)
	f.tabPosts:SetPoint("RIGHT", f.tabSent, "LEFT", -4, 0)

	-- 검색 줄
	local q = Edit(f, 300, "키워드 · 띄어 쓰면 모두 포함 (예: 하층 탱)")
	q:SetPoint("TOPLEFT", 16, -84)
	q:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
	q:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	q:SetScript("OnTextChanged", function(self)
		local t = self:GetText() or ""
		self.hint:SetShown(t == "")
		M.query = t
		M.ofs = 0
		M:Paint()
	end)
	f.q = q
	f.star = Btn(f, "★ 알림 키워드로", 112, function() M:ToggleWatch(M.query) end, 26)
	f.star.tip = "지금 키워드가 들어간 새 글이 오면 창을 닫아 둬도 화면 위에 알림 · 소리 (설정 > 던전 > 파티찾기 도우미에서 끌 수 있어요)"
	f.star:SetPoint("LEFT", q, "RIGHT", 6, 0)
	f.mine = Btn(f, "내 역할 · 직업만", 112, function() M.mineOnly = not M.mineOnly; M.ofs = 0; M:Paint() end, 26)
	f.mine.tip = "탱 · 힐 · 딜이나 직업이 적힌 글은 내 것이 들어 있을 때만 (아무것도 안 적힌 글은 그대로 보여요)"
	f.mine:SetPoint("LEFT", f.star, "RIGHT", 6, 0)
	f.raidOnly = Btn(f, "레이드만", 70, function() M.raidOnly = not M.raidOnly; M.ofs = 0; M:Paint() end, 26)
	f.raidOnly:SetPoint("LEFT", f.mine, "RIGHT", 6, 0)

	-- 알림 키워드 칩 (★) · 던전 칩
	f.wchips, f.dchips = {}, {}
	for i = 1, 6 do
		local b = Btn(f, "", 60, function(self, btn)
			if btn == "RightButton" then M:ToggleWatch(self.q) else q:SetText(self.q or "") end
		end, 20)
		b.t:SetFont(F.semi, 10, "")
		b.tip = "클릭: 이 키워드로 보기 · 오른쪽 클릭: 알림 끄기"
		b:Hide()
		f.wchips[i] = b
	end
	for i = 1, 12 do
		local b = Btn(f, "", 60, function(self) M.dg = (M.dg ~= self.key) and self.key or nil; M.ofs = 0; M:Paint() end, 22)
		b.t:SetFont(F.semi, 11, "")
		b:Hide()
		f.dchips[i] = b
	end

	-- 목록
	f.rows = {}
	local top = -176
	for i = 1, ROWS do
		local r = CreateFrame("Button", nil, f)
		r:SetSize(W - 32, 26)
		r:SetPoint("TOPLEFT", 16, top - (i - 1) * 27)
		r.bg = Ink:Round(r, "BACKGROUND", true, false)
		r.bg:SetAllPoints()
		r.bg:SetVertexColor(1, 1, 1, 0.025)
		r.age = Ink:Text(r, F.sans, 10, C.muted, "RIGHT")
		r.age:SetPoint("LEFT", 4, 0)
		r.age:SetWidth(36)
		r.tag = Ink:Text(r, F.semi, 11, C.accent, "LEFT")
		r.tag:SetPoint("LEFT", 48, 0)
		r.tag:SetWidth(84)
		r.tag:SetWordWrap(false)
		r.name = Ink:Text(r, F.semi, 12, C.text, "LEFT")
		r.name:SetPoint("LEFT", 136, 0)
		r.name:SetWidth(96)
		r.name:SetWordWrap(false)
		r.text = Ink:Text(r, F.sans, 12, C.soft, "LEFT")
		r.text:SetPoint("LEFT", 236, 0)
		r.text:SetPoint("RIGHT", -112, 0)
		r.text:SetWordWrap(false)
		r.w = Btn(r, "귓", 50, function(self) M:RowWhisper(self:GetParent()) end, 20)
		r.w:SetPoint("RIGHT", -6, 0)
		r.w.t:SetFont(F.semi, 11, "")
		r.x = Btn(r, "직접", 46, function(self) local p = self:GetParent().p; if p then OpenTell(p.name, "") end end, 20)
		r.x:SetPoint("RIGHT", r.w, "LEFT", -4, 0)
		r.x.t:SetFont(F.semi, 10, "")
		r.x.tip = "빈 귓 입력칸 열기 (직접 쓰기)"
		r:RegisterForClicks("AnyUp")
		r:SetScript("OnClick", function(self, btn) M:RowClick(self, btn) end)
		r:SetScript("OnEnter", function(self) self.bg:SetVertexColor(1, 1, 1, 0.07); M:RowTip(self) end)
		r:SetScript("OnLeave", function(self) self.bg:SetVertexColor(1, 1, 1, 0.025); GameTooltip:Hide() end)
		f.rows[i] = r
	end
	f.empty = Ink:Text(f, F.sans, 12, C.muted, "LEFT")
	f.empty:SetPoint("TOPLEFT", 30, top - 10)
	f.empty:SetWidth(W - 80)
	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, d) M.ofs = math.max(0, (M.ofs or 0) - d * 3); M:Paint() end)

	-- 귓 문구
	f.msgLabel = Ink:Text(f, F.semi, 11, C.soft, "LEFT")
	f.msgLabel:SetPoint("BOTTOMLEFT", 20, 50)
	f.msgLabel:SetText("귓 문구")
	local m = Edit(f, 360, DEFAULT_MSG)
	m:SetPoint("LEFT", f.msgLabel, "RIGHT", 10, 0)
	m:SetScript("OnEscapePressed", function(self) self:SetText(Ink.cdb.lfgMsg or DEFAULT_MSG); self:ClearFocus() end)
	m:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	m:SetScript("OnTextChanged", function(self, user)
		local t = self:GetText() or ""
		self.hint:SetShown(t == "")
		if user then Ink.cdb.lfgMsg = (t ~= "" and t ~= DEFAULT_MSG) and t or nil end
		M:PaintMsg()
	end)
	f.msg = m
	f.msgReset = Btn(f, "기본으로", 64, function() Ink.cdb.lfgMsg = nil; m:SetText(DEFAULT_MSG); M:PaintMsg() end)
	f.msgReset:SetPoint("LEFT", m, "RIGHT", 6, 0)
	f.unblock = Btn(f, "숨김 풀기", 76, function() wipe(Blocked()); Say("숨긴 사람을 모두 풀었어요"); M:Paint() end)
	f.unblock:SetPoint("BOTTOMRIGHT", -16, 46)
	f.preview = Ink:Text(f, F.sans, 11, C.muted, "LEFT")
	f.preview:SetPoint("BOTTOMLEFT", 20, 30)
	f.preview:SetWidth(W - 40)
	f.preview:SetWordWrap(false)
	f.foot = Ink:Text(f, F.sans, 10, C.dim, "LEFT")
	f.foot:SetPoint("BOTTOMLEFT", 20, 12)
	f.foot:SetWidth(W - 40)
	f.foot:SetWordWrap(false)
	f.foot:SetText("[귓] 바로 보내기 · 줄 클릭: 문구를 입력칸에 채워 고쳐 보내기 · Shift+클릭: 파티 초대 · Alt+클릭: 이 사람 숨기기 · 휠: 넘기기 · 바꿔 쓰는 말: {던전} {특성} {직업} {레벨} {템렙} {기스} {역할}")
	self.frame = f
	return f
end

function M:PaintMsg()
	local f = self.frame
	if not f then return end
	local sample = { tags = { "lbrs" } }
	local cur = self.hover or sample
	f.preview:SetText("보내질 글: |cffF3F2EE" .. self:Fill(cur) .. "|r" .. (cur == sample and "  |cff5E636B(예: 하층 글에 귓)|r" or ""))
end

function M:ToggleWatch(q)
	q = (q or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if q == "" then Say("키워드를 먼저 쓰고 누르세요 (예: 하층 · 스칼 탱)"); return end
	local w = Watch()
	for i, v in ipairs(w) do
		if v == q then table.remove(w, i); Say("알림 끔: " .. q); self:Paint(); return end
	end
	if #w >= 6 then table.remove(w, 1) end
	w[#w + 1] = q
	Say("알림 켬: \"" .. q .. "\" 가 들어간 새 글이 오면 알려 드려요")
	self:Paint()
end

-- 지금 보여 줄 글
function M:Visible()
	Prune()
	local terms = Terms(self.query)
	local me = self.mineOnly and Me() or nil
	local list, counts, kids = {}, {}, {}
	for _, p in pairs(posts) do
		local okRole = true
		if me then
			local anyRole = next(p.roles or {}) ~= nil
			local anyCls = next(p.cls_w or {}) ~= nil
			if anyRole or anyCls then
				okRole = (anyRole and p.roles[me.role]) or (anyCls and p.cls_w[me.clsFile]) or false
			end
		end
		local okRaid = true
		if self.raidOnly then
			okRaid = false
			for _, k in ipairs(p.tags) do if DG[k] and DG[k].raid then okRaid = true end end
		end
		if okRole and okRaid and MatchTerms(p, terms) then
			local pars = {}
			for _, k in ipairs(p.tags) do
				counts[k] = (counts[k] or 0) + 1
				local par = DG[k] and DG[k].par
				if par then
					kids[par] = kids[par] or {}
					kids[par][k] = true
					pars[par] = true
				end
			end
			for par in pairs(pars) do counts["~" .. par] = (counts["~" .. par] or 0) + 1 end
			local okDg = true
			if self.dg then
				okDg = false
				for _, k in ipairs(p.tags) do if k == self.dg or (DG[k] and DG[k].par == self.dg) then okDg = true end end
			end
			if okDg then list[#list + 1] = p end
		end
	end
	table.sort(list, function(a, b) return a.t > b.t end)
	-- 묶음 칩(검첨 · 혈투 · 스트라솔름 · 수도원)은 안의 것이 두 가지 넘게 섞였거나 묶음 이름으로만 쓴 글이 있을 때만
	for par, set in pairs(kids) do
		local n = 0
		for _ in pairs(set) do n = n + 1 end
		if n >= 2 or counts[par] then counts[par] = (counts[par] or 0) + (counts["~" .. par] or 0) end
	end
	local pc = {}
	for k, n in pairs(counts) do if k:sub(1, 1) == "~" then pc[k:sub(2)] = n; counts[k] = nil end end
	return list, counts, pc
end

local function Highlight(text, terms)
	if #terms == 0 then return text end
	local low = text:lower()
	for _, w in ipairs(terms) do
		local s, e = low:find(w, 1, true)
		if s then
			text = text:sub(1, s - 1) .. "|cffFFF468" .. text:sub(s, e) .. "|r" .. text:sub(e + 1)
			low = text:lower()
		end
	end
	return text
end

function M:Repaint()
	if not (self.frame and self.frame:IsShown()) or self.repaintQueued then return end
	self.repaintQueued = true
	C_Timer.After(0.3, function() self.repaintQueued = nil; self:Paint() end)
end

function M:Paint()
	local f = self.frame
	if not (f and f:IsShown()) then return end
	local tab = self.tab or "posts"
	f.tabPosts:SetOn(tab == "posts")
	f.tabSent:SetOn(tab == "sent")
	local list, counts, pc = self:Visible()
	local total = 0
	for _ in pairs(posts) do total = total + 1 end
	f.tabPosts.t:SetText("모집 글 " .. total)
	f.tabSent.t:SetText("귓 보낸 사람 " .. #Sent())
	local mins = math.floor(Keep() / 60)
	local status = "최근 " .. mins .. "분 · 파티찾기 · 공개 · 거래 · 지역 채널 · 길드에서 모아요"
	if Lockdown() then status = "|cffFFB75A지금은 보안 제한 중이라 게임이 채팅 내용을 숨겨요 (인스턴스 전투 등) · 끝나면 다시 모아요|r" end
	if Ink.db.lfg == false then status = "|cffFF6B5E꺼져 있어요 · 설정 > 던전 > 파티찾기 도우미|r" end
	f.sub:SetText(status)

	-- 검색 · 칩 (모집 글 탭만)
	local posting = tab == "posts"
	for _, w in ipairs({ f.q, f.star, f.mine, f.raidOnly }) do w:SetShown(posting) end
	f.mine:SetOn(self.mineOnly)
	f.raidOnly:SetOn(self.raidOnly)
	local watching = false
	for _, v in ipairs(Watch()) do if v == (self.query or "") then watching = true end end
	f.star:SetOn(watching)
	f.star.t:SetText(watching and "★ 알림 중" or "★ 알림 키워드로")
	local x = 16
	local wl = Watch()
	for i, b in ipairs(f.wchips) do
		local v = posting and wl[i]
		b:SetShown(v ~= nil and v ~= false)
		if v then
			b.q = v
			b.t:SetText("★ " .. v)
			b:SetWidth(math.max(44, b.t:GetStringWidth() + 18))
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", x, -116)
			b:SetOn(v == self.query)
			x = x + b:GetWidth() + 4
		end
	end
	-- 던전 칩: 글이 많은 순
	local keys = {}
	for k, n in pairs(counts) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b)
		if counts[a] ~= counts[b] then return counts[a] > counts[b] end
		return DG[a].ord < DG[b].ord
	end)
	if self.dg and not counts[self.dg] then table.insert(keys, 1, self.dg) end
	local dx = 16
	for i, b in ipairs(f.dchips) do
		local k = posting and keys[i]
		if k and dx > W - 120 then k = nil end
		b:SetShown(k ~= nil and k ~= false)
		if k then
			b.key = k
			b.t:SetText(DG[k].label .. " " .. (counts[k] or pc[k] or 0))
			b:SetWidth(math.max(46, b.t:GetStringWidth() + 18))
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", dx, -142)
			b:SetOn(self.dg == k)
			dx = dx + b:GetWidth() + 4
		end
	end

	-- 줄
	local rowsData = posting and list or Sent()
	self.ofs = math.min(self.ofs or 0, math.max(0, #rowsData - ROWS))
	local terms = Terms(self.query)
	for i, r in ipairs(f.rows) do
		local p = rowsData[(self.ofs or 0) + i]
		r:SetShown(p ~= nil)
		r.p = p
		if p then
			r.age:SetText(Ago(p.t))
			r.name:SetText(Short(p.name))
			r.name:SetTextColor(ClassRGB(p.cls))
			if posting then
				local tl = TagLabel(p)
				r.tag:SetText(tl ~= "" and tl or "|cff8E939B모집|r")
				local tail = ""
				if p.need then tail = tail .. "  |cff8E939B" .. p.need .. "|r" end
				if (p.cnt or 1) > 1 then tail = tail .. "  |cff5E636B×" .. p.cnt .. "|r" end
				r.text:SetText(Highlight(p.text, terms) .. tail)
				local recent = p.sent and time() - p.sent < 600
				r.w.t:SetText(recent and "보냄 ✓" or "귓")
				r.w:SetOn(recent and true or false)
				r.w.tip = recent and ("보냄 · " .. Ago(p.sent) .. " 전 · 다시 누르면 입력칸만 열어요") or ("바로 보내기: " .. self:Fill(p))
			else
				r.tag:SetText(p.tag ~= "" and p.tag or "|cff8E939B모집|r")
				r.text:SetText("|cffF3F2EE" .. (p.msg or "") .. "|r  |cff5E636B← " .. (p.txt or "") .. "|r")
				r.w.t:SetText("다시 귓")
				r.w:SetOn(false)
				r.w.tip = "지금 귓 문구로 다시 보내기"
			end
		end
	end
	if posting then
		f.empty:SetText(total == 0 and "아직 모은 글이 없어요.\n파티찾기 · 공개 · 거래 채널에 파티 모집 글이 올라오면 여기 쌓여요 (최근 " .. mins .. "분)."
			or "조건에 맞는 글이 없어요 · 키워드 · 던전 칩 · 내 역할 버튼을 풀어 보세요")
	else
		f.empty:SetText("아직 귓을 보낸 사람이 없어요.\n모집 글에서 [귓]을 누르면 여기 기억해 둬요 (캐릭터별 최근 " .. MAX_SENT .. "명).")
	end
	f.empty:SetShown(#rowsData == 0)
	local nb = 0
	for _ in pairs(Blocked()) do nb = nb + 1 end
	f.unblock:SetShown(nb > 0)
	f.unblock.t:SetText("숨김 풀기 " .. nb)
	if not f.msg:HasFocus() then f.msg:SetText(Ink.cdb.lfgMsg or DEFAULT_MSG) end
	self:PaintMsg()
end

function M:RowTip(r)
	local p = r.p
	if not p then return end
	self.hover = (self.tab ~= "sent") and p or nil
	self:PaintMsg()
	GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
	local cr, cg, cb = ClassRGB(p.cls)
	GameTooltip:AddLine(Short(p.name), cr, cg, cb)
	if self.tab == "sent" then
		GameTooltip:AddLine(date("%m/%d %H:%M", p.t or 0) .. " · " .. (p.tag ~= "" and p.tag or "모집"), 0.7, 0.72, 0.75)
		GameTooltip:AddLine("보낸 글: " .. (p.msg or ""), 0.96, 0.95, 0.9, true)
		GameTooltip:AddLine("그 사람 글: " .. (p.txt or ""), 0.7, 0.72, 0.75, true)
		GameTooltip:AddLine("클릭: 빈 귓 입력칸 · [다시 귓]: 지금 문구로 보내기", 0.56, 0.58, 0.61, true)
	else
		local bits = { p.ch or "", "처음 " .. Ago(p.first) .. " 전", (p.cnt or 1) > 1 and (p.cnt .. "번 올림") or nil }
		GameTooltip:AddLine(table.concat(bits, " · "), 0.7, 0.72, 0.75)
		GameTooltip:AddLine(p.text, 0.96, 0.95, 0.9, true)
		local want = {}
		for _, k in ipairs(p.roleList or {}) do want[#want + 1] = ROLE_KO[k] end
		if #want > 0 or p.need then
			GameTooltip:AddLine("적힌 것: " .. table.concat(want, " · ") .. (p.need and ("  " .. p.need) or ""), 0.89, 0.75, 0.48)
		end
		if p.sent then GameTooltip:AddLine("귓 보냄 · " .. Ago(p.sent) .. " 전", 0.44, 0.83, 0.6) end
		GameTooltip:AddLine("클릭: 문구를 귓 입력칸에 채우기 · Shift+클릭: 파티 초대 · Alt+클릭: 숨기기", 0.56, 0.58, 0.61, true)
	end
	GameTooltip:Show()
end

function M:RowClick(r, btn)
	local p = r.p
	if not p then return end
	if self.tab == "sent" then OpenTell(p.name, ""); return end
	if IsAltKeyDown() then self:Block(p); return end
	if IsShiftKeyDown() then self:Invite(p); return end
	if btn == "RightButton" then OpenTell(p.name, ""); return end
	OpenTell(p.name, self:Fill(p))
end

function M:RowWhisper(r)
	local p = r.p
	if not p then return end
	if self.tab == "sent" then
		local post = posts[p.name] or { name = p.name, cls = p.cls, text = p.txt, tags = {} }
		if not post.tags or #post.tags == 0 then
			-- 기억해 둔 던전 이름으로 {던전} 채우기
			for k, d in pairs(DG) do if d.label == p.tag then post.tags = { k } end end
		end
		self:Whisper(post)
		return
	end
	if p.sent and time() - p.sent < 600 then OpenTell(p.name, ""); return end
	self:Whisper(p)
end

function M:Open()
	local f = self.frame or self:Build()
	f:Show()
	self:Paint()
end

function M:Toggle()
	local f = self.frame or self:Build()
	if f:IsShown() then f:Hide() else self:Open() end
end

-------------------------------------------------------------------------------
function M:Init()
	local e = CreateFrame("Frame")
	for _, ev in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_GUILD" }) do pcall(e.RegisterEvent, e, ev) end
	e:SetScript("OnEvent", function(_, ev, ...)
		local ok, err = pcall(M.OnChat, M, ev, ...)
		if not ok and Ink.LogError then Ink:LogError("LFG.OnChat: " .. tostring(err)) end
	end)
	-- 창이 열려 있으면 30초마다 시간 · 사라질 글 정리
	C_Timer.NewTicker(30, function() if M.frame and M.frame:IsShown() then M:Paint() end end)
	local key = CreateFrame("Button", "FOALFGKey", UIParent)
	key:Hide()
	key:SetScript("OnClick", function() M:Toggle() end)
	SLASH_FOALFG1 = "/파찾"
	SLASH_FOALFG2 = "/foalfg"
	SLASH_FOALFG3 = "/파티찾기도우미"
	SlashCmdList.FOALFG = function() M:Toggle() end
end
_G["BINDING_NAME_CLICK FOALFGKey:LeftButton"] = "파티찾기 도우미 열기 · 닫기"
