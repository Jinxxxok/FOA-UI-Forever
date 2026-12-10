-- FOA UI · 행동단축바
--  블리자드 행동단축바 대신 FOA 가 직접 만든 바 (LibActionButton-1.0).
--  편집 모드에서 위치 · 버튼 수 · 한 줄 칸 수 · 버튼 크기 · 간격 · 빈칸 표시를 바 하나하나 조절한다.
--  태세 바 · 소환수 바는 블리자드 버튼을 그대로 쓰되 FOA 틀로 옮겨서 똑같이 조절한다.
--  처음 켤 때는 지금 블리자드 바 배치(위치 · 크기 · 줄 수)를 읽어서 그대로 이어받는다.

local ADDON, ns = ...
local Ink = ns.Ink
local C, F = Ink.c, Ink.font
local M = Ink:Module("Bars")
ns.Bars = M

local LAB = LibStub and LibStub("LibActionButton-1.0", true)

-- page: 이 바가 보여주는 행동 페이지 (1페이지 = 행동 칸 1~12)
-- bind: 블리자드 단축키 명령 (키 설정 창의 "행동 단축바 n번 칸")
-- blizz: 숨길 블리자드 바 / prefix: 그 바의 버튼 이름
local BARS = {
	{ key = "bar1", label = "행동단축바 1", page = 1, bind = "ACTIONBUTTON", blizz = { "MainActionBar", "MainMenuBar" }, prefix = "ActionButton", main = true },
	{ key = "bar2", label = "행동단축바 2", page = 6, bind = "MULTIACTIONBAR1BUTTON", blizz = { "MultiBarBottomLeft" }, prefix = "MultiBarBottomLeftButton" },
	{ key = "bar3", label = "행동단축바 3", page = 5, bind = "MULTIACTIONBAR2BUTTON", blizz = { "MultiBarBottomRight" }, prefix = "MultiBarBottomRightButton" },
	{ key = "bar4", label = "행동단축바 4", page = 3, bind = "MULTIACTIONBAR3BUTTON", blizz = { "MultiBarRight" }, prefix = "MultiBarRightButton" },
	{ key = "bar5", label = "행동단축바 5", page = 4, bind = "MULTIACTIONBAR4BUTTON", blizz = { "MultiBarLeft" }, prefix = "MultiBarLeftButton" },
	{ key = "bar6", label = "행동단축바 6", page = 13, bind = "MULTIACTIONBAR5BUTTON", blizz = { "MultiBar5" }, prefix = "MultiBar5Button", optional = true },
	{ key = "bar7", label = "행동단축바 7", page = 14, bind = "MULTIACTIONBAR6BUTTON", blizz = { "MultiBar6" }, prefix = "MultiBar6Button", optional = true },
	{ key = "bar8", label = "행동단축바 8", page = 15, bind = "MULTIACTIONBAR7BUTTON", blizz = { "MultiBar7" }, prefix = "MultiBar7Button", optional = true },
}
local EXTRA = {
	{ key = "stance", label = "태세 바", blizz = "StanceBar", prefix = "StanceButton", count = 10, bind = "SHAPESHIFTBUTTON" },
	{ key = "pet", label = "소환수 바", blizz = "PetActionBar", prefix = "PetActionButton", count = 10, bind = "BONUSACTIONBUTTON",
		vis = "[petbattle][vehicleui][overridebar][possessbar] hide; [@pet,exists] show; hide" },
}

-- 기본값 (블리자드 배치를 못 읽었을 때). 위치는 1920x1080 시안 기준
local W12 = 12 * 36 + 11 * 4
local DEF = {
	bar1 = { on = true, num = 12, per = 12, size = 36, gap = 4, grid = true, mode = "center", x = (1920 - W12) / 2, y = 1030 },
	bar2 = { on = true, num = 12, per = 12, size = 36, gap = 4, grid = true, mode = "center", x = (1920 - W12) / 2, y = 990 },
	bar3 = { on = true, num = 12, per = 12, size = 36, gap = 4, grid = true, mode = "center", x = (1920 - W12) / 2, y = 950 },
	bar4 = { on = false, num = 12, per = 1, size = 34, gap = 4, grid = true, mode = "right", x = 10, y = 330 },
	bar5 = { on = false, num = 12, per = 1, size = 34, gap = 4, grid = true, mode = "right", x = 48, y = 330 },
	bar6 = { on = false, num = 12, per = 1, size = 34, gap = 4, grid = true, mode = "right", x = 86, y = 330 },
	bar7 = { on = false, num = 12, per = 1, size = 34, gap = 4, grid = true, mode = "right", x = 124, y = 330 },
	bar8 = { on = false, num = 12, per = 1, size = 34, gap = 4, grid = true, mode = "right", x = 162, y = 330 },
	stance = { on = true, num = 10, per = 10, size = 28, gap = 4, mode = "center", x = (1920 - W12) / 2, y = 914 },
	pet = { on = true, num = 10, per = 10, size = 28, gap = 4, mode = "center", x = (1920 + W12) / 2 - (10 * 28 + 9 * 4), y = 914 },
}

local function Settings(key)
	local db = Ink.cdb.bars
	db[key] = db[key] or {}
	local s, d = db[key], DEF[key]
	for k, v in pairs(d) do if s[k] == nil and k ~= "mode" and k ~= "x" and k ~= "y" then s[k] = v end end
	return s
end
M.Settings = Settings

-- 블리자드 바 숨기기: 부모만 숨김 틀로 (Hide/이벤트 끄기는 오염 위험이 있어 안 함)
-- 블리자드 바를 숨긴 기록은 FOA 안쪽 표에만 둔다.
--  블리자드 틀에 값을 써 넣으면(frame.xxx = …) 블리자드 코드가 그 틀을 읽을 때 실행이 FOA 로 오염돼
--  전투 중 바 위치 바꾸기 · 행동 단추 갱신이 막히고 기술을 쓸 때마다 오류가 난다.
local blizzHidden = setmetatable({}, { __mode = "k" })
local reparenting = setmetatable({}, { __mode = "k" })
local function ToHidden(f)
	reparenting[f] = true
	f:SetParent(Ink.hidden)
	reparenting[f] = nil
end

local function HideBlizz(frame)
	if type(frame) == "string" then frame = _G[frame] end
	if not frame or blizzHidden[frame] then return end
	blizzHidden[frame] = true
	frame:SetParent(Ink.hidden)
	hooksecurefunc(frame, "SetParent", function(self, p)
		if p == Ink.hidden or reparenting[self] then return end
		local function again()
			if EditModeManagerFrame and EditModeManagerFrame:IsShown() then C_Timer.After(0.3, again) return end
			if InCombatLockdown() then M.pendingHide = true return end
			ToHidden(self)
		end
		C_Timer.After(0, again)
	end)
end

-------------------------------------------------------------------------------
-- 지금 블리자드 바 배치 읽기 (처음 한 번)
-------------------------------------------------------------------------------
local function RootBox(r)
	local l, t = r:GetLeft(), r:GetTop()
	local rl, rt = Ink.root:GetLeft(), Ink.root:GetTop()
	if not (l and t and rl and rt) then return end
	local k = r:GetEffectiveScale() / Ink.root:GetEffectiveScale()
	return l * k - rl, rt - t * k, r:GetWidth() * k, r:GetHeight() * k
end

