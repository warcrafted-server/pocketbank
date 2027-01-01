local ADDON, PB = ...

local Shopping = {}
PB.Shopping = Shopping

local undoStack = {}

local function store()
    if type(PocketBankDB) ~= "table" then
        if PB.DB and PB.DB.Init then PB.DB.Init() else PocketBankDB = {} end
    end
    local db = PocketBankDB.shopping
    if type(db) ~= "table" then db = {}; PocketBankDB.shopping = db end
    db.nextID = tonumber(db.nextID) or 1
    if type(db.entries) ~= "table" then db.entries = {} end
    if type(db.transit) ~= "table" then db.transit = {} end
    if type(db.bought) ~= "table" then db.bought = {} end
    if type(db.source) ~= "table" then db.source = {} end
    return db
end

local function changed()
    PB.FireCallback("SHOPPING_CHANGED")
end

local function currentKey()
    return PB.DB and PB.DB.GetCharKey and PB.DB.GetCharKey() or nil
end

local function find(id)
    for index, entry in ipairs(store().entries) do
        if entry.id == id then return entry, index end
    end
end

local function copyEntry(entry)
    local copy = {}
    for key, value in pairs(entry) do
        if key == "parts" then
            local parts = {}
            for itemID, spellID in pairs(value or {}) do parts[itemID] = spellID end
            copy.parts = parts
        else copy[key] = value end
    end
    return copy
end

