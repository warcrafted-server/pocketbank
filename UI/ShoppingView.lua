local _, PB = ...

PB.UI = PB.UI or {}

-- Account-wide shopping list, shown inside the main window.
local ShoppingView = {}
PB.UI.ShoppingView = ShoppingView

local L = PB.L
ShoppingView.WIDTH, ShoppingView.HEIGHT = 700, 600
-- The area starts under the title and portrait; the search box sits beside the portrait.
local LEFT, TOP, RIGHT, BOTTOM = 8, -62, -8, 8
local WIDTH, AREA_HEIGHT = 684, 530
local LIST_WIDTH = WIDTH - 32
local SIDE_WIDTH = 168
local PANE_WIDTH = WIDTH - SIDE_WIDTH - 4
local RESULT_WIDTH = PANE_WIDTH - 32
local CARD_TOP = 204
local RESULT_HEIGHT, MATERIAL_HEIGHT = 40, 28
local ROW_HEIGHTS = { entry = 44, material = 40, group = 40, total = 44 }
-- Distance from the right edge of a row to the middle of each "where to buy" column.
local COLUMN = { ah = 180, vendor = 110, craft = 40 }
local RESULTS = 40
local SHORTCUTS = { 1, 5, 10, 20 }
local PROFESSIONS = { 164, 165, 197, 202, 171, 333, 185, 129 }
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local MONEY_WIDTH = 150
local ICON_BORDER = "Interface\\Common\\WhiteIconFrame"
local ROW_GLOW = "Interface\\QuestFrame\\UI-QuestTitleHighlight"
local COLUMN_ART = "Interface\\FriendsFrame\\WhoFrame-ColumnTabs"

local ui = { results = {}, materials = {}, rows = {}, chips = {}, tabs = {} }
ShoppingView.rows = ui.rows

local selection, recipientKey, filter
local tab = "product"

local function safeIcon(itemID)
    local icon
    if itemID and C_Item and C_Item.GetItemIconByID then
        local ok, value = pcall(C_Item.GetItemIconByID, itemID)
        if ok then icon = value end
    end
    return icon or QUESTION
end

local function quality(itemID)
    if itemID and C_Item and C_Item.GetItemQualityByID then
        local ok, value = pcall(C_Item.GetItemQualityByID, itemID)
        if ok then return value end
    end
end

local function qualityColor(itemID)
    local value = quality(itemID)
    return value and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[value]
end

local function paintName(text, name, itemID)
    text:SetText(name)
    local color = qualityColor(itemID)
    if color then text:SetTextColor(color.r, color.g, color.b) else text:SetTextColor(1, 1, 1) end
end

local function itemName(id)
    local item = PB.Catalog.Item(id)
    return item and item.name or tostring(id)
end

local function entryData(entry)
    local data = entry.kind == "recipe" and PB.Catalog.Recipe(entry.ref) or PB.Catalog.Item(entry.ref)
    return data, data and data.name or tostring(entry.ref)
end

-- Item behind an entry or a search result: the product of a recipe, or the item itself.
local function productID(kind, id)
    if kind ~= "recipe" then return id end
    local recipe = PB.Catalog.Recipe(id)
    return recipe and recipe.product > 0 and recipe.product or nil
end

local function chars()
    return PB.DB and PB.DB.ListChars and PB.DB.ListChars() or {}
end

local function currentKey()
    return PB.DB and PB.DB.GetCharKey and PB.DB.GetCharKey()
end

local function charName(key)
    for _, saved in ipairs(chars()) do
        if saved.key == key then return PB.UI.RestView.Name(saved.char) end
    end
    return key or ""
end

-- Units of an item in the banks, bags and mailboxes of the whole account.
local function owned(itemID)
    local total = 0
    if not itemID then return total end
    for _, saved in ipairs(chars()) do
        for _, field in ipairs({ "bank", "bags", "mail" }) do
            local container = saved.char[field]
            for _, page in ipairs(type(container) == "table" and container.tabs or {}) do
                for _, item in pairs(type(page.items) == "table" and page.items or {}) do
                    if item.id == itemID then total = total + (item.count or 1) end
                end
            end
        end
    end
    return total
end

