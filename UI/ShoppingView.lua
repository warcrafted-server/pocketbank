local _, PB = ...

PB.UI = PB.UI or {}

-- Account-wide shopping list, shown inside the main window.
local ShoppingView = {}
PB.UI.ShoppingView = ShoppingView

local L = PB.L
ShoppingView.WIDTH, ShoppingView.HEIGHT = 700, 600
local LEFT, TOP, RIGHT, BOTTOM = 34, -66, -34, 16
local WIDTH = ShoppingView.WIDTH - LEFT + RIGHT
local RESULT_HEIGHT, MATERIAL_HEIGHT = 40, 28
local ROW_HEIGHTS = { entry = 46, material = 42, group = 42, total = 46 }
local RESULTS = 40
local SHORTCUTS = { 1, 5, 10, 20 }
local PROFESSIONS = { 164, 165, 197, 202, 171, 333, 185, 129 }
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"

local GOLD = { 1, 0.82, 0 }
local COLORS = {
    ah = { 0.08, 0.30, 0.55 },
    vendor = { 0.46, 0.34, 0.07 },
    craft = { 0.16, 0.42, 0.14 },
    tab = { 0.36, 0.27, 0.05 },
    chip = { 0.45, 0.07, 0.05 },
}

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

local function paintName(text, name, itemID)
    text:SetText(name)
    local quality
    if itemID and C_Item and C_Item.GetItemQualityByID then
        local ok, value = pcall(C_Item.GetItemQualityByID, itemID)
        if ok then quality = value end
    end
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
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

local function fill(parent, r, g, b, a)
    local t = parent:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(r, g, b, a)
    return t
end

local function border(parent)
    local edges = {}
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = parent:CreateTexture(nil, "BORDER")
        edge:SetPoint(side[1])
        edge:SetPoint(side[2])
        if i <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
        edges[i] = edge
    end
    return edges
end

local function paintBorder(edges, r, g, b, a)
    for _, edge in ipairs(edges) do edge:SetColorTexture(r, g, b, a) end
end

local function button(parent, width, height, label, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, height)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

-- Flat button that stays lit while it is the chosen one: chips, tabs and selectors.
local function toggle(parent, width, height, label, color, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.color = color
    b.fill = fill(b, 0, 0, 0, 0.4)
    b.edges = border(b)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.08)
    b.label = text(b, "GameFontHighlightSmall", "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function light(b, on)
    b.selected = on and true or false
    if on then
        b.fill:SetColorTexture(b.color[1], b.color[2], b.color[3], 1)
        paintBorder(b.edges, GOLD[1], GOLD[2], GOLD[3], 0.9)
        b.label:SetTextColor(1, 1, 1)
    else
        b.fill:SetColorTexture(0, 0, 0, 0.4)
        paintBorder(b.edges, 0.6, 0.5, 0.3, 0.45)
        b.label:SetTextColor(0.65, 0.6, 0.5)
    end
end

local function numberBox(parent, width, onChanged)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 24)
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
    row:SetSize(WIDTH - 40, MATERIAL_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * MATERIAL_HEIGHT)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 4, 0)
    row.name = text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", 34, 0)
    row.name:SetWidth(360)
    row.amount = text(row, "GameFontHighlight", "RIGHT")
    row.amount:SetPoint("RIGHT", -6, 0)
    ui.materials[index] = row
    return row
end

