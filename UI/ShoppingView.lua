local _, PB = ...

PB.UI = PB.UI or {}

-- Account-wide shopping list, shown inside the main window.
local ShoppingView = {}
PB.UI.ShoppingView = ShoppingView

local L = PB.L
local LEFT, TOP, RIGHT, BOTTOM = 34, -66, -34, 16
local WIDTH = 412
local LIST_TOP, LIST_BOTTOM = -58, 28
local LIST_HEIGHT = 312
local HEIGHTS = { header = 22, entry = 34, group = 30, material = 30 }
local INDENT = 20
local RESULTS, RESULT_HEIGHT = 9, 26
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local area, scroll, content, search, results, more, quantity, recipient, addButton, undoButton, clearButton, empty
local rows, resultButtons = {}, {}
ShoppingView.rows = rows
local selection, recipientKey
local collapsed = {}

local function safeIcon(itemID)
    local icon
    if itemID and C_Item and C_Item.GetItemIconByID then
        local ok, value = pcall(C_Item.GetItemIconByID, itemID)
        if ok then icon = value end
    end
    return icon or QUESTION
end

local function itemName(id)
    local item = PB.Catalog.Item(id)
    return item and item.name or tostring(id)
end

local function entryData(entry)
    local data = entry.kind == "recipe" and PB.Catalog.Recipe(entry.ref) or PB.Catalog.Item(entry.ref)
    return data, data and data.name or tostring(entry.ref)
end

local function entryIcon(entry)
    if entry.kind ~= "recipe" then return safeIcon(entry.ref) end
    local recipe = PB.Catalog.Recipe(entry.ref)
    return safeIcon(recipe and recipe.product)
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

