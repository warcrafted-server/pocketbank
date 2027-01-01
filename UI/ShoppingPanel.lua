local _, PB = ...

PB.UI = PB.UI or {}
local Panel = {}
PB.UI.ShoppingPanel = Panel

local frame, rows = nil, {}

local function safe(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function enabled()
    local settings = type(PocketBankDB) == "table" and PocketBankDB.settings
    return not (type(settings) == "table" and settings.shoppingPanel == false)
end

local function charName(key)
    if not PB.DB or type(PB.DB.GetCharByKey) ~= "function" then return key or "" end
    local ok, char = pcall(PB.DB.GetCharByKey, key)
    if ok and type(char) == "table" then
        local name = char.fullName or char.name or key
        local color = char.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[char.class]
        if color and color.colorStr then return "|c" .. color.colorStr .. name .. "|r" end
        return name
    end
    return key or ""
end

local function tooltip(owner, label)
    owner:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(label, 1, 1, 1)
        GameTooltip:AddLine(PB.L.ADDON_TOOLTIP, 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function create()
    local ok, f = pcall(CreateFrame, "Frame", "PocketBankShoppingPanel", UIParent, "BasicFrameTemplateWithInset")
    if not ok or not f then f = CreateFrame("Frame", "PocketBankShoppingPanel", UIParent, "BasicFrameTemplate") end
    frame = f
    frame:SetSize(320, 320)
    frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) safe(self.StartMoving, self) end)
    frame:SetScript("OnDragStop", function(self)
        safe(self.StopMovingOrSizing, self)
        if type(PocketBankDB) == "table" then
            local point, _, relativePoint, x, y = self:GetPoint(1)
            PocketBankDB.settings = PocketBankDB.settings or {}
            PocketBankDB.settings.shoppingPanelPosition = { point, relativePoint, x, y }
        end
    end)
    if not (type(frame.SetTitle) == "function" and pcall(frame.SetTitle, frame, PB.L.SHOPPING_TITLE))
        and frame.TitleText then
        frame.TitleText:SetText(PB.L.SHOPPING_TITLE)
    end
    local settings = type(PocketBankDB) == "table" and PocketBankDB.settings
    local pos = settings and settings.shoppingPanelPosition
    if type(pos) == "table" then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else frame:SetPoint("CENTER", UIParent, "CENTER", 280, 0) end
    frame.scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    frame.scroll:SetPoint("TOPLEFT", 12, -32); frame.scroll:SetPoint("BOTTOMRIGHT", -30, 12)
    frame.content = CreateFrame("Frame", nil, frame.scroll)
    frame.content:SetSize(278, 1); frame.scroll:SetScrollChild(frame.content)
    frame.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.empty:SetPoint("CENTER", 0, -8); frame.empty:SetWidth(270)
    frame.empty:SetText(PB.L.SHOPPING_NOTHING)
end

local function row(index)
    local b = CreateFrame("Frame", nil, frame.content)
    b:SetSize(276, 36)
    b:EnableMouse(true)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(28, 28); b.icon:SetPoint("LEFT", 2, 0)
    b.action = CreateFrame("Button", nil, b, "UIPanelButtonTemplate")
    b.action:SetSize(100, 22); b.action:SetPoint("RIGHT", -2, 0)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("TOPLEFT", 36, -4); b.label:SetPoint("TOPRIGHT", -108, -4); b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b.detail = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.detail:SetPoint("TOPLEFT", 36, -20); b.detail:SetPoint("TOPRIGHT", -108, -20); b.detail:SetJustifyH("LEFT")
    b.detail:SetWordWrap(false)
    rows[index] = b
    return b
end

function Panel:Refresh(mode)
    if not frame then return 0 end
    if not frame:IsShown() then return 0 end
    local list, y = {}, 0
    for _, line in ipairs(PB.Shopping.Lines()) do
        if mode == "mail" then
            local amount = PB.ShoppingGame.Sendable(line)
            if amount > 0 then list[#list + 1] = { line = line, amount = amount, mail = true } end
        elseif line.source == "ah" and (line.missing or 0) > 0 then list[#list + 1] = { line = line, amount = line.missing } end
    end
    local preparedRecipients = {}
    for index, data in ipairs(list) do
        local b = rows[index] or row(index)
        local item = PB.Catalog.Item(data.line.id)
        local icon
        if C_Item and C_Item.GetItemIconByID then local ok, value = pcall(C_Item.GetItemIconByID, data.line.id); if ok then icon = value end end
        b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local count = data.mail and string.format(PB.L.SHOPPING_SEND_COUNT, data.amount)
            or string.format(PB.L.SHOPPING_MISSING_COUNT, data.amount)
        if not data.mail and (data.line.bought or 0) > 0 then count = count .. " · " .. string.format(PB.L.SHOPPING_BOUGHT, data.line.bought) end
        b.label:SetText(item and item.name or tostring(data.line.id))
        b.detail:SetText(count .. " · " .. charName(data.line.forKey))
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, -y)
        if data.mail then
            if not preparedRecipients[data.line.forKey] then
                preparedRecipients[data.line.forKey] = true
                b.action:SetText(PB.L.SHOPPING_PREPARE)
                b.action:SetScript("OnClick", function() PB.ShoppingGame.PrepareMail(data.line.forKey) end)
                b.action:Show()
            else b.action:Hide() end
        else
            b.action:SetText(PB.L.SHOPPING_FIND)
            b.action:SetScript("OnClick", function() PB.ShoppingGame.SearchAuction(data.line.id) end)
            b.action:Show()
        end
        tooltip(b, item and item.name or tostring(data.line.id))
        tooltip(b.action, data.mail and PB.L.SHOPPING_PREPARE or PB.L.SHOPPING_FIND)
        b:Show(); y = y + 36
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    frame.empty:SetShown(#list == 0)
    frame.content:SetHeight(math.max(1, y))
    return #list
end

function Panel:Event(event)
    if event == "AUCTION_HOUSE_SHOW" or event == "MAIL_SHOW" then
        local mode = event == "MAIL_SHOW" and "mail" or "auction"
        if not enabled() then return end
        if not frame then create() end
        frame.mode = mode; frame:Show()
        if self:Refresh(mode) == 0 then frame:Hide() end
    elseif event == "AUCTION_HOUSE_CLOSED" or event == "MAIL_CLOSED" then
        if frame then frame:Hide() end
    elseif frame and frame:IsShown() then self:Refresh(frame.mode) end
end

function Panel:Hide()
    if frame then frame:Hide() end
end

PB.RegisterCallback("SHOPPING_CHANGED", function() if frame and frame:IsShown() then Panel:Refresh(frame.mode) end end)
local events = CreateFrame("Frame")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:SetScript("OnEvent", function() if frame and frame:IsShown() then Panel:Refresh(frame.mode) end end)