local function addonLine()
    GameTooltip:AddLine(L.ADDON_TOOLTIP, 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function hideTooltip()
    if GameTooltip then GameTooltip:Hide() end
end

-- Menu of saved characters; clients without menus cycle through them instead.
local function chooseChar(owner, selected, apply)
    local list = chars()
    if #list == 0 then return end
    if MenuUtil and MenuUtil.CreateContextMenu then
        local ok = pcall(MenuUtil.CreateContextMenu, owner, function(_, root)
            for _, saved in ipairs(list) do
                root:CreateRadio(PB.UI.RestView.Name(saved.char),
                    function(key) return key == selected end,
                    function(key) apply(key) end, saved.key)
            end
        end)
        if ok then return end
    end
    local index = 0
    for i, saved in ipairs(list) do if saved.key == selected then index = i end end
    apply(list[index % #list + 1].key)
end

---------------------------------------------------------------------------
-- Widgets

local function text(parent, font, justify)
    local t = parent:CreateFontString(nil, "OVERLAY", font)
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

-- The client's own art when it has it; a flat tint otherwise.
local function atlas(texture, name, r, g, b, a)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) then
        texture:SetAtlas(name)
    else
        texture:SetColorTexture(r, g, b, a)
    end
end

local function template(kind, parent, name)
    local ok, frame = pcall(CreateFrame, kind, nil, parent, name)
    if ok and frame then return frame, true end
    return CreateFrame(kind, nil, parent), false
end

-- A sunken panel with the auction house's own background.
local function inset(parent, art)
    local frame = template("Frame", parent, "InsetFrameTemplate")
    if art then
        local back = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        back:SetPoint("TOPLEFT", 3, -3)
        back:SetPoint("BOTTOMRIGHT", -3, 3)
        atlas(back, art, 0, 0, 0, 0.35)
    end
    return frame
end

local function rowStripe(row, index)
    local stripe = row:CreateTexture(nil, "BACKGROUND")
    stripe:SetAllPoints()
    atlas(stripe, "auctionhouse-rowstripe-1", 1, 1, 1, 0.05)
    stripe:SetShown(index % 2 == 0)
    return stripe
end

local function itemIcon(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon.border = parent:CreateTexture(nil, "OVERLAY")
    icon.border:SetTexture(ICON_BORDER)
    icon.border:SetAllPoints(icon)
    return icon
end

local function setIcon(icon, itemID)
    icon:SetTexture(safeIcon(itemID))
    local color = qualityColor(itemID)
    if color then
        icon.border:SetVertexColor(color.r, color.g, color.b)
    else
        icon.border:SetVertexColor(0.45, 0.45, 0.45)
    end
end

local function rowGlow(row)
    local glow = row:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    atlas(glow, "auctionhouse-ui-row-highlight", 1, 1, 1, 0.08)
    glow:SetBlendMode("ADD")
    return glow
end

local function button(parent, width, height, label, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, height)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

-- Keeps a native button pressed in while it is the chosen one.
local function light(b, on)
    b.selected = on and true or false
    if on then b:LockHighlight() else b:UnlockHighlight() end
end

-- Category button of the auction house.
local function category(parent, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SIDE_WIDTH - 12, 22)
    local back = b:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    atlas(back, "auctionhouse-nav-button", 0.2, 0.14, 0.08, 0.9)
    b.chosen = b:CreateTexture(nil, "BORDER")
    b.chosen:SetAllPoints()
    atlas(b.chosen, "auctionhouse-nav-button-select", 0.75, 0.55, 0.1, 0.35)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    atlas(hover, "auctionhouse-nav-button-highlight", 1, 1, 1, 0.1)
    b.label = text(b, "GameFontNormalSmall")
    b.label:SetPoint("LEFT", 10, 0)
    b.label:SetPoint("RIGHT", -6, 0)
    b.label:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function chooseCategory(b, on)
    b.selected = on and true or false
    b.chosen:SetShown(b.selected)
    b.label:SetFontObject(on and "GameFontHighlightSmall" or "GameFontNormalSmall")
end

-- Column header of the who and auction lists.
local function header(parent, x, width, label)
    local h = CreateFrame("Frame", nil, parent)
    h:SetSize(width, 20)
    h:SetPoint("TOPLEFT", x, 0)
    local left = h:CreateTexture(nil, "BACKGROUND")
    left:SetTexture(COLUMN_ART)
    left:SetTexCoord(0, 0.078125, 0, 0.75)
    left:SetSize(5, 20)
    left:SetPoint("LEFT")
    local right = h:CreateTexture(nil, "BACKGROUND")
    right:SetTexture(COLUMN_ART)
    right:SetTexCoord(0.90625, 0.96875, 0, 0.75)
    right:SetSize(4, 20)
    right:SetPoint("RIGHT")
    local middle = h:CreateTexture(nil, "BACKGROUND")
    middle:SetTexture(COLUMN_ART)
    middle:SetTexCoord(0.078125, 0.90625, 0, 0.75)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    h.label = text(h, "GameFontHighlightSmall", "CENTER")
    h.label:SetPoint("CENTER")
    h.label:SetText(label)
    return h
end

local function panelTab(parent, onClick)
    local b, native = template("Button", parent, "PanelTopTabButtonTemplate")
    if not native then
        b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetSize(160, 24)
    end
    b.native = native
    b:SetScript("OnClick", onClick)
    return b
end

local function setTab(b, label, on)
    b.selected = on and true or false
    b:SetText(label)
    if b.native and PanelTemplates_TabResize then
        pcall(PanelTemplates_TabResize, b, 0)
        pcall(on and PanelTemplates_SelectTab or PanelTemplates_DeselectTab, b)
    else
        light(b, on)
    end
end

-- "For <character>": the client's dropdown, or a button that opens the same menu.
local function recipientControl(parent, apply)
    local d, native = template("DropdownButton", parent, "WowStyle1DropdownTemplate")
    if native and type(d.SetupMenu) == "function" then
        d:SetSize(190, 25)
        pcall(d.SetupMenu, d, function(_, root)
            for _, saved in ipairs(chars()) do
                root:CreateRadio(PB.UI.RestView.Name(saved.char),
                    function(key) return key == (recipientKey or currentKey()) end,
                    function(key) apply(key) end, saved.key)
            end
        end)
        d.show = function(label) if d.OverrideText then d:OverrideText(label) end end
        return d
    end
    d = button(parent, 190, 24, "", function(self) chooseChar(self, recipientKey or currentKey(), apply) end)
    d.show = function(label) d:SetText(label) end
    return d
end

local function numberBox(parent, width, onChanged)
    local box, native = template("EditBox", parent, "LargeInputBoxTemplate")
    if not native then box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate") end
    box:SetSize(width, native and 30 or 24)
    box:SetFontObject("GameFontHighlight")
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(4)
    box:SetJustifyH("CENTER")
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    if onChanged then box:SetScript("OnTextChanged", onChanged) end
    return box
end

local function scrollArea(parent, width)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)
    local ok, bar = pcall(CreateFrame, "EventFrame", nil, parent, "MinimalScrollBar")
    if ok and bar and ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
        bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, -2)
        bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 2)
        pcall(ScrollUtil.InitScrollFrameWithScrollBar, scroll, bar)
        scroll.bar = bar
    end
    return scroll, content
end

local function scrollTo(scroll, content, height, visible)
    content:SetHeight(math.max(1, height))
    if scroll.bar then scroll.bar:SetShown(scroll:IsShown() and height > visible) end
end

---------------------------------------------------------------------------
-- Search and add

