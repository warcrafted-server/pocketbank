local ADDON, PB = ...

local Catalog = {}
PB.Catalog = Catalog

local parsed
local useSpanish

local function normalize(text)
    text = text or ""
    local accents = {
        ["á"] = "a", ["Á"] = "a", ["é"] = "e", ["É"] = "e", ["í"] = "i", ["Í"] = "i",
        ["ó"] = "o", ["Ó"] = "o", ["ú"] = "u", ["Ú"] = "u", ["ü"] = "u", ["Ü"] = "u",
        ["ñ"] = "n", ["Ñ"] = "n",
    }
    for from, to in pairs(accents) do text = string.gsub(text, from, to) end
    return string.lower(text)
end

-- Normalizar nueve mil nombres en cada tecla se nota: se hace una vez por nombre.
local normalized = {}
local function searchKey(name)
    local key = normalized[name]
    if not key then key = normalize(name); normalized[name] = key end
    return key
end

local function split(line, delimiter)
    local out = {}
    for part in string.gmatch(line .. delimiter, "(.-)" .. delimiter) do out[#out + 1] = part end
    return out
end

local function localeName(es, en)
    return useSpanish and (es ~= "" and es or en) or (en ~= "" and en or es)
end

local function parse()
    if parsed then return parsed end
    parsed = { items = {}, recipes = {}, byProduct = {}, usedIn = {}, sold = {} }
    local locale = type(GetLocale) == "function" and GetLocale() or "enUS"
    useSpanish = locale == "esES" or locale == "esMX"
    local data = PB.CatalogData or {}
    for line in string.gmatch(data.items or "", "[^\n]+") do
        local fields = split(line, "\t")
        local id = tonumber(fields[1])
        if id then parsed.items[id] = { id = id, name = localeName(fields[2] or "", fields[3] or "") } end
    end
    parsed.professions = data.professions or {}
    for id in string.gmatch(data.vendor or "", "%d+") do parsed.sold[tonumber(id)] = true end
    for line in string.gmatch(data.recipes or "", "[^\n]+") do
        local fields = split(line, "\t")
        local id = tonumber(fields[1])
        if id then
            local professionID = tonumber(fields[4]) or 0
            local profession = parsed.professions[professionID]
            local recipe = {
                id = id, product = tonumber(fields[2]) or 0, yield = math.max(1, tonumber(fields[3]) or 1),
                professionID = professionID,
                profession = profession and localeName(profession[1], profession[2]) or nil,
                name = localeName(fields[5] or "", fields[6] or ""),
                reagents = {},
            }
            local known = true
            for pair in string.gmatch(fields[7] or "", "[^,]+") do
                local item, count = string.match(pair, "^(%d+):(%d+)$")
                if item then
                    item = tonumber(item)
                    recipe.reagents[#recipe.reagents + 1] = { id = item, count = tonumber(count) }
                    known = known and parsed.items[item] ~= nil
                end
            end
            -- A reagent without a name is not in this client, so the recipe cannot be shopped for.
            if known then
                parsed.recipes[id] = recipe
                for _, reagent in ipairs(recipe.reagents) do
                    parsed.usedIn[reagent.id] = (parsed.usedIn[reagent.id] or 0) + 1
                end
                if recipe.product > 0 then
                    local list = parsed.byProduct[recipe.product] or {}
                    parsed.byProduct[recipe.product] = list
                    list[#list + 1] = recipe
                end
            end
        end
    end
    return parsed
end

function Catalog.Item(itemID)
    return parse().items[tonumber(itemID)]
end

function Catalog.Recipe(spellID)
    return parse().recipes[tonumber(spellID)]
end

function Catalog.RecipesFor(itemID)
    return parse().byProduct[tonumber(itemID)] or {}
end

function Catalog.UsedIn(itemID)
    return parse().usedIn[tonumber(itemID)] or 0
end

function Catalog.Sold(itemID)
    return parse().sold[tonumber(itemID)] == true
end

-- Display name of a profession, or nil when the catalogue has no recipe of it.
function Catalog.Profession(professionID)
    local names = parse().professions[professionID]
    return names and localeName(names[1], names[2]) or nil
end

-- filter: nil for everything, a profession ID, or "materials".
function Catalog.Search(text, limit, filter)
    text = type(text) == "string" and string.gsub(text, "^%s*(.-)%s*$", "%1") or ""
    if text == "" and not filter then return {}, 0 end
    local needle = normalize(text)
    local words = {}
    for word in string.gmatch(needle, "%S+") do words[#words + 1] = word end
    limit = math.max(0, math.floor(tonumber(limit) or 30))
    local matches = {}
    local function consider(kind, id, name, profession)
        local key = searchKey(name)
        for _, word in ipairs(words) do
            if not string.find(key, word, 1, true) then return end
        end
        matches[#matches + 1] = { kind = kind, id = id, name = name, profession = profession,
                                  key = key,
                                  starts = string.sub(key, 1, #needle) == needle }
    end
    local data = parse()
    if filter ~= "materials" then
        for id, recipe in pairs(data.recipes) do
            if not filter or recipe.professionID == filter then consider("recipe", id, recipe.name, recipe.profession) end
        end
    end
    for id, item in pairs(data.items) do
        -- A crafted product that nothing else consumes is already listed as its recipe.
        if filter == "materials" and data.usedIn[id] or not filter and (data.usedIn[id] or not data.byProduct[id]) then
            consider("item", id, item.name)
        end
    end
    table.sort(matches, function(a, b)
        if a.starts ~= b.starts then return a.starts end
        if a.key ~= b.key then return a.key < b.key end
        if a.kind ~= b.kind then return a.kind == "recipe" end
        return a.id < b.id
    end)
    local total = #matches
    for i = #matches, limit + 1, -1 do matches[i] = nil end
    for _, match in ipairs(matches) do match.starts, match.key = nil, nil end
    return matches, total
end
