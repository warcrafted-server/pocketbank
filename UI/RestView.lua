local _, PB = ...

PB.UI = PB.UI or {}

-- List of every character with its rested experience, inside the main window.
local RestView = {}
PB.UI.RestView = RestView

local ROW_HEIGHT = 42
local LEFT, TOP, RIGHT, BOTTOM = 34, -66, -34, 16
local WIDTH = 412
local BAR_WIDTH = WIDTH - 60
local BLUE, FULL = { 0, 0.39, 0.88 }, { 0.1, 0.55, 1 }

local L = PB.L
local area, scroll, content
local rows = {}

local function className(char)
    local name = char.fullName or char.name or char.guid
    local color = RAID_CLASS_COLORS and char.class and RAID_CLASS_COLORS[char.class]
    return color and color.colorStr and "|c" .. color.colorStr .. name .. "|r" or name
end
RestView.Name = className

local function onEnter(self)
    local rest, char = self.entry.rest, self.entry.char
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(className(char), 1, 1, 1)
    if rest and not rest.top then
        GameTooltip:AddLine(string.format(L.REST_TIP_LEVEL, char.level or 0, math.floor(rest.xp * 100)), 1, 1, 1)
        GameTooltip:AddLine(string.format(L.REST_TIP_RESTED, PB.Rest.Percent(rest)), 1, 1, 1)
        if rest.full > 0 then
            GameTooltip:AddLine(rest.inn and L.REST_TIP_INN or L.REST_TIP_OUT, 1, 0.82, 0, true)
        end
    end
    if char.lastSeen then
        GameTooltip:AddLine(string.format(L.REST_TIP_SEEN, date(L.DATE_FORMAT, char.lastSeen)), 0.7, 0.7, 0.7)
    end
    GameTooltip:AddLine(L.REST_TIP_CLICK, 0.1, 1, 0.1)
    GameTooltip:Show()
end

local function createRow(index)
    local row = CreateFrame("Button", nil, content)
    row:SetSize(WIDTH, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)

    local shade = row:CreateTexture(nil, "BACKGROUND")
    shade:SetPoint("TOPLEFT", 0, -1)
    shade:SetPoint("BOTTOMRIGHT", 0, 1)
    shade:SetColorTexture(0, 0, 0, index % 2 == 1 and 0.35 or 0.2)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(shade)
    hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hover:SetBlendMode("ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("LEFT", 6, 0)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", 48, -5)
    row.level = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.level:SetPoint("TOPRIGHT", -12, -6)
    row.note = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.note:SetPoint("BOTTOMLEFT", 48, 7)

    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetSize(BAR_WIDTH, 13)
    bar:SetPoint("BOTTOMLEFT", 48, 5)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, PB.Rest.CAP)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.6)
    local border = bar:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder")
    border:SetPoint("TOPLEFT", -5, 9)
    border:SetPoint("BOTTOMRIGHT", 5, -9)
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.text:SetPoint("CENTER")
    row.bar = bar

    row:SetScript("OnEnter", onEnter)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self) PB.UI.BankWindow:ShowView(self.entry.key, "bags") end)
    return row
end

local function fillRow(row, entry)
    local char, rest = entry.char, entry.rest
    row.entry = entry
    if not (char.class and PB.UI.ItemButton.SetAtlas(row.icon, "classicon-" .. string.lower(char.class))) then
        row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
    row.name:SetText(className(char))
    local outside = rest and not rest.top and not rest.inn and rest.full > 0
    row.level:SetText((outside and "|cffff8040" .. L.REST_OUT .. "|r   " or "") .. string.format(L.REST_LEVEL, char.level or 0))
    local known = rest and not rest.top
    row.bar:SetShown(known and true or false)
    row.note:SetText(known and "" or rest and L.REST_TOP or L.REST_NO_DATA)
    if not known then return end
    local full = rest.full <= 0
    local color = full and FULL or BLUE
    row.bar:SetValue(rest.rested)
    row.bar:SetStatusBarColor(color[1], color[2], color[3])
    row.bar.text:SetText(string.format(full and L.REST_FULL or L.REST_FILLING, PB.Rest.Percent(rest),
        PB.MailScan.TimeLeft(time() + rest.full)))
end

local function create(parent)
    area = CreateFrame("Frame", nil, parent)
    area:SetPoint("TOPLEFT", LEFT, TOP)
    area:SetPoint("BOTTOMRIGHT", RIGHT, BOTTOM)
    scroll = CreateFrame("ScrollFrame", nil, area)
    scroll:SetAllPoints()
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH, 1)
    scroll:SetScrollChild(content)
    local ok, bar = pcall(CreateFrame, "EventFrame", nil, area, "MinimalScrollBar")
    if ok and bar and ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
        bar:SetPoint("TOPLEFT", area, "TOPRIGHT", 6, -2)
        bar:SetPoint("BOTTOMLEFT", area, "BOTTOMRIGHT", 6, 2)
        pcall(ScrollUtil.InitScrollFrameWithScrollBar, scroll, bar)
        area.scrollBar = bar
    end
end

function RestView:Show(parent)
    if not area then create(parent) end
    local list = PB.Rest.List()
    for index, entry in ipairs(list) do
        rows[index] = rows[index] or createRow(index)
        fillRow(rows[index], entry)
        rows[index]:Show()
    end
    for index = #list + 1, #rows do rows[index]:Hide() end
    content:SetHeight(#list * ROW_HEIGHT)
    if area.scrollBar then area.scrollBar:SetShown(#list * ROW_HEIGHT > parent:GetHeight() + TOP - BOTTOM) end
    area:Show()
end

function RestView:Hide()
    if area then area:Hide() end
end