local function quantity()
    return math.max(1, math.floor(tonumber(ui.quantity:GetText()) or 1))
end

local function searchText()
    return (string.gsub(ui.search:GetText() or "", "^%s*(.-)%s*$", "%1"))
end

local function asked()
    return searchText() ~= "" or filter ~= nil
end

local function searching()
    return asked() or (ui.search.HasFocus and ui.search:HasFocus()) and true or false
end

local function materialRow(index)
    local row = CreateFrame("Frame", nil, ui.materialList)
    row:SetSize(PANE_WIDTH - 40, MATERIAL_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * MATERIAL_HEIGHT)
    row.icon = itemIcon(row, 24)
    row.icon:SetPoint("LEFT", 4, 0)
    row.name = text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", 36, 0)
    row.name:SetWidth(PANE_WIDTH - 220)
    row.amount = text(row, "GameFontHighlightSmall", "RIGHT")
    row.amount:SetPoint("RIGHT", -6, 0)
    ui.materials[index] = row
    return row
end

local function refreshCard()
    ui.card:SetShown(selection ~= nil and searching())
    ui.add:SetEnabled(selection ~= nil)
    if not selection then return end
    local product = productID(selection.kind, selection.id)
    setIcon(ui.cardIcon, product)
    paintName(ui.cardName, selection.name, product)
    ui.recipient.show(string.format(L.SHOPPING_RECIPIENT, charName(recipientKey or currentKey())))
    local amount = quantity()
    for _, b in ipairs(ui.shortcuts) do light(b, b.amount == amount) end
    local recipe = selection.kind == "recipe" and PB.Catalog.Recipe(selection.id)
    local reagents = recipe and recipe.reagents or {}
    ui.need:SetText(recipe and L.SHOPPING_NEED or L.SHOPPING_AS_IS)
    local crafts = recipe and math.ceil(amount / recipe.yield) or 0
    for i, reagent in ipairs(reagents) do
        local row = ui.materials[i] or materialRow(i)
        setIcon(row.icon, reagent.id)
        paintName(row.name, itemName(reagent.id), reagent.id)
        row.amount:SetText(string.format(L.SHOPPING_NEED_COUNT, reagent.count * crafts, owned(reagent.id)))
        row:Show()
    end
    for i = #reagents + 1, #ui.materials do ui.materials[i]:Hide() end
    scrollTo(ui.materialScroll, ui.materialList, #reagents * MATERIAL_HEIGHT, 178)
end

local function markResults()
    for _, b in ipairs(ui.results) do
        local chosen = selection and b.result and b.result.kind == selection.kind and b.result.id == selection.id
        b.chosen:SetShown(chosen and true or false)
    end
end

local function choose(result)
    if not result then return end
    selection = result
    ui.search:ClearFocus()
    ui.quantity:SetText("1")
    ShoppingView:Refresh()
end

local function resultDetail(result)
    if result.kind == "item" then
        local used = PB.Catalog.UsedIn(result.id)
        if used == 1 then return L.SHOPPING_USED_IN_ONE end
        return used > 0 and string.format(L.SHOPPING_USED_IN, used) or L.SHOPPING_ITEM
    end
    local names = {}
    for _, reagent in ipairs(PB.Catalog.Recipe(result.id).reagents) do names[#names + 1] = itemName(reagent.id) end
    return (result.profession or "") .. " · " .. table.concat(names, ", ")
end

local function createResult(index)
    local b = CreateFrame("Button", nil, ui.resultList)
    b:SetSize(RESULT_WIDTH, RESULT_HEIGHT)
    b:SetPoint("TOPLEFT", 0, -(index - 1) * RESULT_HEIGHT)
    rowStripe(b, index)
    b.chosen = b:CreateTexture(nil, "BORDER")
    b.chosen:SetAllPoints()
    b.chosen:SetTexture(ROW_GLOW)
    b.chosen:SetBlendMode("ADD")
    rowGlow(b)
    b.icon = itemIcon(b, 32)
    b.icon:SetPoint("LEFT", 4, 0)
    b.have = text(b, "GameFontDisableSmall", "RIGHT")
    b.have:SetPoint("RIGHT", -8, 0)
    b.name = text(b, "GameFontNormal")
    b.name:SetPoint("TOPLEFT", 44, -6)
    b.name:SetWidth(RESULT_WIDTH - 130)
    b.detail = text(b, "GameFontDisableSmall")
    b.detail:SetPoint("BOTTOMLEFT", 44, 6)
    b.detail:SetWidth(RESULT_WIDTH - 130)
    b:SetScript("OnClick", function(self) choose(self.result) end)
    ui.results[index] = b
    return b
end

local function refreshResults()
    local found, total = {}, 0
    if asked() then found, total = PB.Catalog.Search(searchText(), RESULTS, filter) end
    local kept = false
    for _, result in ipairs(found) do
        if selection and result.kind == selection.kind and result.id == selection.id then kept = true end
    end
    if not kept then selection = nil end
    for i, result in ipairs(found) do
        local b = ui.results[i] or createResult(i)
        local product = productID(result.kind, result.id)
        b.result = result
        setIcon(b.icon, product)
        paintName(b.name, result.name, product)
        b.detail:SetText(resultDetail(result))
        b.have:SetText(product and string.format(L.SHOPPING_HAVE, owned(product)) or "")
        b:Show()
    end
    for i = #found + 1, #ui.results do
        ui.results[i].result = false
        ui.results[i]:Hide()
    end
    local height = #found * RESULT_HEIGHT
    local more = total > #found
    ui.more:SetShown(more)
    if more then
        ui.more:SetText(string.format(L.SHOPPING_MORE, total - #found))
        ui.more:ClearAllPoints()
        ui.more:SetPoint("TOP", ui.resultList, "TOP", 0, -height - 4)
        height = height + 20
    end
    -- The card of the chosen product takes the lower part of the window.
    local bottom = selection and AREA_HEIGHT - CARD_TOP + 4 or 0
    ui.resultPane:ClearAllPoints()
    ui.resultPane:SetPoint("TOPLEFT", SIDE_WIDTH + 4, -2)
    ui.resultPane:SetPoint("BOTTOMRIGHT", 0, bottom)
    local visible = AREA_HEIGHT - 2 - bottom - 10
    ui.resultScroll:SetHeight(visible)
    scrollTo(ui.resultScroll, ui.resultList, height, visible)
    ui.noResults:SetText(asked() and L.SHOPPING_NO_RESULTS or L.SHOPPING_HINT)
    ui.noResults:SetShown(searching() and #found == 0)
    markResults()
end

local function clearSearch()
    selection, filter = nil, nil
    ui.search:SetText("")
    ui.search:ClearFocus()
    ShoppingView:Refresh()
end

local function addSelected()
    if not selection then return end
    local kind, id, amount = selection.kind, selection.id, quantity()
    selection, filter, tab = nil, nil, "product"
    ui.search:SetText("")
    ui.search:ClearFocus()
    PB.Shopping.Add(kind, id, amount, recipientKey or currentKey())
    ShoppingView:Refresh()
end

---------------------------------------------------------------------------
-- The list

local function lineTooltip(line)
    for _, source in ipairs(line.sources) do
        GameTooltip:AddLine(string.format(L.SHOPPING_SOURCE, source.count, source.name), 1, 1, 1, true)
    end
    for _, other in ipairs(line.elsewhere) do
        GameTooltip:AddLine(string.format(L.SHOPPING_ELSEWHERE, other.count, charName(other.key)), 0.8, 0.8, 0.8, true)
    end
end

local function onRowEnter(self)
    local data = self.data
    if not data or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if data.type == "entry" then
        local _, name = entryData(data.entry)
        GameTooltip:SetText(name, 1, 1, 1)
        if data.entry.kind == "recipe" then
            local known = {}
            for _, saved in ipairs(chars()) do
                if saved.char.recipes and saved.char.recipes[data.entry.ref] then
                    known[#known + 1] = PB.UI.RestView.Name(saved.char)
                end
            end
            GameTooltip:AddLine(#known > 0 and string.format(L.SHOPPING_RECIPE_KNOWN, table.concat(known, ", "))
                or L.SHOPPING_RECIPE_UNKNOWN, 1, 0.82, 0, true)
        end
    else
        GameTooltip:SetText(itemName(data.itemID), 1, 1, 1)
        if data.line then lineTooltip(data.line) end
    end
    addonLine()
end

local function selectorClick(self)
    local data = self.row.data
    local source = self.source
    if source == "craft" then
        PB.Shopping.SetPart(data.entry.id, data.itemID, data.recipe)
        return
    end
    -- Both changes repaint the list, so the row data is read before the first one.
    local entry, itemID = data.entry, data.itemID
    PB.Shopping.SetSource(itemID, source)
    if entry and entry.parts[itemID] then PB.Shopping.SetPart(entry.id, itemID, nil) end
end

local function createRow(index)
    local row = CreateFrame("Button", nil, ui.list)
    row.stripe = rowStripe(row, index)
    -- Band behind each product, as the category headers of the client.
    row.band = row:CreateTexture(nil, "BORDER")
    row.band:SetPoint("TOPLEFT", 0, -2)
    row.band:SetPoint("BOTTOMRIGHT", 0, 2)
    atlas(row.band, "auctionhouse-ui-row-select", 1, 1, 1, 0.1)
    rowGlow(row)
    row.big = text(row, "GameFontNormalLarge", "CENTER")
    row.under = text(row, "GameFontDisableSmall", "CENTER")
    row.check = row:CreateTexture(nil, "ARTWORK")
    row.check:SetSize(18, 18)
    row.check:SetTexture(CHECK)
    row.icon = itemIcon(row, 30)
    row.name = text(row, "GameFontNormal")
    row.detail = text(row, "GameFontDisableSmall")

    row.remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
    row.remove:SetSize(26, 26)
    row.remove:SetPoint("RIGHT", -2, 0)
    row.remove:SetScript("OnClick", function() PB.Shopping.Remove(row.entry.id) end)
    row.remove:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.SHOPPING_REMOVE, 1, 1, 1)
        addonLine()
    end)
    row.remove:SetScript("OnLeave", hideTooltip)
    row.plus = button(row, 24, 22, "+", function() PB.Shopping.SetQty(row.entry.id, row.entry.qty + 1) end)
    row.plus:SetPoint("RIGHT", -34, 0)
    row.qty = numberBox(row, 42)
    row.qty:SetPoint("RIGHT", row.plus, "LEFT", -4, 0)
    -- The number is applied when the player leaves the box, not at every digit.
    row.qty:SetScript("OnEditFocusLost", function(self)
        if not row.entry then return end
        local value = tonumber(self:GetText())
        if not value or not PB.Shopping.SetQty(row.entry.id, value) then self:SetText(tostring(row.entry.qty)) end
    end)
    row.minus = button(row, 24, 22, "-", function() PB.Shopping.SetQty(row.entry.id, row.entry.qty - 1) end)
    row.minus:SetPoint("RIGHT", row.qty, "LEFT", -8, 0)

    row.recipient = CreateFrame("Button", nil, row)
    row.recipient:SetSize(260, 16)
    row.recipient:SetPoint("BOTTOMLEFT", 48, 6)
    row.recipient.label = text(row.recipient, "GameFontHighlightSmall")
    row.recipient.label:SetPoint("LEFT")
    row.recipient:SetScript("OnClick", function(self)
        local entry = row.entry
        chooseChar(self, entry.forKey, function(key) PB.Shopping.SetFor(entry.id, key) end)
    end)

    row.choices = {}
    for _, source in ipairs({ "ah", "vendor", "craft" }) do
        local b = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        b:SetSize(26, 26)
        b:SetPoint("CENTER", row, "RIGHT", -COLUMN[source], 0)
        -- The whole column cell answers, not only the small circle.
        b:SetHitRectInsets(-24, -24, -9, -9)
        b.row, b.source = row, source
        b:SetScript("OnClick", function(self)
            self:SetChecked(true)
            selectorClick(self)
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["SHOPPING_SOURCE_" .. string.upper(self.source)], 1, 1, 1)
            addonLine()
        end)
        b:SetScript("OnLeave", hideTooltip)
        row.choices[source] = b
    end
    row.find = button(row, 68, 22, L.SHOPPING_FIND, function()
        PB.ShoppingGame.SearchAuction(row.data.itemID)
    end)
    row.find:SetPoint("CENTER", row, "RIGHT", -COLUMN.craft, 0)

    row:SetScript("OnEnter", onRowEnter)
    row:SetScript("OnLeave", hideTooltip)
    ui.rows[index] = row
    return row
end

local function place(region, point, x, y)
    region:ClearAllPoints()
    region:SetPoint(point, x, y or 0)
end

local function choice(b, on)
    b.selected = on and true or false
    b:SetChecked(b.selected)
end

local function fillEntry(row, data)
    local entry = data.entry
    local product = productID(entry.kind, entry.ref)
    local _, name = entryData(entry)
    place(row.icon, "LEFT", 8)
    setIcon(row.icon, product)
    place(row.name, "TOPLEFT", 48, -7)
    row.name:SetWidth(LIST_WIDTH - 230)
    paintName(row.name, name, product)
    local status = PB.Shopping.EntryStatus(entry)
    local state = status == "done" and L.SHOPPING_DONE or status == "ready" and L.SHOPPING_READY or nil
    if status ~= "done" and (entry.made or 0) > 0 then state = string.format(L.SHOPPING_MADE, entry.made, entry.qty) end
    local label = string.format(L.SHOPPING_RECIPIENT, charName(entry.forKey))
    if state then label = label .. " · |cff40ff40" .. state .. "|r" end
    row.recipient.label:SetText(label .. " |TInterface\\ChatFrame\\ChatFrameExpandArrow:12|t")
    if not (row.qty.HasFocus and row.qty:HasFocus()) then row.qty:SetText(tostring(entry.qty)) end
    row.minus:SetEnabled(entry.qty > 1)
end

local function fillMaterial(row, data)
    local indent = (data.depth - 1) * 30
    local missing = data.amount - data.covered
    place(row.big, "LEFT", 0)
    row.big:SetWidth(56)
    place(row.under, "BOTTOMLEFT", 0, 4)
    row.under:SetWidth(56)
    place(row.check, "TOPLEFT", 19, -4)
    row.check:SetShown(missing <= 0)
    if missing > 0 then
        row.big:SetText(tostring(missing))
        row.big:SetTextColor(1, 0.55, 0.2)
        row.under:SetText("")
    else
        row.big:SetText("")
        row.under:SetText(string.format(L.SHOPPING_OF, data.covered, data.amount))
    end
    place(row.icon, "LEFT", indent + 64)
    setIcon(row.icon, data.itemID)
    local nameWidth = LIST_WIDTH - indent - 102 - 220
    place(row.name, "TOPLEFT", indent + 102, -6)
    row.name:SetWidth(nameWidth)
    paintName(row.name, itemName(data.itemID), data.itemID)
    place(row.detail, "BOTTOMLEFT", indent + 102, 6)
    row.detail:SetWidth(nameWidth)
    local chosen = data.type == "group" and "craft" or PB.Shopping.Source(data.itemID)
    local parts = {}
    if missing > 0 then parts[1] = string.format(L.SHOPPING_OF, data.covered, data.amount) end
    local line = data.line
    if line and line.bought > 0 then parts[#parts + 1] = string.format(L.SHOPPING_BOUGHT, line.bought) end
    if line and line.transit > 0 then parts[#parts + 1] = string.format(L.SHOPPING_TRANSIT, line.transit) end
    if data.parent then parts[#parts + 1] = string.format(L.SHOPPING_TO_CRAFT, itemName(data.parent)) end
    if chosen == "ah" and PB.Catalog.Sold(data.itemID) then parts[#parts + 1] = L.SHOPPING_SOLD end
    row.detail:SetText(table.concat(parts, " · "))
    for source, b in pairs(row.choices) do
        b:SetShown(source ~= "craft" or data.recipe ~= nil)
        choice(b, source == chosen)
    end
end

local function fillTotal(row, data)
    place(row.big, "LEFT", 0)
    row.big:SetWidth(56)
    row.big:SetText(tostring(data.amount))
    row.big:SetTextColor(1, 0.55, 0.2)
    place(row.icon, "LEFT", 64)
    setIcon(row.icon, data.itemID)
    place(row.name, "TOPLEFT", 102, -7)
    row.name:SetWidth(LIST_WIDTH - 102 - 220)
    paintName(row.name, itemName(data.itemID), data.itemID)
    place(row.detail, "BOTTOMLEFT", 102, 8)
    row.detail:SetWidth(LIST_WIDTH - 102 - 220)
    local targets = {}
    for _, target in ipairs(data.targets) do
        local name = target.key == currentKey() and L.SHOPPING_YOU or charName(target.key)
        targets[#targets + 1] = string.format(L.SHOPPING_TARGET, name, target.amount)
    end
    row.detail:SetText(table.concat(targets, " · "))
    local switch = tab == "vendor" or PB.Catalog.Sold(data.itemID)
    for source, b in pairs(row.choices) do
        b:SetShown(switch and source ~= "craft")
        choice(b, source == tab)
    end
    local frame = AuctionHouseFrame
    row.find:SetEnabled(frame ~= nil and frame:IsShown() and true or false)
end

local function fillRow(row, data, index)
    local kind = data.type
    row.data = data
    row.entry = kind == "entry" and data.entry or false
    local isEntry, isMaterial = kind == "entry", kind == "material" or kind == "group"
    row.band:SetShown(isEntry)
    row.stripe:SetShown(not isEntry and index % 2 == 0)
    row.remove:SetShown(isEntry)
    row.plus:SetShown(isEntry)
    row.minus:SetShown(isEntry)
    row.qty:SetShown(isEntry)
    row.recipient:SetShown(isEntry)
    row.big:SetShown(not isEntry)
    row.under:SetShown(isMaterial)
    row.check:SetShown(false)
    row.detail:SetShown(not isEntry)
    row.find:SetShown(kind == "total" and tab == "ah")
    for _, b in pairs(row.choices) do b:SetShown(false) end
    if isEntry then fillEntry(row, data) elseif isMaterial then fillMaterial(row, data) else fillTotal(row, data) end
end

-- Rows of one material: itself, plus its components when the player chose to craft it.
local function addMaterial(out, entry, pool, itemID, amount, depth, path, parent)
    local spellID = entry.parts[itemID]
    local recipe = spellID and PB.Catalog.Recipe(spellID)
    local key = tostring(entry.forKey) .. ":" .. itemID
    local stock = pool[key]
    local first = PB.Catalog.RecipesFor(itemID)[1]
    local data = { type = "material", entry = entry, itemID = itemID, amount = amount, depth = depth,
        parent = parent, recipe = first and not path[first.id] and first.id or nil }
    out[#out + 1] = data
    if recipe and not path[spellID] then
        data.type, data.recipe = "group", spellID
        data.covered = math.min(amount, owned(itemID))
        path[spellID] = true
        local crafts = math.ceil(amount / recipe.yield)
        for _, reagent in ipairs(recipe.reagents) do
            addMaterial(out, entry, pool, reagent.id, reagent.count * crafts, depth + 1, path, itemID)
        end
        path[spellID] = nil
        return
    end
    data.line = stock and stock.line
    -- What a line already has is shared between the products in list order.
    data.covered = stock and math.min(amount, stock.left) or 0
    if stock then stock.left = stock.left - data.covered end
end

local function productRows()
    local pool = {}
    for _, line in ipairs(PB.Shopping.Lines()) do
        pool[tostring(line.forKey) .. ":" .. line.id] = { line = line, left = line.need - line.missing }
    end
    local out = {}
    for _, entry in ipairs(PB.Shopping.List()) do
        out[#out + 1] = { type = "entry", entry = entry }
        if entry.kind == "item" then
            local remaining = entry.qty - (entry.made or 0)
            if remaining > 0 then addMaterial(out, entry, pool, entry.ref, remaining, 1, {}) end
        else
            local recipe = PB.Catalog.Recipe(entry.ref)
            local remaining = recipe and entry.qty - (entry.made or 0) or 0
            if remaining > 0 then
                local crafts = math.ceil(remaining / recipe.yield)
                for _, reagent in ipairs(recipe.reagents) do
                    addMaterial(out, entry, pool, reagent.id, reagent.count * crafts, 1, {})
                end
            end
        end
    end
    return out
end

-- Everything still to buy at one place, added up over products and characters.
local function totalRows(source)
    local out, byItem = {}, {}
    for _, line in ipairs(PB.Shopping.Lines()) do
        if line.source == source and line.missing > 0 then
            local data = byItem[line.id]
            if not data then
                data = { type = "total", itemID = line.id, amount = 0, targets = {}, line = line }
                byItem[line.id] = data
                out[#out + 1] = data
            end
            data.amount = data.amount + line.missing
            data.targets[#data.targets + 1] = { key = line.forKey, amount = line.missing }
        end
    end
    return out
end

local function things(count, units)
    return string.format(count == 1 and L.SHOPPING_ONE_THING or L.SHOPPING_THINGS, count, units)
end

local function refreshList()
    local products, auction, vendor = productRows(), totalRows("ah"), totalRows("vendor")
    setTab(ui.tabs.product, L.SHOPPING_TAB_PRODUCT, tab == "product")
    setTab(ui.tabs.ah, string.format(L.SHOPPING_TAB_AH, #auction), tab == "ah")
    setTab(ui.tabs.vendor, string.format(L.SHOPPING_TAB_VENDOR, #vendor), tab == "vendor")
    ui.craftHeader.label:SetText(tab == "product" and L.SHOPPING_SOURCE_CRAFT or "")
    local data = tab == "ah" and auction or tab == "vendor" and vendor or products
    if searching() then data = {} end
    local y = 0
    for index, item in ipairs(data) do
        local row = ui.rows[index] or createRow(index)
        local height = ROW_HEIGHTS[item.type]
        place(row, "TOPLEFT", 0, -y)
        row:SetSize(LIST_WIDTH, height)
        fillRow(row, item, index)
        row:Show()
        y = y + height
    end
    for index = #data + 1, #ui.rows do
        ui.rows[index].data, ui.rows[index].entry = false, false
        ui.rows[index]:Hide()
    end
    local summary = tab == "product" and #products > 0
    local bottom = 26
    ui.listPane:ClearAllPoints()
    ui.listPane:SetPoint("TOPLEFT", 0, -30)
    ui.listPane:SetPoint("BOTTOMRIGHT", 0, bottom)
    local visible = AREA_HEIGHT - 30 - bottom - 30
    ui.listScroll:SetHeight(visible)
    scrollTo(ui.listScroll, ui.list, y, visible)
    local empty = #PB.Shopping.List() == 0 and L.SHOPPING_EMPTY or tab == "ah" and L.SHOPPING_NO_AH
        or tab == "vendor" and L.SHOPPING_NO_VENDOR or ""
    ui.empty:SetText(empty)
    ui.empty:SetShown(not searching() and #data == 0)

    local units, crafted, craftedUnits, complete = 0, 0, 0, 0
    for _, total in ipairs(auction) do units = units + total.amount end
    for _, item in ipairs(products) do
        if item.type == "group" then
            crafted, craftedUnits = crafted + 1, craftedUnits + item.amount - item.covered
        elseif item.type == "material" and item.covered >= item.amount then
            complete = complete + 1
        end
    end
    local values = { things(#auction, units), things(crafted, craftedUnits), tostring(complete) }
    for i, line in ipairs(ui.summary) do
        line:SetText(line.title .. ": |cffffffff" .. values[i] .. "|r")
    end
    ui.summaryBar:SetShown(summary and not searching())
    ui.moneyBar:SetShown(not searching())
    ui.statusBar:SetShown(not searching())
    if GetMoney and GetCoinTextureString then ui.money:SetText(GetCoinTextureString(GetMoney() or 0)) end
end

---------------------------------------------------------------------------
-- Window

local function chip(label, value)
    local b = category(ui.side, label, function()
        -- "Todo" with nothing typed goes back to the list.
        if value == nil and searchText() == "" then clearSearch(); return end
        filter = value
        ShoppingView:Refresh()
    end)
    b:SetPoint("TOPLEFT", 6, -6 - #ui.chips * 24)
    b.value = value
    ui.chips[#ui.chips + 1] = b
end

local function createCard()
    local card = inset(ui.area, "auctionhouse-background-sell-left")
    card:SetPoint("TOPLEFT", SIDE_WIDTH + 4, -CARD_TOP)
    card:SetPoint("BOTTOMRIGHT", 0, 0)
    ui.card = card
    ui.cardIcon = itemIcon(card, 38)
    ui.cardIcon:SetPoint("TOPLEFT", 10, -10)
    ui.cardName = text(card, "GameFontNormalLarge")
    ui.cardName:SetPoint("LEFT", ui.cardIcon, "RIGHT", 10, 0)
    ui.cardName:SetWidth(PANE_WIDTH - 260)
    ui.recipient = recipientControl(card, function(key)
        recipientKey = key
        refreshCard()
    end)
    ui.recipient:SetPoint("TOPRIGHT", -10, -16)

    local label = text(card, "GameFontNormal")
    label:SetPoint("TOPLEFT", 12, -64)
    label:SetText(L.SHOPPING_HOW_MANY)
    ui.minus = button(card, 26, 22, "-", function() ui.quantity:SetText(tostring(math.max(1, quantity() - 1))); refreshCard() end)
    ui.minus:SetPoint("TOPLEFT", 100, -59)
    ui.quantity = numberBox(card, 48, function() if ui.add then refreshCard() end end)
    ui.quantity:SetPoint("LEFT", ui.minus, "RIGHT", 10, 0)
    ui.quantity:SetScript("OnEnterPressed", function(self) addSelected(); self:ClearFocus() end)
    ui.plus = button(card, 26, 22, "+", function() ui.quantity:SetText(tostring(math.min(9999, quantity() + 1))); refreshCard() end)
    ui.plus:SetPoint("LEFT", ui.quantity, "RIGHT", 6, 0)
    ui.shortcuts = {}
    for i, amount in ipairs(SHORTCUTS) do
        local b = button(card, 38, 22, tostring(amount), function()
            ui.quantity:SetText(tostring(amount))
            refreshCard()
        end)
        b:SetPoint("LEFT", ui.plus, "RIGHT", 12 + (i - 1) * 40, 0)
        b.amount = amount
        ui.shortcuts[i] = b
    end
    local hint = text(card, "GameFontDisableSmall")
    hint:SetPoint("TOPRIGHT", -10, -86)
    hint:SetText(L.SHOPPING_OR_TYPE)

    ui.need = text(card, "GameFontNormal")
    ui.need:SetPoint("TOPLEFT", 12, -94)
    ui.materialScroll, ui.materialList = scrollArea(card, PANE_WIDTH - 40)
    ui.materialScroll:SetPoint("TOPLEFT", 8, -112)
    ui.materialScroll:SetPoint("BOTTOMRIGHT", -26, 36)
    ui.add = button(card, 220, 24, L.SHOPPING_ADD_TO_LIST, addSelected)
    ui.add:SetPoint("BOTTOM", 0, 8)
end

local function createSearch(parent)
    local area = ui.area
    ui.search = CreateFrame("EditBox", nil, area, "SearchBoxTemplate")
    ui.search:SetSize(590, 22)
    ui.search:SetPoint("TOPLEFT", parent, "TOPLEFT", 78, -32)
    ui.search:SetAutoFocus(false)
    -- HookScript keeps the template's own handling of the hint and the clear button.
    ui.search:HookScript("OnTextChanged", function() ShoppingView:Refresh() end)
    ui.search:HookScript("OnEditFocusGained", function() ShoppingView:Refresh() end)
    ui.search:HookScript("OnEditFocusLost", function() ShoppingView:Refresh() end)
    ui.search:SetScript("OnEscapePressed", clearSearch)
    ui.search:SetScript("OnEnterPressed", function()
        if ui.results[1] then choose(ui.results[1].result) end
    end)

    ui.side = inset(area, "auctionhouse-background-categories")
    ui.side:SetPoint("TOPLEFT", 0, -2)
    ui.side:SetPoint("BOTTOMLEFT", 0, 0)
    ui.side:SetWidth(SIDE_WIDTH)
    chip(L.SHOPPING_ALL, nil)
    for _, id in ipairs(PROFESSIONS) do
        local name = PB.Catalog.Profession(id)
        if name then chip(name, id) end
    end
    chip(L.SHOPPING_MATERIALS, "materials")

    ui.resultPane = inset(area, "auctionhouse-background-summarylist")
    ui.resultScroll, ui.resultList = scrollArea(ui.resultPane, RESULT_WIDTH)
    ui.resultScroll:SetPoint("TOPLEFT", 5, -5)
    ui.resultScroll:SetWidth(RESULT_WIDTH)
    ui.more = text(ui.resultList, "GameFontDisableSmall", "CENTER")
    ui.noResults = text(ui.resultPane, "GameFontDisable", "CENTER")
    ui.noResults:SetPoint("TOP", 0, -60)
end

local function createList()
    local area = ui.area
    ui.listPane = inset(area, "auctionhouse-background-index")
    for i, key in ipairs({ "product", "ah", "vendor" }) do
        local b = panelTab(area, function()
            tab = key
            ShoppingView:Refresh()
        end)
        if i == 1 then
            b:SetPoint("BOTTOMLEFT", ui.listPane, "TOPLEFT", 8, -2)
        else
            b:SetPoint("LEFT", ui.tabs[i == 2 and "product" or "ah"], "RIGHT", 2, 0)
        end
        ui.tabs[key] = b
    end

    local headers = CreateFrame("Frame", nil, ui.listPane)
    headers:SetSize(LIST_WIDTH, 20)
    headers:SetPoint("TOPLEFT", 5, -4)
    header(headers, 0, 58, L.SHOPPING_COLUMN_MISSING)
    header(headers, 58, LIST_WIDTH - 58 - 215, L.SHOPPING_COLUMN_ITEM)
    header(headers, LIST_WIDTH - 215, 70, L.SHOPPING_SOURCE_AH)
    header(headers, LIST_WIDTH - 145, 70, L.SHOPPING_SOURCE_VENDOR)
    ui.craftHeader = header(headers, LIST_WIDTH - 75, 75, L.SHOPPING_SOURCE_CRAFT)

    ui.listScroll, ui.list = scrollArea(ui.listPane, LIST_WIDTH)
    ui.listScroll:SetPoint("TOPLEFT", 5, -26)
    ui.listScroll:SetWidth(LIST_WIDTH)
    ui.empty = text(ui.listPane, "GameFontDisable", "CENTER")
    ui.empty:SetPoint("TOP", 0, -140)
    ui.empty:SetWidth(WIDTH - 80)
    ui.empty:SetWordWrap(true)

    -- Bottom bar of the auction house: your gold, then the totals.
    ui.moneyBar = inset(area)
    ui.moneyBar:SetSize(MONEY_WIDTH, 24)
    ui.moneyBar:SetPoint("BOTTOMLEFT", 0, 0)
    ui.money = text(ui.moneyBar, "GameFontHighlight", "RIGHT")
    ui.money:SetPoint("RIGHT", -8, 0)
    ui.statusBar = inset(area)
    ui.statusBar:SetPoint("BOTTOMLEFT", MONEY_WIDTH + 2, 0)
    ui.statusBar:SetPoint("BOTTOMRIGHT", 0, 0)
    ui.statusBar:SetHeight(24)
    local words = CreateFrame("Frame", nil, ui.statusBar)
    words:SetAllPoints()
    ui.summaryBar = words
    ui.summary = {}
    for i, title in ipairs({ L.SHOPPING_SUM_AH, L.SHOPPING_SUM_CRAFT, L.SHOPPING_SUM_HAVE }) do
        local line = text(words, "GameFontNormalSmall")
        if i == 1 then
            line:SetPoint("LEFT", 10, 0)
        elseif i == 2 then
            line:SetPoint("CENTER", 24, 0)
        else
            line:SetPoint("RIGHT", -10, 0)
        end
        line.title = title
        ui.summary[i] = line
    end
    ui.undo = button(area, 90, 22, L.SHOPPING_UNDO, function() PB.Shopping.Undo() end)
    ui.clearDone = button(area, 160, 22, L.SHOPPING_CLEAR_DONE, function() PB.Shopping.ClearDone() end)
    ui.clearDone:SetPoint("TOPRIGHT", 0, -4)
    ui.undo:SetPoint("RIGHT", ui.clearDone, "LEFT", -4, 0)
end

local function create(parent)
    local area = CreateFrame("Frame", nil, parent)
    area:SetPoint("TOPLEFT", LEFT, TOP)
    area:SetPoint("BOTTOMRIGHT", RIGHT, BOTTOM)
    ui.area = area

    createSearch(parent)
    createCard()
    createList()

    ShoppingView.area = area
    ShoppingView.controls = { search = ui.search, quantity = ui.quantity, add = ui.add, undo = ui.undo,
        clearDone = ui.clearDone, minus = ui.minus, plus = ui.plus, shortcuts = ui.shortcuts,
        chips = ui.chips, tabs = ui.tabs, results = ui.results, summary = ui.summary }
end

function ShoppingView:Refresh()
    if not ui.area or not ui.area:IsShown() then return end
    local found = searching()
    for _, b in ipairs(ui.chips) do chooseCategory(b, found and b.value == filter) end
    ui.side:SetShown(found)
    ui.resultPane:SetShown(found)
    ui.resultScroll:SetShown(found)
    refreshResults()
    refreshCard()
    for _, b in pairs(ui.tabs) do b:SetShown(not found) end
    ui.listPane:SetShown(not found)
    ui.listScroll:SetShown(not found)
    refreshList()
    ui.undo:SetShown(not found)
    ui.clearDone:SetShown(not found)
    ui.undo:SetEnabled(PB.Shopping.CanUndo())
    local done = false
    for _, entry in ipairs(PB.Shopping.List()) do
        if PB.Shopping.EntryStatus(entry) == "done" then done = true; break end
    end
    ui.clearDone:SetEnabled(done)
end

function ShoppingView:Show(parent)
    if not ui.area then create(parent) end
    recipientKey = recipientKey or currentKey()
    ui.area:Show()
    self:Refresh()
end

function ShoppingView:Hide()
    if ui.area then ui.area:Hide() end
end