local function refreshCard()
    ui.card:SetShown(selection ~= nil and searching())
    ui.add:SetEnabled(selection ~= nil)
    if not selection then return end
    local product = productID(selection.kind, selection.id)
    ui.cardIcon:SetTexture(safeIcon(product))
    paintName(ui.cardName, selection.name, product)
    ui.recipient:SetText(string.format(L.SHOPPING_RECIPIENT, charName(recipientKey or currentKey())))
    local amount = quantity()
    for _, b in ipairs(ui.shortcuts) do light(b, b.amount == amount) end
    local recipe = selection.kind == "recipe" and PB.Catalog.Recipe(selection.id)
    local reagents = recipe and recipe.reagents or {}
    ui.need:SetText(recipe and L.SHOPPING_NEED or L.SHOPPING_AS_IS)
    local crafts = recipe and math.ceil(amount / recipe.yield) or 0
    for i, reagent in ipairs(reagents) do
        local row = ui.materials[i] or materialRow(i)
        row.icon:SetTexture(safeIcon(reagent.id))
        paintName(row.name, itemName(reagent.id), reagent.id)
        row.amount:SetText(string.format(L.SHOPPING_NEED_COUNT, reagent.count * crafts, owned(reagent.id)))
        row:Show()
    end
    for i = #reagents + 1, #ui.materials do ui.materials[i]:Hide() end
    scrollTo(ui.materialScroll, ui.materialList, #reagents * MATERIAL_HEIGHT, 198)
end

local function markResults()
    for _, b in ipairs(ui.results) do
        local chosen = selection and b.result and b.result.kind == selection.kind and b.result.id == selection.id
        b.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], chosen and 0.18 or 0)
        paintBorder(b.edges, GOLD[1], GOLD[2], GOLD[3], chosen and 0.8 or 0)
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
        return used > 0 and string.format(L.SHOPPING_USED_IN, used) or L.SHOPPING_ITEM
    end
    local names = {}
    for _, reagent in ipairs(PB.Catalog.Recipe(result.id).reagents) do names[#names + 1] = itemName(reagent.id) end
    return (result.profession or "") .. " · " .. table.concat(names, ", ")
end

local function createResult(index)
    local b = CreateFrame("Button", nil, ui.resultList)
    b:SetSize(WIDTH, RESULT_HEIGHT - 2)
    b:SetPoint("TOPLEFT", 0, -(index - 1) * RESULT_HEIGHT)
    b.fill = fill(b, 0, 0, 0, 0)
    b.edges = border(b)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.07)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(32, 32)
    b.icon:SetPoint("LEFT", 4, 0)
    b.have = text(b, "GameFontDisableSmall", "RIGHT")
    b.have:SetPoint("RIGHT", -8, 0)
    b.name = text(b, "GameFontNormal")
    b.name:SetPoint("TOPLEFT", 44, -5)
    b.name:SetWidth(WIDTH - 140)
    b.detail = text(b, "GameFontDisableSmall")
    b.detail:SetPoint("BOTTOMLEFT", 44, 5)
    b.detail:SetWidth(WIDTH - 140)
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
        b.icon:SetTexture(safeIcon(product))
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
    -- Chips may take two rows, which leaves less room above the card.
    local top = ui.resultTop
    local visible = selection and 186 - top or 518 - top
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
    row.shade = fill(row, 0, 0, 0, 0)
    row.line = row:CreateTexture(nil, "BORDER")
    row.line:SetPoint("BOTTOMLEFT")
    row.line:SetPoint("BOTTOMRIGHT")
    row.line:SetHeight(1)
    row.line:SetColorTexture(0.6, 0.5, 0.3, 0.25)
    row.big = text(row, "GameFontNormalLarge", "CENTER")
    row.under = text(row, "GameFontDisableSmall", "CENTER")
    row.check = row:CreateTexture(nil, "ARTWORK")
    row.check:SetSize(18, 18)
    row.check:SetTexture(CHECK)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.name = text(row, "GameFontNormal")
    row.detail = text(row, "GameFontDisableSmall")

    row.remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
    row.remove:SetSize(28, 28)
    row.remove:SetPoint("RIGHT", 0, 0)
    row.remove:SetScript("OnClick", function() PB.Shopping.Remove(row.entry.id) end)
    row.remove:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.SHOPPING_REMOVE, 1, 1, 1)
        addonLine()
    end)
    row.remove:SetScript("OnLeave", hideTooltip)
    row.plus = button(row, 26, 24, "+", function() PB.Shopping.SetQty(row.entry.id, row.entry.qty + 1) end)
    row.plus:SetPoint("RIGHT", -34, 0)
    row.qty = numberBox(row, 42)
    row.qty:SetPoint("RIGHT", row.plus, "LEFT", -6, 0)
    -- The number is applied when the player leaves the box, not at every digit.
    row.qty:SetScript("OnEditFocusLost", function(self)
        if not row.entry then return end
        local value = tonumber(self:GetText())
        if not value or not PB.Shopping.SetQty(row.entry.id, value) then self:SetText(tostring(row.entry.qty)) end
    end)
    row.minus = button(row, 26, 24, "-", function() PB.Shopping.SetQty(row.entry.id, row.entry.qty - 1) end)
    row.minus:SetPoint("RIGHT", row.qty, "LEFT", -10, 0)

    row.recipient = CreateFrame("Button", nil, row)
    row.recipient:SetSize(260, 16)
    row.recipient:SetPoint("BOTTOMLEFT", 50, 5)
    row.recipient.label = text(row.recipient, "GameFontHighlightSmall")
    row.recipient.label:SetPoint("LEFT")
    row.recipient:SetScript("OnClick", function(self)
        local entry = row.entry
        chooseChar(self, entry.forKey, function(key) PB.Shopping.SetFor(entry.id, key) end)
    end)

    row.choices = {}
    for _, source in ipairs({ "ah", "vendor", "craft" }) do
        local b = toggle(row, 72, 24, L["SHOPPING_SOURCE_" .. string.upper(source)], COLORS[source], selectorClick)
        b.row, b.source = row, source
        row.choices[source] = b
    end
    row.find = button(row, 80, 24, L.SHOPPING_FIND, function()
        PB.ShoppingGame.SearchAuction(row.data.itemID)
    end)

    row:SetScript("OnEnter", onRowEnter)
    row:SetScript("OnLeave", hideTooltip)
    ui.rows[index] = row
    return row