local function addonLine()
    GameTooltip:AddLine(L.ADDON_TOOLTIP, 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function hideTooltip()
    if GameTooltip then GameTooltip:Hide() end
end

local function button(parent, width, text, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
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

local function updateRecipient()
    recipient:SetText(string.format(L.SHOPPING_RECIPIENT, charName(recipientKey or currentKey())))
end

local function choose(result)
    if not result then return end
    selection = result
    search:SetText(result.name)
    search:ClearFocus()
    results:Hide()
    addButton:SetEnabled(true)
    quantity:SetText("1")
end

local function createResult(index)
    local b = CreateFrame("Button", nil, results)
    b:SetHeight(RESULT_HEIGHT)
    b:SetPoint("TOPLEFT", 6, -6 - (index - 1) * RESULT_HEIGHT)
    b:SetPoint("TOPRIGHT", -6, -6 - (index - 1) * RESULT_HEIGHT)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hover:SetBlendMode("ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(22, 22)
    b.icon:SetPoint("LEFT", 2, 0)
    b.kind = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.kind:SetPoint("RIGHT", -4, 0)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetPoint("LEFT", 30, 0)
    b.name:SetPoint("RIGHT", b.kind, "LEFT", -6, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b:SetScript("OnClick", function(self) choose(self.result) end)
    resultButtons[index] = b
    return b
end

local function refreshResults()
    local text = search:GetText() or ""
    if text == "" then results:Hide(); return end
    local found, total = PB.Catalog.Search(text, RESULTS)
    for i, result in ipairs(found) do
        local b = resultButtons[i] or createResult(i)
        b.result = result
        local recipe = result.kind == "recipe" and PB.Catalog.Recipe(result.id)
        b.icon:SetTexture(safeIcon(recipe and recipe.product or result.id))
        b.name:SetText(result.name)
        b.kind:SetText(recipe and string.format(L.SHOPPING_RECIPE_RESULT, result.profession or "") or "")
        b:Show()
    end
    for i = #found + 1, #resultButtons do
        resultButtons[i].result = false
        resultButtons[i]:Hide()
    end
    local extra = total > #found
    more:SetShown(extra)
    more:SetText(extra and string.format(L.SHOPPING_MORE, total - #found) or "")
    results:SetHeight(12 + #found * RESULT_HEIGHT + (extra and 18 or 0))
    results:SetShown(#found > 0)
end

local function onSearchChanged()
    -- Showing the chosen name in the box is not a new search.
    if selection and search:GetText() == selection.name then return end
    selection = nil
    addButton:SetEnabled(false)
    refreshResults()
end

local function addSelected()
    if not selection then return end
    local amount = math.max(1, math.floor(tonumber(quantity:GetText()) or 1))
    local kind, id = selection.kind, selection.id
    selection = nil
    search:SetText("")
    addButton:SetEnabled(false)
    PB.Shopping.Add(kind, id, amount, recipientKey or currentKey())
end

local function entryTooltip(entry)
    local _, name = entryData(entry)
    GameTooltip:SetText(name, 1, 1, 1)
    if entry.kind == "recipe" then
        local known = {}
        for _, saved in ipairs(chars()) do
            if saved.char.recipes and saved.char.recipes[entry.ref] then
                known[#known + 1] = PB.UI.RestView.Name(saved.char)
            end
        end
        GameTooltip:AddLine(#known > 0 and string.format(L.SHOPPING_RECIPE_KNOWN, table.concat(known, ", "))
            or L.SHOPPING_RECIPE_UNKNOWN, 1, 0.82, 0, true)
    end
end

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
    if not data or data.type == "header" or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if data.type == "entry" then
        entryTooltip(data.entry)
        if data.line then lineTooltip(data.line) end
        GameTooltip:AddLine(L.SHOPPING_RIGHT_CLICK, 0.1, 1, 0.1)
    else
        GameTooltip:SetText(itemName(data.itemID), 1, 1, 1)
        if data.line then lineTooltip(data.line) end
    end
    addonLine()
end

local function onRowClick(self, mouse)
    local data = self.data
    if mouse ~= "RightButton" or not data or data.type ~= "entry" then return end
    local entry = data.entry
    chooseChar(self, entry.forKey, function(key) PB.Shopping.SetFor(entry.id, key) end)
end

local function createRow(index)
    local row = CreateFrame("Button", nil, content)
    row:RegisterForClicks("AnyUp")
    row.shade = row:CreateTexture(nil, "BACKGROUND")
    row.shade:SetPoint("TOPLEFT", 0, -1)
    row.shade:SetPoint("BOTTOMRIGHT", 0, 1)
    row.expand = CreateFrame("Button", nil, row)
    row.expand:SetSize(16, 16)
    row.expand:SetPoint("LEFT", 2, 0)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.detail:SetJustifyH("LEFT")
    row.detail:SetWordWrap(false)
    row.remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
    row.remove:SetSize(24, 24)
    row.remove:SetPoint("RIGHT", 0, 0)
    row.plus = button(row, 22, "+", function() PB.Shopping.SetQty(row.entry.id, row.entry.qty + 1) end)
    row.plus:SetPoint("RIGHT", -26, 0)
    row.minus = button(row, 22, "-", function() PB.Shopping.SetQty(row.entry.id, row.entry.qty - 1) end)
    row.minus:SetPoint("RIGHT", -50, 0)
    row.parts = button(row, 104, "", function()
        local data = row.data
        PB.Shopping.SetPart(data.entry.id, data.itemID, data.type == "material" and data.recipe or nil)
    end)
    row.parts:SetPoint("RIGHT", -2, 0)
    row.remove:SetScript("OnClick", function() PB.Shopping.Remove(row.entry.id) end)
    row.remove:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.SHOPPING_REMOVE, 1, 1, 1)
        addonLine()
    end)
    row.remove:SetScript("OnLeave", hideTooltip)
    row.expand:SetScript("OnClick", function()
        collapsed[row.entry.id] = not collapsed[row.entry.id]
        ShoppingView:Refresh()
    end)
    row:SetScript("OnEnter", onRowEnter)
    row:SetScript("OnLeave", hideTooltip)
    row:SetScript("OnClick", onRowClick)
    rows[index] = row
    return row
end

-- Counts of one material for one recipient, shared by every entry that needs it.
local function countsText(line)
    local parts = { string.format(L.SHOPPING_HAVE, line.have + line.mine) }
    if line.bought > 0 then parts[#parts + 1] = string.format(L.SHOPPING_BOUGHT, line.bought) end
    if line.transit > 0 then parts[#parts + 1] = string.format(L.SHOPPING_TRANSIT, line.transit) end
    parts[#parts + 1] = line.missing > 0 and string.format(L.SHOPPING_LEFT, line.missing) or L.SHOPPING_COMPLETE
    return table.concat(parts, " · ")
end

local function colorDetail(row, status)
    if status == "done" then row.detail:SetTextColor(0.25, 1, 0.25)
    elseif status == "ready" then row.detail:SetTextColor(1, 0.82, 0)
    else row.detail:SetTextColor(1, 0.5, 0.25) end
end

local function layout(row, indent, iconSize, textRight)
    local left = indent + 20
    row.icon:ClearAllPoints()
    row.icon:SetSize(iconSize, iconSize)
    row.icon:SetPoint("LEFT", left, 0)
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", left + iconSize + 6, -3)
    row.name:SetPoint("RIGHT", -textRight, 0)
    row.detail:ClearAllPoints()
    row.detail:SetPoint("BOTTOMLEFT", left + iconSize + 6, 3)
    row.detail:SetPoint("RIGHT", -textRight, 0)
end

local function fillRow(row, data)
    local kind = data.type
    row.data = data
    row.entry = kind == "entry" and data.entry or false
    row.header = kind == "header"
    row.plus:SetShown(kind == "entry")
    row.minus:SetShown(kind == "entry")
    row.remove:SetShown(kind == "entry")
    row.parts:SetShown(kind == "group" or (kind == "material" and data.recipe ~= nil))
    row.expand:SetShown(kind == "entry" and data.entry.kind == "recipe")
    row.icon:SetShown(kind ~= "header")
    row.shade:SetColorTexture(0, 0, 0, kind == "header" and 0.55 or kind == "entry" and 0.35 or 0.15)
    if kind == "header" then
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", 6, 0)
        row.name:SetText(charName(data.key))
        row.detail:SetText("")
        return
    end
    if kind == "entry" then
        local entry = data.entry
        local _, name = entryData(entry)
        layout(row, 0, 26, 78)
        row.icon:SetTexture(entryIcon(entry))
        row.name:SetText(name .. " x" .. entry.qty)
        row.minus:SetEnabled(entry.qty > 1)
        row.expand:SetNormalTexture(collapsed[entry.id] and "Interface\\Buttons\\UI-PlusButton-Up"
            or "Interface\\Buttons\\UI-MinusButton-Up")
        local status = PB.Shopping.EntryStatus(entry)
        local text = status == "done" and L.SHOPPING_DONE or status == "ready" and L.SHOPPING_READY
            or L.SHOPPING_MISSING
        if entry.kind == "item" and data.line and status ~= "done" then text = countsText(data.line) end
        if entry.kind == "recipe" and (entry.made or 0) > 0 and status ~= "done" then
            text = string.format(L.SHOPPING_MADE, entry.made, entry.qty) .. " · " .. text
        end
        row.detail:SetText(text)
        colorDetail(row, status)
        return
    end
    layout(row, data.depth * INDENT, 22, data.recipe and 110 or 6)
    row.icon:SetTexture(safeIcon(data.itemID))
    row.name:SetText(itemName(data.itemID) .. " x" .. data.amount)
    if kind == "group" then
        row.parts:SetText(L.SHOPPING_BUY_ITEM)
        row.detail:SetText(L.SHOPPING_CRAFTED)
        row.detail:SetTextColor(0.6, 0.6, 0.6)
    else
        row.parts:SetText(L.SHOPPING_BUY_PARTS)
        row.detail:SetText(data.line and countsText(data.line) or "")
        colorDetail(row, data.line and data.line.missing == 0 and "done" or "missing")
    end
end

-- Rows of one material: itself, or its components when the player chose to craft it.
local function addMaterial(out, entry, lines, itemID, amount, depth, path)
    local spellID = entry.parts and entry.parts[itemID]
    local recipe = spellID and PB.Catalog.Recipe(spellID)
    if recipe and not path[spellID] then
        out[#out + 1] = { type = "group", entry = entry, itemID = itemID, amount = amount, depth = depth }
        path[spellID] = true
        local crafts = math.ceil(amount / recipe.yield)
        for _, reagent in ipairs(recipe.reagents) do
            addMaterial(out, entry, lines, reagent.id, reagent.count * crafts, depth + 1, path)
        end
        path[spellID] = nil
        return
    end
    local first = PB.Catalog.RecipesFor(itemID)[1]
    out[#out + 1] = { type = "material", entry = entry, itemID = itemID, amount = amount, depth = depth,
        recipe = first and not path[first.id] and first.id or nil,
        line = lines[tostring(entry.forKey) .. ":" .. itemID] }
end

local function addEntry(out, entry, lines)
    local data = { type = "entry", entry = entry }
    if entry.kind == "item" then data.line = lines[tostring(entry.forKey) .. ":" .. entry.ref] end
    out[#out + 1] = data
    local recipe = entry.kind == "recipe" and PB.Catalog.Recipe(entry.ref)
    local remaining = recipe and (entry.qty - (entry.made or 0)) or 0
    if remaining <= 0 or collapsed[entry.id] then return end
    local crafts = math.ceil(remaining / recipe.yield)
    for _, reagent in ipairs(recipe.reagents) do
        addMaterial(out, entry, lines, reagent.id, reagent.count * crafts, 1, {})
    end
end

local function buildList()
    local lines = {}
    for _, line in ipairs(PB.Shopping.Lines()) do lines[tostring(line.forKey) .. ":" .. line.id] = line end
    local keys, byKey = {}, {}
    for _, entry in ipairs(PB.Shopping.List()) do
        local key = entry.forKey or ""
        if not byKey[key] then
            byKey[key] = {}
            keys[#keys + 1] = key
        end
        byKey[key][#byKey[key] + 1] = entry
    end
    local out = {}
    for _, key in ipairs(keys) do
        out[#out + 1] = { type = "header", key = key }
        for _, entry in ipairs(byKey[key]) do addEntry(out, entry, lines) end
    end
    return out
end

local function create(parent)
    area = CreateFrame("Frame", nil, parent)
    area:SetPoint("TOPLEFT", LEFT, TOP)
    area:SetPoint("BOTTOMRIGHT", RIGHT, BOTTOM)

    search = CreateFrame("EditBox", nil, area, "SearchBoxTemplate")
    search:SetSize(WIDTH - 10, 22)
    search:SetPoint("TOPLEFT", 8, 0)
    search:SetAutoFocus(false)
    -- HookScript keeps the template's own handling of the hint and the clear button.
    search:HookScript("OnTextChanged", onSearchChanged)
    search:SetScript("OnEscapePressed", function(self)
        selection = nil
        search:SetText("")
        onSearchChanged()
        self:ClearFocus()
    end)
    search:SetScript("OnEnterPressed", function()
        if resultButtons[1] and results:IsShown() then choose(resultButtons[1].result) end
    end)

    local label = area:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", 4, -33)
    label:SetText(L.SHOPPING_QUANTITY)
    quantity = CreateFrame("EditBox", nil, area, "InputBoxTemplate")
    quantity:SetSize(40, 22)
    quantity:SetPoint("LEFT", label, "RIGHT", 10, 0)
    quantity:SetAutoFocus(false)
    quantity:SetNumeric(true)
    quantity:SetText("1")
    quantity:SetScript("OnEnterPressed", function(self) addSelected(); self:ClearFocus() end)
    quantity:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    addButton = button(area, 80, L.SHOPPING_ADD, addSelected)
    addButton:SetPoint("TOPRIGHT", 0, -28)
    addButton:SetEnabled(false)
    recipient = button(area, 190, "", function(self)
        chooseChar(self, recipientKey or currentKey(), function(key)
            recipientKey = key
            updateRecipient()
        end)
    end)
    recipient:SetPoint("RIGHT", addButton, "LEFT", -6, 0)

    scroll = CreateFrame("ScrollFrame", nil, area)
    scroll:SetPoint("TOPLEFT", 0, LIST_TOP)
    scroll:SetPoint("BOTTOMRIGHT", 0, LIST_BOTTOM)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH, 1)
    scroll:SetScrollChild(content)
    local ok, bar = pcall(CreateFrame, "EventFrame", nil, area, "MinimalScrollBar")
    if ok and bar and ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
        bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, -2)
        bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 2)
        pcall(ScrollUtil.InitScrollFrameWithScrollBar, scroll, bar)
        area.scrollBar = bar
    end

    results = CreateFrame("Frame", nil, area, "TooltipBackdropTemplate")
    results:SetPoint("TOPLEFT", 0, -24)
    results:SetPoint("TOPRIGHT", 0, -24)
    results:SetFrameLevel(area:GetFrameLevel() + 20)
    results:EnableMouse(true)
    results:Hide()
    more = results:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    more:SetPoint("BOTTOM", 0, 8)

    empty = area:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    empty:SetPoint("CENTER", scroll, "CENTER")
    empty:SetWidth(WIDTH - 40)
    empty:SetText(L.SHOPPING_EMPTY)

    undoButton = button(area, 110, L.SHOPPING_UNDO, function() PB.Shopping.Undo() end)
    undoButton:SetPoint("BOTTOMLEFT", 0, 0)
    clearButton = button(area, 170, L.SHOPPING_CLEAR_DONE, function() PB.Shopping.ClearDone() end)
    clearButton:SetPoint("BOTTOMRIGHT", 0, 0)

    ShoppingView.area = area
    ShoppingView.controls = { search = search, quantity = quantity, add = addButton, undo = undoButton,
        clearDone = clearButton }
end

function ShoppingView:Refresh()
    if not area or not area:IsShown() then return end
    local list = buildList()
    local y = 0
    for index, data in ipairs(list) do
        local row = rows[index] or createRow(index)
        local height = HEIGHTS[data.type]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetSize(WIDTH, height)
        fillRow(row, data)
        row:Show()
        y = y + height
    end
    for index = #list + 1, #rows do
        rows[index].data, rows[index].entry, rows[index].header = false, false, false
        rows[index]:Hide()
    end
    content:SetHeight(math.max(1, y))
    empty:SetShown(#list == 0)
    if area.scrollBar then
        area.scrollBar:SetShown(y > LIST_HEIGHT)
    end
    undoButton:SetEnabled(PB.Shopping.CanUndo())
    local done = false
    for _, entry in ipairs(PB.Shopping.List()) do
        if PB.Shopping.EntryStatus(entry) == "done" then done = true; break end
    end
    clearButton:SetEnabled(done)
end

function ShoppingView:Show(parent)
    if not area then create(parent) end
    recipientKey = recipientKey or currentKey()
    updateRecipient()
    area:Show()
    self:Refresh()
end

function ShoppingView:Hide()
    if area then
        results:Hide()
        area:Hide()
    end
end