function Shopping.Add(kind, ref, qty, forKey)
    if (kind ~= "recipe" and kind ~= "item") or not tonumber(ref) or not tonumber(qty) or tonumber(qty) < 1 then return nil end
    ref, qty = tonumber(ref), math.floor(tonumber(qty))
    if kind == "recipe" and (not PB.Catalog or not PB.Catalog.Recipe(ref)) then return nil end
    if kind == "item" and PB.Catalog and not PB.Catalog.Item(ref) then return nil end
    for _, entry in ipairs(store().entries) do
        if entry.kind == kind and entry.ref == ref and entry.forKey == forKey then
            entry.qty = entry.qty + qty
            changed()
            return entry.id
        end
    end
    local db = store()
    local entry = { id = db.nextID, kind = kind, ref = ref, qty = qty, made = 0, forKey = forKey, parts = {} }
    db.nextID = db.nextID + 1
    db.entries[#db.entries + 1] = entry
    changed()
    return entry.id
end

function Shopping.SetQty(id, qty)
    local entry = find(id)
    qty = tonumber(qty)
    if not entry or not qty or qty < 1 then return false end
    qty = math.floor(qty)
    if entry.qty == qty then return false end
    entry.qty = qty
    changed()
    return true
end

function Shopping.SetFor(id, forKey)
    local entry = find(id)
    if not entry or entry.forKey == forKey then return false end
    entry.forKey = forKey
    changed()
    return true
end

function Shopping.Remove(id)
    local entries = store().entries
    for index, entry in ipairs(entries) do
        if entry.id == id then
            undoStack[#undoStack + 1] = { { index = index, entry = copyEntry(entry) } }
            table.remove(entries, index)
            changed()
            return true
        end
    end
    return false
end

function Shopping.Undo()
    local batch = table.remove(undoStack)
    if not batch then return false end
    local entries = store().entries
    table.sort(batch, function(a, b) return a.index < b.index end)
    for _, saved in ipairs(batch) do table.insert(entries, math.min(saved.index, #entries + 1), copyEntry(saved.entry)) end
    changed()
    return true
end

function Shopping.CanUndo()
    return #undoStack > 0
end

function Shopping.ClearDone()
    local entries = store().entries
    local removed, kept = {}, {}
    for index, entry in ipairs(entries) do
        if Shopping.EntryStatus(entry) == "done" then removed[#removed + 1] = { index = index, entry = copyEntry(entry) }
        else kept[#kept + 1] = entry end
    end
    if #removed == 0 then return false end
    store().entries = kept
    undoStack[#undoStack + 1] = removed
    changed()
    return true
end

function Shopping.List()
    return store().entries
end

function Shopping.SetPart(id, itemID, spellID)
    local entry = find(id)
    if not entry then return false end
    itemID = tonumber(itemID)
    if not itemID then return false end
    if spellID ~= nil then
        spellID = tonumber(spellID)
        if not spellID or not PB.Catalog or not PB.Catalog.Recipe(spellID) then return false end
        if entry.parts[itemID] == spellID then return false end
        entry.parts[itemID] = spellID
    else
        if not entry.parts[itemID] then return false end
        entry.parts[itemID] = nil
    end
    changed()
    return true
end

-- Where the player wants to buy an item ("ah" or "vendor"), the same for every product.
function Shopping.Source(itemID)
    return store().source[itemID] or (PB.Catalog and PB.Catalog.Sold(itemID) and "vendor" or "ah")
end

function Shopping.SetSource(itemID, source)
    itemID = tonumber(itemID)
    if not itemID or (source ~= "ah" and source ~= "vendor") or Shopping.Source(itemID) == source then return false end
    store().source[itemID] = source
    changed()
    return true
end

local function addMaterial(out, id, amount)
    out[id] = (out[id] or 0) + amount
end

local function expandItem(itemID, amount, parts, out, path)
    local spellID = parts and parts[itemID]
    local recipe = spellID and PB.Catalog and PB.Catalog.Recipe(spellID)
    if not recipe or path[spellID] then addMaterial(out, itemID, amount); return end
    path[spellID] = true
    local crafts = math.ceil(amount / recipe.yield)
    for _, reagent in ipairs(recipe.reagents) do
        expandItem(reagent.id, reagent.count * crafts, parts, out, path)
    end
    path[spellID] = nil
end

function Shopping.Materials(entry)
    local out = {}
    if type(entry) ~= "table" then return out end
    if entry.kind == "item" then
        local remaining = math.max(0, (tonumber(entry.qty) or 0) - (tonumber(entry.made) or 0))
        if remaining > 0 then out[entry.ref] = remaining end
    elseif entry.kind == "recipe" then
        local recipe = PB.Catalog and PB.Catalog.Recipe(entry.ref)
        local remaining = math.max(0, (tonumber(entry.qty) or 0) - (tonumber(entry.made) or 0))
        if recipe and remaining > 0 then
            local crafts = math.ceil(remaining / recipe.yield)
            for _, reagent in ipairs(recipe.reagents) do expandItem(reagent.id, reagent.count * crafts, entry.parts, out, {}) end
        end
    end
    local list = {}
    for id, count in pairs(out) do list[#list + 1] = { id = id, count = count } end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function tabsCount(char, field, itemID)
    local total = 0
    local container = char and char[field]
    for _, tab in ipairs(type(container) == "table" and container.tabs or {}) do
        for _, item in pairs(type(tab.items) == "table" and tab.items or {}) do
            if tonumber(item.id) == itemID then total = total + (tonumber(item.count) or 1) end
        end
    end
    return total
end

local function inventory(key, itemID)
    local char = PB.DB and PB.DB.GetCharByKey and PB.DB.GetCharByKey(key)
    return char, tabsCount(char, "bank", itemID), tabsCount(char, "bags", itemID), tabsCount(char, "mail", itemID)
end

local function pending(map, key, itemID)
    local items = map and map[key]
    return type(items) == "table" and (tonumber(items[itemID]) or 0) or 0
end

function Shopping.Lines()
    local demands, order = {}, {}
    for _, entry in ipairs(store().entries) do
        for _, material in ipairs(Shopping.Materials(entry)) do
            local composite = tostring(material.id) .. "\0" .. tostring(entry.forKey or "")
            local line = demands[composite]
            if not line then
                line = { id = material.id, forKey = entry.forKey, source = Shopping.Source(material.id), need = 0,
                    sources = {}, order = #order + 1 }
                demands[composite] = line
                order[#order + 1] = line
            end
            line.need = line.need + material.count
            local source = entry.kind == "recipe" and PB.Catalog.Recipe(entry.ref) or PB.Catalog.Item(entry.ref)
            line.sources[#line.sources + 1] = { entryID = entry.id,
                name = source and source.name or tostring(entry.ref),
                count = material.count }
        end
    end
    local used, lines = {}, {}
    local function take(key, itemID, category, amount, wanted)
        local k = tostring(key) .. "\0" .. itemID .. "\0" .. category
        local available = (used[k] and used[k].available) or amount
        local result = math.min(wanted or amount, available)
        used[k] = { available = available - result }
        return result
    end
    local current = currentKey()
    for _, line in ipairs(order) do
        local _, bank, bags, mail = inventory(line.forKey, line.id)
        -- Lo comprado cuenta lo compre quien lo compre, para no comprarlo dos veces.
        local bought = 0
        for key in pairs(store().bought) do bought = bought + pending(store().bought, key, line.id) end
        local transit = pending(store().transit, line.forKey, line.id)
        local have = take(line.forKey, line.id, "bank", bank, math.min(bank, line.need))
        have = have + take(line.forKey, line.id, "bags", bags, math.max(0, math.min(bags, line.need - have)))
        have = have + take(line.forKey, line.id, "mail", mail, math.max(0, math.min(mail, line.need - have)))
        local mine = 0
        if current and current ~= line.forKey then
            local _, _, currentBags, currentMail = inventory(current, line.id)
            mine = take(current, line.id, "bags", currentBags, math.min(currentBags, math.max(0, line.need - have)))
            mine = mine + take(current, line.id, "mail", currentMail, math.min(currentMail, math.max(0, line.need - have - mine)))
        end
        bought = take("*", line.id, "bought", bought, math.min(bought, math.max(0, line.need - have - mine)))
        transit = math.min(transit, line.need)
        local missing = math.max(0, line.need - have - mine - bought - transit)
        local elsewhere = {}
        for _, saved in ipairs(PB.DB and PB.DB.ListChars and PB.DB.ListChars() or {}) do
            if saved.key ~= line.forKey and saved.key ~= current then
                local _, otherBank, otherBags = inventory(saved.key, line.id)
                local count = otherBank + otherBags
                if count > 0 then elsewhere[#elsewhere + 1] = { key = saved.key, count = count } end
            end
        end
        line.have, line.mine, line.bought, line.transit, line.missing, line.elsewhere = have, mine, bought, transit, missing, elsewhere
        lines[#lines + 1] = line
    end
    for _, line in ipairs(lines) do line.order = nil end
    return lines
end

function Shopping.EntryStatus(entry)
    if not entry then return "missing" end
    if entry.kind == "recipe" and (tonumber(entry.made) or 0) >= (tonumber(entry.qty) or 0) then return "done" end
    if entry.kind == "item" then
        local _, bank, bags, mail = inventory(entry.forKey, entry.ref)
        if bank + bags + mail >= (tonumber(entry.qty) or 0) then return "done" end
    end
    for _, material in ipairs(Shopping.Materials(entry)) do
        local _, bank, bags, mail = inventory(entry.forKey, material.id)
        if bank + bags + mail < material.count then return "missing" end
    end
    return "ready"
end

function Shopping.RecordBought(itemID, amount)
    itemID, amount = tonumber(itemID), tonumber(amount)
    local key = currentKey()
    if not itemID or not amount or amount < 1 or not key then return false end
    local db = store()
    db.bought[key] = db.bought[key] or {}
    db.bought[key][itemID] = (tonumber(db.bought[key][itemID]) or 0) + math.floor(amount)
    changed()
    return true
end

function Shopping.RecordSent(forKey, itemID, amount)
    itemID, amount = tonumber(itemID), tonumber(amount)
    if forKey == nil or not itemID or not amount or amount < 1 then return false end
    local db = store()
    db.transit[forKey] = db.transit[forKey] or {}
    db.transit[forKey][itemID] = (tonumber(db.transit[forKey][itemID]) or 0) + math.floor(amount)
    changed()
    return true
end

function Shopping.RecordCrafted(spellID)
    spellID = tonumber(spellID)
    local recipe, key = PB.Catalog and PB.Catalog.Recipe(spellID), currentKey()
    if not recipe or not key then return false end
    local recorded = false
    for _, entry in ipairs(store().entries) do
        if entry.kind == "recipe" and entry.ref == spellID and entry.forKey == key and entry.made < entry.qty then
            entry.made = math.min(entry.qty, entry.made + recipe.yield)
            recorded = true
        end
    end
    if recorded then changed() end
    return recorded
end

local function onMailScanned()
    local key, db = currentKey(), store()
    if not key then return end
    local changedAny = db.bought[key] ~= nil or db.transit[key] ~= nil
    db.bought[key], db.transit[key] = nil, nil
    if changedAny then changed() end
end

PB.RegisterCallback("MAIL_SCANNED", onMailScanned)
PB.RegisterCallback("CHAR_DELETED", function(key)
    local entries, removed = {}, false
    for _, entry in ipairs(store().entries) do
        if entry.forKey == key then removed = true else entries[#entries + 1] = entry end
    end
    if removed then store().entries = entries; changed() end
end)