end

local function place(region, point, x, y)
    region:ClearAllPoints()
    region:SetPoint(point, x, y or 0)
end

local function placeChoices(row, craft)
    local last = craft and 3 or 2
    for i, source in ipairs({ "ah", "vendor", "craft" }) do
        place(row.choices[source], "RIGHT", -6 - (last - math.min(i, last)) * 71)
    end
end

local function fillEntry(row, data)
    local entry = data.entry
    local product = productID(entry.kind, entry.ref)
    local _, name = entryData(entry)
    row.shade:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.08)
    row.icon:SetSize(34, 34)
    place(row.icon, "LEFT", 8)
    row.icon:SetTexture(safeIcon(product))
    place(row.name, "TOPLEFT", 50, -7)
    row.name:SetWidth(WIDTH - 230)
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
    local indent = (data.depth - 1) * 36
    row.shade:SetColorTexture(0, 0, 0, data.depth > 1 and 0.35 or 0.12)
    local missing = data.amount - data.covered
    place(row.big, "TOPLEFT", indent, -6)
    row.big:SetWidth(54)
    place(row.under, "BOTTOMLEFT", indent, 6)
    row.under:SetWidth(54)
    place(row.check, "TOPLEFT", indent + 18, -5)
    row.check:SetShown(missing <= 0)
    if missing > 0 then
        row.big:SetText(tostring(missing))
        row.big:SetTextColor(1, 0.55, 0.2)
        row.under:SetText(L.SHOPPING_LACK)
    else
        row.big:SetText("")
        row.under:SetText(string.format(L.SHOPPING_OF, data.covered, data.amount))
    end
    row.icon:SetSize(30, 30)
    place(row.icon, "LEFT", indent + 60)
    row.icon:SetTexture(safeIcon(data.itemID))
    place(row.name, "TOPLEFT", indent + 96, -6)
    row.name:SetWidth(WIDTH - indent - 96 - 225)
    paintName(row.name, itemName(data.itemID), data.itemID)
    place(row.detail, "BOTTOMLEFT", indent + 96, 6)
    row.detail:SetWidth(WIDTH - indent - 96 - 225)
    local chosen = data.type == "group" and "craft" or PB.Shopping.Source(data.itemID)
    local parts = {}
    if missing > 0 then parts[1] = string.format(L.SHOPPING_OF, data.covered, data.amount) end
    local line = data.line
    if line and line.bought > 0 then parts[#parts + 1] = string.format(L.SHOPPING_BOUGHT, line.bought) end
    if line and line.transit > 0 then parts[#parts + 1] = string.format(L.SHOPPING_TRANSIT, line.transit) end
    if data.parent then parts[#parts + 1] = string.format(L.SHOPPING_TO_CRAFT, itemName(data.parent)) end
    if chosen == "ah" and PB.Catalog.Sold(data.itemID) then parts[#parts + 1] = L.SHOPPING_SOLD end
    row.detail:SetText(table.concat(parts, " · "))
    placeChoices(row, data.recipe ~= nil)
    for source, b in pairs(row.choices) do
        b:SetShown(source ~= "craft" or data.recipe ~= nil)
        light(b, source == chosen)
    end
end

local function fillTotal(row, data)
    row.shade:SetColorTexture(0, 0, 0, 0.12)
    place(row.big, "LEFT", 0)
    row.big:SetWidth(54)
    row.big:SetText(tostring(data.amount))
    row.big:SetTextColor(1, 0.55, 0.2)
    row.icon:SetSize(30, 30)
    place(row.icon, "LEFT", 60)
    row.icon:SetTexture(safeIcon(data.itemID))
    place(row.name, "TOPLEFT", 96, -7)
    row.name:SetWidth(WIDTH - 340)
    paintName(row.name, itemName(data.itemID), data.itemID)
    place(row.detail, "BOTTOMLEFT", 96, 7)
    row.detail:SetWidth(WIDTH - 340)
    local targets = {}
    for _, target in ipairs(data.targets) do
        local name = target.key == currentKey() and L.SHOPPING_YOU or charName(target.key)
        targets[#targets + 1] = string.format(L.SHOPPING_TARGET, name, target.amount)
    end
    row.detail:SetText(table.concat(targets, " · "))
    local switch = tab == "vendor" or PB.Catalog.Sold(data.itemID)
    placeChoices(row, false)
    for source, b in pairs(row.choices) do
        b:SetShown(switch and source ~= "craft")
        light(b, source == tab)
    end
    place(row.find, "RIGHT", switch and -156 or -6)
    local frame = AuctionHouseFrame
    row.find:SetEnabled(frame ~= nil and frame:IsShown() and true or false)
end

local function fillRow(row, data)
    local kind = data.type
    row.data = data
    row.entry = kind == "entry" and data.entry or false
    local isEntry, isMaterial = kind == "entry", kind == "material" or kind == "group"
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
    ui.tabs.product.label:SetText(L.SHOPPING_TAB_PRODUCT)
    ui.tabs.ah.label:SetText(string.format(L.SHOPPING_TAB_AH, #auction))
    ui.tabs.vendor.label:SetText(string.format(L.SHOPPING_TAB_VENDOR, #vendor))
    for key, b in pairs(ui.tabs) do light(b, key == tab) end
    local data = tab == "ah" and auction or tab == "vendor" and vendor or products
    if searching() then data = {} end
    local y = 0
    for index, item in ipairs(data) do
        local row = ui.rows[index] or createRow(index)
        local height = ROW_HEIGHTS[item.type]
        place(row, "TOPLEFT", 0, -y)
        row:SetSize(WIDTH, height)
        fillRow(row, item)
        row:Show()
        y = y + height
    end
    for index = #data + 1, #ui.rows do
        ui.rows[index].data, ui.rows[index].entry = false, false
        ui.rows[index]:Hide()
    end
    local summary = tab == "product" and #products > 0
    local visible = summary and 378 or 422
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
    ui.summary[1].value:SetText(things(#auction, units))
    ui.summary[2].value:SetText(things(crafted, craftedUnits))
    ui.summary[3].value:SetText(tostring(complete))
    for _, box in ipairs(ui.summary) do box:SetShown(summary and not searching()) end
end

---------------------------------------------------------------------------
-- Window

local function chip(label, value, x, y)
    local b = toggle(ui.area, 60, 22, label, COLORS.chip, function()
        -- "Todo" with nothing typed goes back to the list.
        if value == nil and searchText() == "" then clearSearch(); return end
        filter = value
        ShoppingView:Refresh()
    end)
    local width = math.ceil(b.label.GetStringWidth and b.label:GetStringWidth() or 50) + 20
    if x + width > WIDTH then x, y = 0, y - 24 end
    b:SetWidth(width)
    b:SetPoint("TOPLEFT", x, y)
    b.value = value
    ui.chips[#ui.chips + 1] = b
    return x + width + 4, y
end

local function createCard()
    local card = CreateFrame("Frame", nil, ui.area)
    card:SetPoint("TOPLEFT", 0, -192)
    card:SetPoint("BOTTOMRIGHT", 0, 0)
    fill(card, 0, 0, 0, 0.45)
    paintBorder(border(card), GOLD[1], GOLD[2], GOLD[3], 0.6)
    ui.card = card
    ui.cardIcon = card:CreateTexture(nil, "ARTWORK")
    ui.cardIcon:SetSize(34, 34)
    ui.cardIcon:SetPoint("TOPLEFT", 8, -6)
    ui.cardName = text(card, "GameFontNormalLarge")
    ui.cardName:SetPoint("TOPLEFT", 50, -8)
    ui.cardName:SetWidth(WIDTH - 300)
    ui.recipient = button(card, 230, 24, "", function(self)
        chooseChar(self, recipientKey or currentKey(), function(key)
            recipientKey = key
            refreshCard()
        end)
    end)
    ui.recipient:SetPoint("TOPRIGHT", -8, -10)

    local label = text(card, "GameFontNormal")
    label:SetPoint("TOPLEFT", 10, -52)
    label:SetText(L.SHOPPING_HOW_MANY)
    ui.minus = button(card, 30, 26, "-", function() ui.quantity:SetText(tostring(math.max(1, quantity() - 1))); refreshCard() end)
    ui.minus:SetPoint("TOPLEFT", 110, -45)
    ui.quantity = numberBox(card, 54, function() if ui.add then refreshCard() end end)
    ui.quantity:SetPoint("LEFT", ui.minus, "RIGHT", 10, 0)
    ui.quantity:SetScript("OnEnterPressed", function(self) addSelected(); self:ClearFocus() end)
    ui.plus = button(card, 30, 26, "+", function() ui.quantity:SetText(tostring(math.min(9999, quantity() + 1))); refreshCard() end)
    ui.plus:SetPoint("LEFT", ui.quantity, "RIGHT", 6, 0)
    ui.shortcuts = {}
    for i, amount in ipairs(SHORTCUTS) do
        local b = toggle(card, 36, 24, tostring(amount), COLORS.tab, function()
            ui.quantity:SetText(tostring(amount))
            refreshCard()
        end)
        b:SetPoint("LEFT", ui.plus, "RIGHT", 14 + (i - 1) * 40, 0)
        b.amount = amount
        ui.shortcuts[i] = b
    end
    local hint = text(card, "GameFontDisableSmall")
    hint:SetPoint("LEFT", ui.shortcuts[#SHORTCUTS], "RIGHT", 10, 0)
    hint:SetText(L.SHOPPING_OR_TYPE)

    ui.need = text(card, "GameFontDisableSmall")
    ui.need:SetPoint("TOPLEFT", 10, -78)
    ui.materialScroll, ui.materialList = scrollArea(card, WIDTH - 40)
    ui.materialScroll:SetPoint("TOPLEFT", 8, -92)
    ui.materialScroll:SetPoint("BOTTOMRIGHT", -30, 38)
    ui.add = button(card, WIDTH - 16, 28, L.SHOPPING_ADD_TO_LIST, addSelected)
    ui.add:SetPoint("BOTTOM", 0, 6)
end

local function create(parent)
    local area = CreateFrame("Frame", nil, parent)
    area:SetPoint("TOPLEFT", LEFT, TOP)
    area:SetPoint("BOTTOMRIGHT", RIGHT, BOTTOM)
    ui.area = area

    ui.search = CreateFrame("EditBox", nil, area, "SearchBoxTemplate")
    ui.search:SetSize(WIDTH - 8, 28)
    ui.search:SetPoint("TOPLEFT", 8, 0)
    ui.search:SetAutoFocus(false)
    -- HookScript keeps the template's own handling of the hint and the clear button.
    ui.search:HookScript("OnTextChanged", function() ShoppingView:Refresh() end)
    ui.search:HookScript("OnEditFocusGained", function() ShoppingView:Refresh() end)
    ui.search:HookScript("OnEditFocusLost", function() ShoppingView:Refresh() end)
    ui.search:SetScript("OnEscapePressed", clearSearch)
    ui.search:SetScript("OnEnterPressed", function()
        if ui.results[1] then choose(ui.results[1].result) end
    end)

    local x, y = chip(L.SHOPPING_ALL, nil, 0, -36)
    for _, id in ipairs(PROFESSIONS) do
        local name = PB.Catalog.Profession(id)
        if name then x, y = chip(name, id, x, y) end
    end
    chip(L.SHOPPING_MATERIALS, "materials", x, y)

    ui.resultScroll, ui.resultList = scrollArea(area, WIDTH)
    ui.resultTop = 66 - y
    ui.resultScroll:SetPoint("TOPLEFT", 0, -ui.resultTop)
    ui.resultScroll:SetWidth(WIDTH)
    ui.more = text(ui.resultList, "GameFontDisableSmall", "CENTER")
    ui.noResults = text(area, "GameFontHighlight", "CENTER")
    ui.noResults:SetPoint("TOP", 0, -130)
    createCard()

    for i, key in ipairs({ "product", "ah", "vendor" }) do
        local b = toggle(area, 150, 24, "", COLORS.tab, function()
            tab = key
            ShoppingView:Refresh()
        end)
        b:SetPoint("TOPLEFT", (i - 1) * 154, -36)
        ui.tabs[key] = b
    end
    ui.listScroll, ui.list = scrollArea(area, WIDTH)
    ui.listScroll:SetPoint("TOPLEFT", 0, -66)
    ui.listScroll:SetWidth(WIDTH)
    ui.empty = text(area, "GameFontHighlight", "CENTER")
    ui.empty:SetPoint("TOP", 0, -200)
    ui.empty:SetWidth(WIDTH - 60)
    ui.empty:SetWordWrap(true)

    ui.summary = {}
    local width = (WIDTH - 12) / 3
    for i, title in ipairs({ L.SHOPPING_SUM_AH, L.SHOPPING_SUM_CRAFT, L.SHOPPING_SUM_HAVE }) do
        local box = CreateFrame("Frame", nil, area)
        box:SetSize(width, 40)
        box:SetPoint("BOTTOMLEFT", (i - 1) * (width + 6), 30)
        fill(box, 0, 0, 0, 0.35)
        paintBorder(border(box), 0.6, 0.5, 0.3, 0.45)
        box.title = text(box, "GameFontDisableSmall")
        box.title:SetPoint("TOPLEFT", 8, -6)
        box.title:SetText(title)
        box.value = text(box, "GameFontHighlight")
        box.value:SetPoint("BOTTOMLEFT", 8, 7)
        ui.summary[i] = box
    end
    ui.undo = button(area, 110, 22, L.SHOPPING_UNDO, function() PB.Shopping.Undo() end)
    ui.undo:SetPoint("BOTTOMLEFT", 0, 0)
    ui.clearDone = button(area, 170, 22, L.SHOPPING_CLEAR_DONE, function() PB.Shopping.ClearDone() end)
    ui.clearDone:SetPoint("BOTTOMRIGHT", 0, 0)

    ShoppingView.area = area
    ShoppingView.controls = { search = ui.search, quantity = ui.quantity, add = ui.add, undo = ui.undo,
        clearDone = ui.clearDone, minus = ui.minus, plus = ui.plus, shortcuts = ui.shortcuts,
        chips = ui.chips, tabs = ui.tabs, results = ui.results, summary = ui.summary }
end

function ShoppingView:Refresh()
    if not ui.area or not ui.area:IsShown() then return end
    local found = searching()
    for _, b in ipairs(ui.chips) do
        b:SetShown(found)
        light(b, found and b.value == filter)
    end
    ui.resultScroll:SetShown(found)
    refreshResults()
    refreshCard()
    for _, b in pairs(ui.tabs) do b:SetShown(not found) end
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