local function ReadBlizz(prefix, frame, count)
	if not frame then return end
	local shown = {}
	for i = 1, count do
		local b = _G[prefix .. i]
		if b and b:IsShown() and b:IsVisible() then
			local x, y, w = RootBox(b)
			if x then shown[#shown + 1] = { x = x, y = y, w = w } end
		end
	end
	if #shown == 0 then return { on = false } end
	local minX, minY = math.huge, math.huge
	local cols, rows = {}, {}
	for _, b in ipairs(shown) do
		minX, minY = math.min(minX, b.x), math.min(minY, b.y)
		cols[math.floor(b.x / 4 + 0.5)] = true
		rows[math.floor(b.y / 4 + 0.5)] = true
	end
	local nc, nr = 0, 0
	for _ in pairs(cols) do nc = nc + 1 end
	for _ in pairs(rows) do nr = nr + 1 end
	local size = shown[1].w
	local gap = 4
	if #shown > 1 then
		local d = math.max(math.abs(shown[2].x - shown[1].x), math.abs(shown[2].y - shown[1].y))
		gap = math.max(0, math.min(12, math.floor(d - size + 0.5)))
	end
	return {
		on = true, num = #shown, per = math.max(1, nc),
		size = math.max(20, math.min(64, math.floor(size + 0.5))), gap = gap,
		x = minX, y = minY,
	}
end

function M:ImportBlizzard()
	local out = {}
	for _, d in ipairs(BARS) do
		local frame
		for _, n in ipairs(d.blizz) do frame = frame or _G[n] end
		local ok, r = pcall(ReadBlizz, d.prefix, frame, 12)
		if ok and r then out[d.key] = r end
	end
	for _, d in ipairs(EXTRA) do
		local ok, r = pcall(ReadBlizz, d.prefix, _G[d.blizz], d.count)
		if ok and r and r.on then r.num = d.count; out[d.key] = r end
	end
	return out
end

-------------------------------------------------------------------------------
-- 바 만들기
-------------------------------------------------------------------------------
-- 1번 바가 보여줄 페이지
--  · 행동 페이지 넘기기(Shift+숫자 · Shift+↑↓ 기본 단축키)는 기본으로 따르지 않는다
--    전투 중 Shift 기술을 누르다 Shift+2 가 같이 눌리면 1번 바가 빈 2페이지로 넘어가 "스킬이 다 빠진" 것처럼 보였다
--    (FOA 2 ~ 5번 바가 3 ~ 6페이지를 이미 따로 보여 준다 · 설정 "Shift+숫자 페이지 넘기기"로 켤 수 있음)
--  · 은신 · 태세 · 형상 바(보너스 페이지)와 넘긴 페이지는 그 페이지에 하나라도 있을 때만 · 다 비어 있으면 1페이지 그대로
--    (특성을 바꿨더니 은신 바가 비어 있어 은신하자마자 아무것도 못 누르는 일이 없게)
--  상태 드라이버는 전투 중에 못 바꾸니, 칸이 바뀌면 전투 밖에서 다시 만든다 (M:UpdateMainDriver)
local function PageHas(p)
	if not HasAction then return true end
	for slot = (p - 1) * 12 + 1, p * 12 do
		if HasAction(slot) then return true end
	end
	return false
end
M.PageHas = PageHas

local BONUS = { { 5, 11 }, { 1, 7 }, { 2, 8 }, { 3, 9 }, { 4, 10 } }
local function MainDriver()
	local s = ""
	if GetOverrideBarIndex then s = s .. "[overridebar] " .. GetOverrideBarIndex() .. "; " end
	if GetVehicleBarIndex then s = s .. "[vehicleui][possessbar] " .. GetVehicleBarIndex() .. "; " end
	if GetTempShapeshiftBarIndex then s = s .. "[shapeshift] " .. GetTempShapeshiftBarIndex() .. "; " end
	if Ink.db.barPaging then
		for p = 2, 6 do
			if PageHas(p) then s = s .. "[bar:" .. p .. "] " .. p .. "; " end
		end
	end
	for _, b in ipairs(BONUS) do
		-- 5번(본섭 하늘비행 바)은 게임이 탈 때 채워 주는 칸이라 비어 있어도 따른다
		if b[1] == 5 or PageHas(b[2]) then s = s .. "[bonusbar:" .. b[1] .. "] " .. b[2] .. "; " end
	end
	return s .. "1"
end
M.MainDriver = MainDriver

function M:UpdateMainDriver()
	local d = self.list and self.list[1]
	local h = d and d.main and d.header
	if not h then return end
	if InCombatLockdown() then self.pendingDriver = true return end
	self.pendingDriver = nil
	local s = MainDriver()
	if s == self.driverNow then return end
	self.driverNow = s
	RegisterStateDriver(h, "page", s)
end

-- 1번 바 페이지 기록 (원인 추적용 · 저장 파일의 pageLog, 최근 30개)
--  page = 게임 행동 페이지 · bonus = 은신 · 태세 번호 · show = FOA 1번 바가 실제로 보여 준 페이지 · empty = 그 페이지가 비었나
function M:LogPage(why)
	local d = self.list and self.list[1]
	local h = d and d.main and d.header
	if not h then return end
	local page = GetActionBarPage and GetActionBarPage() or 1
	local bonus = GetBonusBarOffset and GetBonusBarOffset() or 0
	local show = tonumber(h:GetAttribute("state") or "") or 1
	local last = self.pageLast
	if last and last.page == page and last.bonus == bonus and last.show == show then return end
	local e = { t = date and date("%m-%d %H:%M:%S") or "", why = why, page = page, bonus = bonus, show = show,
		empty = (not PageHas(show)) and 1 or nil, c = InCombatLockdown() and 1 or nil }
	self.pageLast = e
	local L = Ink.cdb.pageLog
	if type(L) ~= "table" then L = {}; Ink.cdb.pageLog = L end
	L[#L + 1] = e
	while #L > 30 do table.remove(L, 1) end
	-- 행동 페이지를 넘겼는데 FOA 1번 바는 그대로일 때: 한 번만 알려 준다 (헷갈리지 않게)
	if page ~= 1 and not Ink.db.barPaging and not self.pageHinted then
		self.pageHinted = true
		print("|cffFFF468FOA|r 행동 페이지가 " .. page .. "(으)로 넘어갔지만 FOA 1번 바는 그대로 둬요 · Shift+숫자 페이지 넘기기는 설정 → 행동단축바에서 켤 수 있어요")
	end
end

local function ButtonConfig(d, i, s)
	return {
		outOfRangeColoring = "button",
		tooltip = "enabled",
		cooldownCount = true, -- 쿨타임 남은 시간 숫자 (게임 설정과 상관없이 항상)
		showGrid = s.grid ~= false,
		colors = { range = { 0.85, 0.25, 0.22 }, mana = { 0.45, 0.55, 1 } },
		-- 착용 중인 장신구 · 무기의 초록 테두리: 블리자드 그림(46x45 · 왼쪽 위 고정)이 FOA 칸보다 커서 오른쪽 아래로 삐져나왔다
		--  → LAB 기본 테두리는 끄고 FOA 둥근 테두리를 초록으로 칸 안에 맞춰 그린다 (PaintEquipped)
		hideElements = { macro = false, hotkey = false, equipped = true, border = true, borderIfEmpty = true },
		keyBoundTarget = d.bind .. i,
		flyoutDirection = "UP",
		actionButtonUI = d.main and true or false,
		text = {
			hotkey = { font = { font = F.latinB, size = 11, flags = "OUTLINE" }, color = { 0.92, 0.92, 0.92 },
				position = { anchor = "TOPRIGHT", relAnchor = "TOPRIGHT", offsetX = -4, offsetY = -4 }, justifyH = "RIGHT" },
			count = { font = { font = F.latinB, size = 11, flags = "OUTLINE" }, color = { 1, 1, 1 },
				position = { anchor = "BOTTOMRIGHT", relAnchor = "BOTTOMRIGHT", offsetX = -3, offsetY = 3 }, justifyH = "RIGHT" },
			-- 매크로 이름 (모양 · 보이기는 Blizzard.lua StyleMacroName · 설정 "매크로 이름")
			macro = { font = { font = F.semi, size = 10, flags = "" }, color = { 0.96, 0.95, 0.92 },
				position = { anchor = "BOTTOM", relAnchor = "BOTTOM", offsetX = 0, offsetY = 3 }, justifyH = "CENTER" },
		},
	}
end

local function Skin(b, small)
	local bz = Ink.modules.Blizzard
	if bz and bz.SkinActionButton then pcall(bz.SkinActionButton, b, small) end
end

-- 착용 중인 아이템(장신구 · 무기 등)이 들어 있는 칸: 칸 크기에 맞춘 초록 둥근 테두리
local EQUIP_C = { 0.44, 0.83, 0.6 }
local function PaintEquipped(b)
	local sk = b and b.inkSkin
	if not sk then return end
	local eq = false
	if b.IsEquipped then
		local ok, v = pcall(b.IsEquipped, b)
		eq = ok and Ink.plain(v) and true or false
	end
	if eq and not sk.equip then
		sk.equip = Ink:Round(sk.top, "OVERLAY", false, true, 1)
		sk.equip:SetAllPoints(b)
		sk.equip:SetVertexColor(EQUIP_C[1], EQUIP_C[2], EQUIP_C[3], 0.9)
	end
	if sk.equip then sk.equip:SetShown(eq) end
end
M.PaintEquipped = PaintEquipped

function M:BuildBar(d)
	local s = Settings(d.key)
	local h = CreateFrame("Frame", "FOA" .. d.key:gsub("^%l", string.upper), Ink.root, "SecureHandlerStateTemplate")
	h:SetSize(10, 10)
	h:SetFrameStrata("LOW")
	d.header = h
	d.buttons = {}
	for i = 1, 12 do
		local b = LAB:CreateButton(i, h:GetName() .. "Button" .. i, h, ButtonConfig(d, i, s))
		b:SetSize(s.size or 36, s.size or 36) -- 효과(쿨 끝 고리) 크기가 처음 크기를 따라가므로 먼저
		if d.main then
			for p = 1, 18 do b:SetState(p, "action", (p - 1) * 12 + i) end
		end
		b:SetState(0, "action", (d.page - 1) * 12 + i)
		b.foaCmd = d.bind .. i
		-- 잠금: Shift(블리자드 "행동 집기" 키)를 누른 채 끌어야 빠진다
		b:SetAttribute("buttonlock", Ink.db.barLock ~= false)
		d.buttons[i] = b
		Skin(b)
		pcall(PaintEquipped, b)
	end
	if d.main then
		h:SetAttribute("_onstate-page", [[
			self:SetAttribute("state", newstate)
			control:ChildUpdate("state", newstate)
		]])
		self.driverNow = MainDriver()
		RegisterStateDriver(h, "page", self.driverNow)
	end
	Ink:Movable(d.key, d.label, h, DEF[d.key].mode, DEF[d.key].x, DEF[d.key].y)
	Ink.movers[d.key].opts = self:Options(d)
end

-- 태세 · 소환수 바: 블리자드 버튼을 FOA 틀로 옮긴다 (블리자드가 버튼 상태는 계속 관리)
function M:BuildExtra(d)
	local blizzBar = _G[d.blizz]
	if not blizzBar then return end
	local h = CreateFrame("Frame", "FOA" .. d.key:gsub("^%l", string.upper) .. "Bar", Ink.root, "SecureHandlerStateTemplate")
	h:SetSize(10, 10)
	h:SetFrameStrata("LOW")
	d.header = h
	d.buttons = {}
	for i = 1, d.count do
		local b = _G[d.prefix .. i]
		if b then
			b.foaCmd = d.bind .. i
			d.buttons[i] = b
			Skin(b, true)
		end
	end
	if Ink.cdb.barsImported then HideBlizz(blizzBar) end
	-- 블리자드가 버튼 자리를 다시 잡으면 FOA 배치로 되돌린다
	for _, fn in ipairs({ "UpdateGridLayout", "Layout", "UpdateLayout" }) do
		if type(blizzBar[fn]) == "function" then
			hooksecurefunc(blizzBar, fn, function() M:QueueLayout(d) end)
		end
	end
	Ink:Movable(d.key, d.label, h, DEF[d.key].mode, DEF[d.key].x, DEF[d.key].y)
	Ink.movers[d.key].opts = self:Options(d)
end

-------------------------------------------------------------------------------
-- 배치
-------------------------------------------------------------------------------
function M:LayoutBar(d)
	local h = d.header
	if not h then return end
	if InCombatLockdown() then self.pendingLayout = true return end
	-- 처음 켤 때 블리자드 배치를 읽기 전까지는 FOA 바를 숨겨 두고 태세 · 소환수 버튼도 안 옮긴다
	if not Ink.cdb.barsImported then
		if not d.count then h:Hide() end
		return
	end
	local s = Settings(d.key)
	local total = #d.buttons
	local n = math.max(1, math.min(s.num or total, total))
	-- 태세 바: 배운 태세 · 형상 수만큼만 (없으면 바를 숨긴다 · 빈칸만 남지 않게)
	local forms
	if d.key == "stance" then
		forms = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
		n = math.max(1, math.min(n, forms))
	end
	local per = math.max(1, math.min(s.per or n, n))
	local size, gap = s.size or 36, s.gap or 4
	local rows = math.ceil(n / per)
	h:SetSize(per * size + (per - 1) * gap, rows * size + (rows - 1) * gap)
	for i, b in ipairs(d.buttons) do
		if b:GetParent() ~= h then b:SetParent(h) end
		b:ClearAllPoints()
		if i <= n then
			local r, c = math.floor((i - 1) / per), (i - 1) % per
			b:SetSize(size, size)
			b:SetPoint("TOPLEFT", h, "TOPLEFT", c * (size + gap), -r * (size + gap))
			b.foaHidden = nil
			if not d.count then b:Show() end -- 태세 · 소환수 칸은 블리자드가 보일지 정한다
		else
			b:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
			b.foaHidden = true
			b:Hide()
		end
	end
	if d.vis then
		if s.on == false then
			UnregisterStateDriver(h, "visibility")
			h:Hide()
		else
			RegisterStateDriver(h, "visibility", d.vis)
		end
	elseif s.on == false or forms == 0 then
		h:Hide()
	else
		h:Show()
	end
	-- 아이콘 크기가 바뀌면 쿨다운 숫자 · 효과 크기도 맞춘다
	if d.cfgDirty then
		d.cfgDirty = nil
		for i, b in ipairs(d.buttons) do
			if b.UpdateConfig and d.bind then b:UpdateConfig(ButtonConfig(d, i, s)) end
		end
	end
end

function M:QueueLayout(d)
	if self.layingOut then return end
	self.layingOut = true
	C_Timer.After(0, function()
		self.layingOut = nil
		self:LayoutAll()
	end)
end

function M:LayoutAll()
	for _, d in ipairs(self.list or {}) do self:LayoutBar(d) end
end

-- 게임 설정(ESC → 설정 → 행동 단축바)에서 "행동 단축바 2~8"을 켜고 끄면 FOA 바도 따라간다.
--  블리자드 값이 바뀐 순간만 따라가고, FOA 편집 모드에서 바꾼 값은 그대로 둔다.
local function BlizzBarShown(n)
	-- 이 파일의 Settings 는 FOA 설정 함수라서 블리자드 설정 표는 _G 에서 꺼낸다
	local BS = _G.Settings
	if type(BS) ~= "table" or not BS.GetValue then return nil end
	local ok, v = pcall(BS.GetValue, "PROXY_SHOW_ACTIONBAR_" .. n)
	if ok and v ~= nil then return v and true or false end
end

-- 2 · 3번 바를 1번 바와 같은 크기 · 간격으로 맞추고, 1번 바 바로 위에 차례로 쌓는다.
--  (처음 FOA 바로 바꿀 때 꺼져 있던 바는 기본 크기 36이라 1번 바와 달라진다)
function M:MatchBar1(keys)
	if InCombatLockdown() then return end
	local b1 = Settings("bar1")
	for _, key in ipairs(keys) do
		-- 바로 아래 바: 3번은 2번이 켜져 있으면 2번 위, 아니면 1번 위
		local prev = (key == "bar3" and Settings("bar2").on ~= false) and "bar2" or "bar1"
		local s = Settings(key)
		s.size, s.gap, s.sized = b1.size, b1.gap, true
		local d
		for _, x in ipairs(self.list or {}) do if x.key == key then d = x end end
		if d then
			d.cfgDirty = true
			self:LayoutBar(d)
			local lx, top = Ink:FrameBox(prev)
			if lx and d.header then
				local h = d.header:GetHeight()
				d.header:ClearAllPoints()
				d.header:SetPoint("TOPLEFT", Ink.root, "TOPLEFT", lx, -(top - h - (b1.gap or 4)))
				Ink:SavePos(key)
				Ink:ApplyPos(key)
			end
		end
	end
end

function M:SyncBlizzToggles()
	if not Ink.cdb.barsImported then return end
	local seen = Ink.cdb.bars.blizzSeen or {}
	local changed, any, adopted
	for n = 2, 8 do
		local v = BlizzBarShown(n)
		local key = "bar" .. n
		if v ~= nil and DEF[key] then
			any = true
			local s = Settings(key)
			if seen[n] == nil then
				-- 처음 보는 값: 블리자드 설정에서 켜 둔 바는 FOA 에서도 켠다 (끄지는 않는다)
				--  공용 배치 · 프리셋을 받아온 직후에는 받아온 그대로 둔다
				if v and s.on == false and not Ink.cdb.bars.noAdopt then
					s.on = true; changed = true
					if n <= 3 then adopted = adopted or {}; adopted[#adopted + 1] = key end
				end
			elseif seen[n] ~= v then
				s.on = v
				changed = true
			end
			seen[n] = v
		end
	end
	if any then Ink.cdb.bars.blizzSeen = seen; Ink.cdb.bars.noAdopt = nil end
	if changed then
		self:LayoutAll()
		for _, d in ipairs(self.list) do Ink:ApplyPos(d.key) end
		if adopted then self:MatchBar1(adopted) end
		if Ink.modules.Config and Ink.modules.Config.SyncOpts then pcall(Ink.modules.Config.SyncOpts, Ink.modules.Config) end
	end
	return any
end

-- 블리자드가 숨긴 태세 · 소환수 버튼(쓸 수 없는 칸)은 블리자드 판단대로 둔다
-- (LayoutBar 의 Show 는 행동 버튼에만)

-------------------------------------------------------------------------------
-- 편집 모드 옵션 (선택한 바 아래 줄에 나오는 조절 칸)
-------------------------------------------------------------------------------
function M:Options(d)
	local function get(k) return function() return Settings(d.key)[k] end end
	local function set(k, cfg)
		return function(v)
			if InCombatLockdown() then return end
			Settings(d.key)[k] = v
			if k == "size" or k == "gap" then Settings(d.key).sized = true end
			if cfg then d.cfgDirty = true end
			M:LayoutBar(d)
			Ink:ApplyPos(d.key)
			if k == "on" or k == "num" then M:UpdateBindings() end
		end
	end
	local max = #(d.buttons or {}) > 0 and #d.buttons or (d.count or 12)
	local o = {
		{ kind = "toggle", label = "켜기", get = function() return Settings(d.key).on ~= false end,
			set = function(v)
				set("on")(v)
				-- 처음 켜는 2 · 3번 바는 1번 바 크기에 맞춰서 1번 바 위에 놓는다
				if v and (d.key == "bar2" or d.key == "bar3") and not Settings(d.key).sized then M:MatchBar1({ d.key }) end
			end },
		{ kind = "step", label = "버튼 수", get = get("num"), set = set("num"), min = 1, max = max, step = 1 },
		{ kind = "step", label = "한 줄", get = get("per"), set = set("per"), min = 1, max = max, step = 1 },
		{ kind = "step", label = "크기", get = get("size"), set = set("size", true), min = 20, max = 64, step = 1 },
		{ kind = "step", label = "간격", get = get("gap"), set = set("gap"), min = 0, max = 16, step = 1 },
	}
	if d.bind and not d.count then
		o[#o + 1] = { kind = "toggle", label = "빈칸 표시", get = function() return Settings(d.key).grid ~= false end,
			set = function(v) set("grid", true)(v) end }
	end
	return o
end

-------------------------------------------------------------------------------
-- 단축키: 블리자드 명령(ACTIONBUTTON1 …)에 걸린 키를 FOA 버튼으로 돌린다
-------------------------------------------------------------------------------
function M:UpdateBindings()
	if InCombatLockdown() then self.pendingBind = true return end
	self.pendingBind = nil
	local owner = self.bindOwner
	ClearOverrideBindings(owner)
	for _, d in ipairs(BARS) do
		if d.header and Settings(d.key).on ~= false then
			local n = Settings(d.key).num or 12
			for i, b in ipairs(d.buttons) do
				if i <= n then
					for _, key in ipairs({ GetBindingKey(d.bind .. i) }) do
						SetOverrideBindingClick(owner, false, key, b:GetName(), "LeftButton")
					end
				end
			end
		end
	end
end

-------------------------------------------------------------------------------
-- FOA 단축키 설정 모드: 버튼 위에 마우스를 올리고 키를 누르면 그 칸에 연결
--  (블리자드 빠른 단축키 창은 블리자드 버튼만 알아서, FOA 바용으로 따로)
-------------------------------------------------------------------------------
local MODS = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1, UNKNOWN = 1, LMETA = 1, RMETA = 1 }
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function KeyString(key)
	if MODS[key] then return end
	local s = ""
	if IsAltKeyDown() then s = s .. "ALT-" end
	if IsControlKeyDown() then s = s .. "CTRL-" end
	if IsShiftKeyDown() then s = s .. "SHIFT-" end
	if IsMetaKeyDown and IsMetaKeyDown() then s = s .. "META-" end
	return s .. key
end

-- 단축키 저장 방식: 계정 공용 / 이 캐릭터만 (블리자드 설정의 "캐릭터 전용 단축키"와 같은 동작)
--  캐릭터로 바꿀 때: 지금(계정) 단축키를 저장 → 캐릭터 묶음을 불러오면 계정 것이 복사돼 온다 → 캐릭터로 저장
--  계정으로 되돌릴 때: 계정 묶음을 불러와 저장 (이 캐릭터 전용 단축키는 버려진다)
local SET_ACC = (Enum and Enum.BindingSet and Enum.BindingSet.Account) or ACCOUNT_BINDINGS or 1
local SET_CHAR = (Enum and Enum.BindingSet and Enum.BindingSet.Character) or CHARACTER_BINDINGS or 2
function Ink.CharBindings()
	return GetCurrentBindingSet and GetCurrentBindingSet() == SET_CHAR or false
end
function Ink.UseCharBindings(on)
	on = on and true or false
	if on == Ink.CharBindings() then return true end
	if InCombatLockdown() then
		print("|cffFFF468FOA|r 전투 중에는 단축키 저장 방식을 바꿀 수 없어요.")
		return false
	end
	if on then
		SaveBindings(SET_ACC)
		LoadBindings(SET_CHAR)
		SaveBindings(SET_CHAR)
		-- FOA 낚시 단축키도 이 캐릭터 쪽으로 복사해서 이어 쓴다
		if Ink.cdb and Ink.cdb.fishKey == nil and Ink.db.fishKey then Ink.cdb.fishKey = Ink.db.fishKey end
	else
		LoadBindings(SET_ACC)
		SaveBindings(SET_ACC)
	end
	local fm = Ink.modules.Fishing
	if fm and fm.ApplyKey then pcall(fm.ApplyKey, fm) end
	print("|cffFFF468FOA|r 단축키 저장: " .. (on and "|cff6FD39A이 캐릭터만|r  |cff8A9099다른 캐릭터에는 영향 없음|r" or "계정 공용  |cff8A9099모든 캐릭터가 같이 씀|r"))
	return true
end

function M:Bind(cmd, key)
	if InCombatLockdown() or not cmd then return end
	if key then
		SetBinding(key, cmd)
	else
		for _, k in ipairs({ GetBindingKey(cmd) }) do SetBinding(k) end
	end
	SaveBindings(GetCurrentBindingSet())
end

function M:KeybindOverlay(b)
	if b.foaKB then return b.foaKB end
	local o = CreateFrame("Button", nil, b)
	o:SetAllPoints()
	o:SetFrameLevel(b:GetFrameLevel() + 20)
	o:EnableMouse(true)
	o:EnableMouseWheel(true)
	o:RegisterForClicks("AnyUp")
	o.hl = Ink:Round(o, "OVERLAY", b:GetWidth() < 34, true)
	o.hl:SetAllPoints()
	o.hl:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 1)
	o.hl:Hide()
	o:SetScript("OnEnter", function(self)
		M.kbHover = b
		self.hl:Show()
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("단축키 설정", C.accent[1], C.accent[2], C.accent[3])
		local keys = { GetBindingKey(b.foaCmd) }
		GameTooltip:AddLine(#keys > 0 and ("지금: " .. table.concat(keys, ", ")) or "지금: 없음", 1, 1, 1)
		Ink.TipLine(GameTooltip, "키를 누르면 연결 · ESC 또는 오른쪽 클릭으로 지우기", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	o:SetScript("OnLeave", function(self)
		if M.kbHover == b then M.kbHover = nil end
		self.hl:Hide()
		GameTooltip:Hide()
	end)
	o:SetScript("OnClick", function(self, btn)
		if btn == "RightButton" then M:Bind(b.foaCmd)
		elseif MOUSE[btn] then M:Bind(b.foaCmd, KeyString(MOUSE[btn])) end
		self:GetScript("OnEnter")(self)
	end)
	o:SetScript("OnMouseWheel", function(self, delta)
		M:Bind(b.foaCmd, KeyString(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"))
		self:GetScript("OnEnter")(self)
	end)
	b.foaKB = o
	return o
end

function M:SetKeybindMode(on, force)
	if InCombatLockdown() and not force then return end
	self.kbOn = on and true or nil
	if not self.kbFrame then
		local k = CreateFrame("Frame", "FOAKeybindMode", UIParent)
		k:SetFrameStrata("FULLSCREEN_DIALOG")
		k:SetSize(720, 84)
		k:SetPoint("TOP", UIParent, "TOP", 0, -120)
		k.bg = Ink:Round(k, "BACKGROUND", false, false)
		k.bg:SetAllPoints()
		k.bg:SetVertexColor(0.05, 0.06, 0.08, 0.95)
		k.bd = Ink:Round(k, "BORDER", false, true)
		k.bd:SetAllPoints()
		k.bd:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.6)
		k.text = Ink:Text(k, F.semi, 13, C.text, "CENTER")
		k.text:SetPoint("TOP", 0, -14)
		k.text:SetText("단축키 설정 · 버튼에 마우스를 올리고 키를 누르세요 · 올린 채 ESC = 지우기 · 바깥에서 ESC = 끝")
		-- 아랫줄: 저장 방식 (계정 공용 / 이 캐릭터만)
		k.lab = Ink:Text(k, F.sans, 11, C.muted, "LEFT")
		k.lab:SetPoint("BOTTOMLEFT", 16, 19)
		k.lab:SetText("저장")
		local function SetBtn(label, char)
			local b = CreateFrame("Button", nil, k)
			b:SetSize(92, 26)
			b.bg = Ink:Round(b, "BACKGROUND", true, false)
			b.bg:SetAllPoints()
			b.t = Ink:Text(b, F.semi, 12, C.text, "CENTER")
			b.t:SetPoint("CENTER")
			b.t:SetText(label)
			b.char = char
			b:SetScript("OnClick", function() M:PickBindSet(char) end)
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
				GameTooltip:AddLine(char and "이 캐릭터만" or "계정 공용", 1, 1, 1)
				Ink.TipLine(GameTooltip, char and "지금 단축키를 이 캐릭터 전용으로 복사해서 따로 저장 · 다른 캐릭터 단축키는 그대로"
					or "모든 캐릭터가 같은 단축키를 써요 · 이 캐릭터 전용 단축키는 지워져요", 0.7, 0.72, 0.75)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			return b
		end
		k.acc = SetBtn("계정 공용", false)
		k.acc:SetPoint("LEFT", k.lab, "RIGHT", 10, 0)
		k.chr = SetBtn("이 캐릭터만", true)
		k.chr:SetPoint("LEFT", k.acc, "RIGHT", 4, 0)
		k.note = Ink:Text(k, F.sans, 11, C.muted, "LEFT")
		k.note:SetPoint("LEFT", k.chr, "RIGHT", 12, 0)
		k.note:SetWidth(360)
		-- 마우스로도 끝낼 수 있게 (버튼 위에서 ESC 는 지우기라서)
		k.done = CreateFrame("Button", nil, k)
		k.done:SetSize(56, 26)
		k.done:SetPoint("BOTTOMRIGHT", -12, 12)
		k.done.bg = Ink:Round(k.done, "BACKGROUND", true, false)
		k.done.bg:SetAllPoints()
		k.done.bg:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.18)
		k.done.t = Ink:Text(k.done, F.semi, 12, C.accent, "CENTER")
		k.done.t:SetPoint("CENTER")
		k.done.t:SetText("완료")
		k.done:SetScript("OnClick", function() M:SetKeybindMode(false) end)
		k:EnableKeyboard(true)
		k:SetPropagateKeyboardInput(false)
		k:SetScript("OnKeyDown", function(self, key)
			local b = M.kbHover
			-- ESC: 버튼 위에 마우스가 있으면 그 칸 단축키 지우기, 아니면 설정 끝내기
			if key == "ESCAPE" then
				if b then
					M:Bind(b.foaCmd)
					if b.foaKB then b.foaKB:GetScript("OnEnter")(b.foaKB) end
				else
					M:SetKeybindMode(false)
				end
				return
			end
			local ks = KeyString(key)
			if b and ks then
				M:Bind(b.foaCmd, ks)
				if b.foaKB then b.foaKB:GetScript("OnEnter")(b.foaKB) end
			end
		end)
		self.kbFrame = k
	end
	self.kbFrame:SetShown(on)
	self.bsConfirm = nil
	if on then self:PaintBindSet() end
	for _, d in ipairs(self.list or {}) do
		for _, b in ipairs(d.buttons or {}) do
			if on then self:KeybindOverlay(b):Show() elseif b.foaKB then b.foaKB:Hide() end
		end
	end
	local bz = Ink.modules.Blizzard
	if bz and bz.SetKeybindMode then bz:SetKeybindMode(on) end
end

-- 저장 방식 단추 색 · 안내 글
function M:PaintBindSet()
	local k = self.kbFrame
	if not k then return end
	local isChar = Ink.CharBindings()
	local a = C.accent
	for _, b in ipairs({ k.acc, k.chr }) do
		local on = b.char == isChar
		b.bg:SetVertexColor(a[1], a[2], a[3], on and 0.24 or 0.06)
		local c = on and a or C.soft
		b.t:SetTextColor(c[1], c[2], c[3])
	end
	if self.bsConfirm and GetTime() < self.bsConfirm then
		k.note:SetText("|cffFFB347한 번 더 누르면 계정 공용으로 · 이 캐릭터 전용 단축키는 지워져요|r")
	else
		self.bsConfirm = nil
		k.note:SetText(isChar and ("|cff6FD39A" .. (UnitName("player") or "이 캐릭터") .. "|r 전용으로 저장 중 · 다른 캐릭터 단축키는 그대로")
			or "모든 캐릭터가 같은 단축키를 써요")
	end
end

-- 계정 공용으로 되돌리기는 캐릭터 전용 단축키를 버리는 일이라 4초 안에 한 번 더 눌러야
function M:PickBindSet(char)
	if char == Ink.CharBindings() then return end
	if not char then
		local now = GetTime()
		if not (self.bsConfirm and now < self.bsConfirm) then
			self.bsConfirm = now + 4
			self:PaintBindSet()
			C_Timer.After(4.1, function() M:PaintBindSet() end)
			return
		end
	end
	self.bsConfirm = nil
	Ink.UseCharBindings(char)
	self:PaintBindSet()
	local b = self.kbHover
	if b and b.foaKB then b.foaKB:GetScript("OnEnter")(b.foaKB) end
end

-------------------------------------------------------------------------------
function M:Active()
	return self.on and true or false
end

-- 행동단축바 잠금 켜고 끄기 (전투 밖에서 바로) · 블리자드 태세 · 소환수 바도 같은 설정으로
function M:ApplyLock()
	if InCombatLockdown() then self.lockPending = true return end
	self.lockPending = nil
	local on = Ink.db.barLock ~= false
	for _, d in ipairs(self.list or {}) do
		for _, b in ipairs(d.buttons or {}) do
			if b.SetAttribute and b.config then b:SetAttribute("buttonlock", on) end
		end
	end
	if C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("lockActionBars") ~= nil then pcall(C_CVar.SetCVar, "lockActionBars", on and "1" or "0") end
end

-------------------------------------------------------------------------------
-- 쿨타임 숫자 (칸 가운데 · FOA 가 직접 쓴다)
--  포에버 12.x 에서는 LibActionButton 이 리테일 방식(지속시간 객체)으로 쿨다운을 그리는데,
--  장신구 · 아이템 · 매크로 칸은 그 값이 안 넘어와 숫자(때로는 회색 막까지)가 안 보였다.
--  → 칸의 쿨다운 정보를 직접 읽어 남은 시간을 쓰고, 회색 막이 비어 있으면 같은 값으로 막도 그린다.
--  전투 중 값이 비공개라 못 읽으면 블리자드 기본 숫자에 맡긴다 (그때만 기본 숫자를 켠다).
--  글자: 1시간 넘으면 "N시간" · 10분 넘으면 "N분" · 1분 넘으면 "m:ss" · 10초 아래는 소수 한 자리
--  매 화면(OnUpdate)마다 남은 시간을 보고 글자가 바뀔 때만 다시 쓴다 → 회색 막과 같은 박자로 부드럽게
--  회색 막은 아이콘 크기에 딱 맞춘다 (LibActionButton 은 칸 전체에 그려서 테두리까지 1px 덮었다)
--  색: 1분 넘으면 옅은 흰색 · 10초 아래 노랑 · 3초 아래 빨강 · 공용 재사용 대기시간(1.6초 이하)은 안 씀
--  조사 기록: Ink.db.barCDProbe = { 공개 · 비공개 = { 전투 중 횟수, 전투 밖 횟수 } } (전투 중 값이 감춰지는지)
-------------------------------------------------------------------------------
do
	local issecret = issecretvalue or function() return false end
	local all, active = {}, {}
	local dirty, sinceScan = true, 0

	local function On() return Ink.db.barCDText ~= false end

	local function Probe(k)
		local p = Ink.db.barCDProbe
		if type(p) ~= "table" then p = {}; Ink.db.barCDProbe = p end
		local t = p[k]
		if not t then t = { 0, 0 }; p[k] = t end
		local i = InCombatLockdown() and 1 or 2
		t[i] = t[i] + 1
	end

	local function Text(b)
		local fs = b.inkCDText
		local w = math.floor((b:GetWidth() or 36) + 0.5)
		if fs and fs.w == w then return fs end
		if not fs then
			local host = (b.inkSkin and b.inkSkin.top) or b
			fs = host:CreateFontString(nil, "OVERLAY", nil, 6)
			fs:SetPoint("CENTER", b, "CENTER", 0, 0)
			fs:SetJustifyH("CENTER")
			fs:SetShadowOffset(1, -1)
			fs:SetShadowColor(0, 0, 0, 1)
			fs:Hide()
			b.inkCDText = fs
		end
		fs.w = w
		fs.big = math.max(10, math.min(18, math.floor(w * 0.42)))
		fs.small = math.max(9, math.floor(fs.big * 0.8))
		fs.cur = nil
		return fs
	end

	-- 칸 하나의 쿨다운: 시작 · 길이 · 속도 / "secret" / nil(없음)
	local function Read(b)
		local s, d, en, mr
		if b.inkCDKind == "stance" then
			if not GetShapeshiftFormCooldown then return end
			s, d, en = GetShapeshiftFormCooldown(b.inkCDIdx)
		elseif b.inkCDKind == "pet" then
			if not GetPetActionCooldown then return end
			s, d, en = GetPetActionCooldown(b.inkCDIdx)
		else
			if b.HasAction then
				local okH, has = pcall(b.HasAction, b)
				if not okH or issecret(has) or not has then return end
			end
			if not b.GetCooldownInfo then return end
			local ok, info = pcall(b.GetCooldownInfo, b)
			if not ok or type(info) ~= "table" then return end
			s, d, en, mr = info.startTime, info.duration, info.isEnabled, info.modRate
		end
		if issecret(s) or issecret(d) then return "secret" end
		if type(s) ~= "number" or type(d) ~= "number" or s <= 0 or d <= 1.6 then return end
		if not issecret(en) and (en == false or en == 0) then return end -- 아직 시작 안 함 (전투 끝나야 도는 물약 등)
		if issecret(mr) or type(mr) ~= "number" or mr <= 0 then mr = 1 end
		return s, d, mr
	end

	-- 남은 시간 → 글자 바뀜 단위(key) · 글자 · 작은 글씨?  (올림: 0이 되는 순간 사라진다)
	local ceil = math.ceil
	local function Key(r)
		if r >= 600 then return ceil(r / 60) end
		if r >= 10 then return 100000 + ceil(r) end
		return -ceil(r * 10)
	end
	local function Fmt(r)
		if r > 3540 then return ceil(r / 3600) .. "시간", true end -- 59분 넘게 남으면 "1시간" ("60분" 대신)
		if r >= 600 then return ceil(r / 60) .. "분", true end
		if r >= 60 then local t = ceil(r); return string.format("%d:%02d", math.floor(t / 60), t % 60), true end
		if r >= 10 then return tostring(ceil(r)), false end
		return string.format("%.1f", ceil(r * 10) / 10), false
	end

	-- 블리자드 기본 숫자 켜기/끄기 (LibActionButton 이 설정을 다시 읽으며 켤 수 있어서 끌 때는 매번)
	local function Builtin(b, show)
		local cd = b.cooldown or b.Cooldown
		if cd and cd.SetHideCountdownNumbers and (b.inkCDBuiltin ~= show or not show) then
			b.inkCDBuiltin = show
			pcall(cd.SetHideCountdownNumbers, cd, not show)
		end
	end

	local function Scan()
		sinceScan = 0
		dirty = false
		for i = #active, 1, -1 do active[i] = nil end
		local on = On()
		local nPlain, nSecret = 0, 0
		for b in pairs(all) do
			local s, d, mr
			if on and b:IsVisible() then
				local ok, a1, a2, a3 = pcall(Read, b)
				if ok then s, d, mr = a1, a2, a3 end
			end
			if s == "secret" then
				nSecret = nSecret + 1
				if b.inkCDText then b.inkCDText:Hide() end
				Builtin(b, true)
			elseif s then
				nPlain = nPlain + 1
				Builtin(b, false)
				b.inkCDS, b.inkCDD = s, d
				active[#active + 1] = b
				-- 회색 막이 비어 있으면 (리테일 방식 값이 안 넘어온 칸) 같은 값으로 그린다
				local cd = b.cooldown or b.Cooldown
				if cd and not cd:IsShown() and GetTime() < s + d - 0.3 then pcall(cd.SetCooldown, cd, s, d, mr) end
			else
				if b.inkCDText then b.inkCDText:Hide() end
				-- 끄면 블리자드 기본 숫자로 되돌린다
				if not on then Builtin(b, true) end
			end
		end
		if nSecret > 0 then Probe("비공개") end
		if nPlain > 0 then Probe("공개") end
	end

	local C_LONG, C_MID, C_SOON, C_NOW = { 0.86, 0.87, 0.89 }, C.text, C.accent, C.red
	local function Paint()
		local now = GetTime()
		for _, b in ipairs(active) do
			local r = b.inkCDS + b.inkCDD - now
			local fs = Text(b)
			if r <= 0.05 or not b:IsVisible() then
				if fs:IsShown() then fs:Hide() end
				fs.key = nil
			else
				local key = Key(r)
				if fs.key ~= key or not fs:IsShown() then
					fs.key = key
					local txt, small = Fmt(r)
					local size = small and fs.small or fs.big
					if fs.cur ~= size then fs:SetFont(F.latinB, size, "OUTLINE"); fs.cur = size end
					local col = (r < 3 and C_NOW) or (r < 10 and C_SOON) or (r < 60 and C_MID) or C_LONG
					fs:SetTextColor(col[1], col[2], col[3])
					fs:SetText(txt)
					fs:Show()
				end
			end
		end
	end

	-- 회색 막을 아이콘에 딱 맞춘다 (칸 가운데 · 아이콘과 같은 크기)
	local function FitCooldown(b)
		local cd, icon = b.cooldown, b.icon
		if not (cd and icon and cd.ClearAllPoints) then return end
		cd:ClearAllPoints()
		cd:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
		cd:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
	end
	M.FitCooldown = FitCooldown

	function M:CDTextAdd(b, kind, idx)
		if not b or all[b] then return end
		all[b] = true
		b.inkCDKind, b.inkCDIdx = kind, idx
		if not kind then pcall(FitCooldown, b) end
		dirty = true
	end

	function M:CDTextRefresh()
		dirty = true
		Scan()
		Paint()
	end

	function M:InitCDText()
		for _, d in ipairs(self.list or {}) do
			local kind = (d.key == "stance" and "stance") or (d.key == "pet" and "pet") or nil
			for i, b in pairs(d.buttons or {}) do self:CDTextAdd(b, kind, i) end
		end
		local ev = CreateFrame("Frame")
		for _, e in ipairs({ "ACTIONBAR_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "PET_BAR_UPDATE_COOLDOWN",
			"UPDATE_SHAPESHIFT_COOLDOWN", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
			"PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_EQUIPMENT_CHANGED" }) do
			pcall(ev.RegisterEvent, ev, e)
		end
		ev:SetScript("OnEvent", function() dirty = true end)
		-- 매 화면: 쿨다운이 바뀌면 바로(0.05초 안) 다시 읽고, 글자는 바뀔 때만 쓴다
		local driver = CreateFrame("Frame")
		driver:SetScript("OnUpdate", function(_, elapsed)
			sinceScan = sinceScan + elapsed
			if (dirty and sinceScan >= 0.05) or sinceScan >= 0.5 then
				local ok, err = pcall(Scan)
				if not ok and not M.cdTextErr then M.cdTextErr = true; Ink:LogError("Bars.CDText: " .. tostring(err)) end
			end
			if #active > 0 then pcall(Paint) end
		end)
	end
end

function M:Init()
	if Ink.db.actionBars == false or not LAB then return end
	self.on = true
	if LAB.RegisterCallback then
		LAB.RegisterCallback(self, "OnButtonUpdate", function(_, b)
			pcall(PaintEquipped, b)
			if M.FitCooldown then pcall(M.FitCooldown, b) end
		end)
	end
	self.bindOwner = CreateFrame("Frame")
	Ink.cdb.bars = Ink.cdb.bars or {}
	self.list = {}
	for _, d in ipairs(BARS) do
		local exists
		for _, n in ipairs(d.blizz) do exists = exists or _G[n] end
		if exists or not d.optional then
			self:BuildBar(d)
			self.list[#self.list + 1] = d
		end
	end
	for _, d in ipairs(EXTRA) do
		self:BuildExtra(d)
		if d.header then self.list[#self.list + 1] = d end
	end
	-- 예전 버전에서 새 캐릭터 1번 바가 꺼진 채로 저장된 경우 되살리기 (한 번만)
	if Ink.cdb.barsImported and not Ink.cdb.barsFix1 then
		Ink.cdb.barsFix1 = true
		local b1 = Ink.cdb.bars.bar1
		if b1 and b1.on == false then b1.on = true end
	end
	if Ink.cdb.barsImported then
		self:HideAllBlizz()
	else
		-- 처음 켤 때: 블리자드 편집 모드 배치가 다 잡힌 뒤에 읽어서 이어받는다.
		-- 그때까지는 FOA 바를 숨겨 두고 블리자드 바를 그대로 쓴다.
		C_Timer.After(3, function() M:FirstImport() end)
	end
	self:LayoutAll()
	for _, d in ipairs(self.list) do Ink:ApplyPos(d.key) end
	if Ink.cdb.barsImported then self:UpdateBindings() end
	-- 블리자드 설정 값이 늦게 잡힐 수 있어서 접속 직후 몇 번 더 본다
	local tries = 0
	local function retry()
		tries = tries + 1
		if InCombatLockdown() then M.pendingSync = true
		elseif not M:SyncBlizzToggles() and tries < 10 then C_Timer.After(2, retry) end
	end
	retry()
	C_Timer.After(5, function() if InCombatLockdown() then M.pendingSync = true else M:SyncBlizzToggles() end end)
	-- 예전 버전: 나중에 켠 2 · 3번 바가 기본 크기(36)로 남아 1번 바와 크기가 다른 경우 한 번 맞춘다
	C_Timer.After(7, function()
		if not Ink.cdb.barsImported or Ink.cdb.barsSizeFix or InCombatLockdown() then return end
		Ink.cdb.barsSizeFix = true
		local b1 = Settings("bar1")
		if b1.size == 36 and b1.gap == 4 then return end
		local keys = {}
		for _, key in ipairs({ "bar2", "bar3" }) do
			local s = Settings(key)
			if s.on ~= false and not s.sized and s.size == 36 and s.gap == 4 then keys[#keys + 1] = key end
		end
		if #keys > 0 then M:MatchBar1(keys) end
	end)
	if MultiActionBar_Update then
		hooksecurefunc("MultiActionBar_Update", function()
			C_Timer.After(0, function()
				if InCombatLockdown() then M.pendingSync = true else M:SyncBlizzToggles() end
			end)
		end)
	end

	pcall(self.ApplyLock, self)
	do
		local ok, err = pcall(self.InitCDText, self)
		if not ok then Ink:LogError("Bars.InitCDText: " .. tostring(err)) end
	end
	local ev = CreateFrame("Frame")
	ev:RegisterEvent("UPDATE_BINDINGS")
	ev:RegisterEvent("PLAYER_REGEN_ENABLED")
	ev:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
	ev:RegisterEvent("PET_BAR_UPDATE")
	ev:RegisterEvent("PLAYER_REGEN_DISABLED")
	-- 1번 바 페이지: 칸이 바뀌면(특성 바꾸기 · 끌어다 놓기) 비어 있는 은신 · 태세 바를 다시 판단 · 페이지 기록
	for _, e in ipairs({ "ACTIONBAR_SLOT_CHANGED", "PLAYER_ENTERING_WORLD", "ACTIVE_TALENT_GROUP_CHANGED",
		"UPDATE_BONUS_ACTIONBAR", "ACTIONBAR_PAGE_CHANGED", "UPDATE_SHAPESHIFT_FORM" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	local driverQueued
	local function QueueDriver(delay)
		if driverQueued then return end
		driverQueued = true
		C_Timer.After(delay or 0.3, function() driverQueued = nil; pcall(M.UpdateMainDriver, M) end)
	end
	ev:SetScript("OnEvent", function(_, event)
		if event == "ACTIONBAR_SLOT_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
			QueueDriver(0.3)
			return
		elseif event == "PLAYER_ENTERING_WORLD" then
			QueueDriver(2)
			return
		elseif event == "UPDATE_BONUS_ACTIONBAR" or event == "ACTIONBAR_PAGE_CHANGED" or event == "UPDATE_SHAPESHIFT_FORM" then
			-- 상태 드라이버가 먼저 돌도록 한 박자 뒤에 읽는다
			C_Timer.After(0.25, function() pcall(M.LogPage, M, event == "ACTIONBAR_PAGE_CHANGED" and "page" or "bonus") end)
			return
		end
		if event == "PLAYER_REGEN_DISABLED" then
			if M.kbOn then M:SetKeybindMode(false, true) end
		elseif event == "UPDATE_BINDINGS" then
			if Ink.cdb.barsImported then M:UpdateBindings() end
		elseif event == "PLAYER_REGEN_ENABLED" then
			if M.pendingImport then M.pendingImport = nil; M:FirstImport() end
			if M.pendingSync then M.pendingSync = nil; M:SyncBlizzToggles() end
			if M.pendingBind then M:UpdateBindings() end
			if M.pendingLayout then M.pendingLayout = nil; M:LayoutAll() end
			if M.pendingHide then M.pendingHide = nil; M:HideAllBlizz() end
			if M.lockPending then M:ApplyLock() end
			if M.pendingDriver then M:UpdateMainDriver() end
		else
			M:QueueLayout()
		end
	end)
end

-- 숨긴 블리자드 기본 단축바의 이벤트 틀 끄기 (FOA 단축바를 쓸 때만 · 전투 밖)
--  블리자드 버튼은 숨겨도 이벤트 틀(ActionBarButtonEventsFrame)이 쿨다운 · 칸 변경을 계속 나눠 주고,
--  실행이 한 번 FOA 로 오염되면(가방 · 주문책에서 끌어다 놓기 등) 전투 중 쿨다운마다 "비밀 값" 오류를 냈다
--  (11-11 ~ 11-17 오류 기록 11만 번 · 은신 때마다 블리자드가 숨은 바를 다시 배치하려다 막힘 수백 번)
--  · 단축바 행동 이벤트 틀: 모두 끔 (FOA 단축바는 자기 이벤트로 그린다)
--  · 단축바 버튼 이벤트 틀: 칸 변경만 남김 (추가 행동 단추가 뜨는 데 필요)
--  · 단축바 관리자: 설정 불러오기 · 추가 행동 바만 남김 (페이지 · 은신 · 탈것은 FOA 1번 바 상태가 맡는다)
--  다른 대형 UI 애드온과 같은 방식 · 블리자드 바로 돌아가려면 FOA 단축바를 끄고 /reload
function M:QuietBlizzEvents()
	if self.quieted or not self.on or InCombatLockdown() then return end
	self.quieted = true
	local function quiet(f, keep)
		if not (f and f.UnregisterAllEvents) then return end
		pcall(f.UnregisterAllEvents, f)
		for _, e in ipairs(keep or {}) do pcall(f.RegisterEvent, f, e) end
	end
	quiet(_G.ActionBarActionEventsFrame)
	quiet(_G.ActionBarButtonEventsFrame, { "ACTIONBAR_SLOT_CHANGED" })
	quiet(_G.ActionBarController, { "SETTINGS_LOADED", "UPDATE_EXTRA_ACTIONBAR" })
end

function M:HideAllBlizz()
	for _, d in ipairs(BARS) do
		-- 이름 후보 중 처음 있는 것 하나만 (MainActionBar 가 있으면 MainMenuBar 는 다른 틀일 수 있다)
		local f
		for _, n in ipairs(d.blizz) do f = f or _G[n] end
		if f and d.header then
			if blizzHidden[f] then
				if f:GetParent() ~= Ink.hidden then ToHidden(f) end
			else
				HideBlizz(f)
			end
		end
	end
	for _, d in ipairs(EXTRA) do
		local f = _G[d.blizz]
		if f and not blizzHidden[f] then
			HideBlizz(f)
		elseif f and f:GetParent() ~= Ink.hidden then
			ToHidden(f)
		end
	end
	if InCombatLockdown() then self.pendingHide = true else self:QuietBlizzEvents() end
end

function M:FirstImport()
	if Ink.cdb.barsImported then return end
	if InCombatLockdown() then self.pendingImport = true return end
	-- 새 캐릭터 첫 접속(시작 영상 · 로딩)에는 블리자드 바가 아직 안 보여서 "전부 꺼짐"으로 읽힌다.
	-- 화면이 보이고 1번 바 버튼이 잡힐 때까지 기다렸다가 읽고, 끝내 못 읽으면 기본 배치로.
	self.importTries = (self.importTries or 0) + 1
	local ok, imported = pcall(self.ImportBlizzard, self)
	if not ok then imported = {} end
	local mainOK = imported.bar1 and imported.bar1.on
	if (not UIParent:IsVisible() or not mainOK) and self.importTries < 20 then
		C_Timer.After(3, function() M:FirstImport() end)
		return
	end
	if not mainOK then imported = {} end
	if imported.bar1 then imported.bar1.on = true end -- 1번 바는 절대 끄지 않는다
	for key, r in pairs(imported) do
		local s = Settings(key)
		for _, k in ipairs({ "on", "num", "per", "size", "gap" }) do if r[k] ~= nil then s[k] = r[k] end end
		if r.size then s.sized = true end
	end
	Ink.cdb.barsImported = true
	self:HideAllBlizz()
	self:LayoutAll()
	-- 이어받은 위치를 저장 위치로 (이미 FOA 위치가 있으면 그대로)
	for _, d in ipairs(self.list) do
		local r = imported[d.key]
		if r and r.x and not Ink:GetPos(d.key) then
			d.header:ClearAllPoints()
			d.header:SetPoint("TOPLEFT", Ink.root, "TOPLEFT", r.x, -r.y)
			Ink:SavePos(d.key)
		end
		Ink:ApplyPos(d.key)
	end
	self:UpdateBindings()
	self:SyncBlizzToggles()
	print("|cffFFF468FOA|r 행동단축바를 FOA 바로 바꿨어요 · 지금 블리자드 배치를 그대로 가져왔어요")
	print("      |cff8A9099바마다 조절: /foa → 편집 모드|r")
end

function M:PostLayout()
	if self.on then self:LayoutAll() end
end
