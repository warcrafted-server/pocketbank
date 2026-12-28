local _, PB = ...

-- Rested experience of every character. The client only tells it for the one
-- being played, so the last values are saved and the time away is added with
-- the game's own rates: 5% of a level every 8 hours in an inn or a city, four
-- times slower anywhere else, up to a level and a half.
local Rest = {}
PB.Rest = Rest

Rest.CAP = 1.5
local INN_RATE = 0.05 / (8 * 3600)
local OUTSIDE_RATE = INN_RATE / 4

local function atTopLevel()
    if type(IsPlayerAtEffectiveMaxLevel) == "function" then return IsPlayerAtEffectiveMaxLevel() and true or false end
    return type(GetMaxPlayerLevel) == "function" and UnitLevel("player") >= GetMaxPlayerLevel()
end

function Rest.Save(event)
    local char = PB.DB.GetChar(event ~= "PLAYER_LOGOUT")
    if not char then return end
    -- The client answers with zeros while logging out: only the time counts.
    if event == "PLAYER_LOGOUT" then
        if char.rest then char.rest.at = time() end
        return
    end
    local needed = UnitXPMax("player") or 0
    local top = atTopLevel()
    if needed <= 0 and not top then return end
    char.level = UnitLevel("player")
    char.rest = {
        at = time(),
        top = top or nil,
        xp = needed > 0 and (UnitXP("player") or 0) / needed or 0,
        rested = needed > 0 and (GetXPExhaustion() or 0) / needed or 0,
        inn = IsResting() and true or false,
    }
    PB.FireCallback("REST_CHANGED")
end

-- { rested, xp, inn, top, full }: rested in levels (0 to 1.5) and full, the
-- seconds left to reach the cap. nil if the character has never been saved.
function Rest.Of(char)
    local saved = type(char) == "table" and char.rest
    if type(saved) ~= "table" then return nil end
    if saved.top then return { top = true, rested = 0, xp = 0 } end
    local rate = saved.inn and INN_RATE or OUTSIDE_RATE
    local rested = tonumber(saved.rested) or 0
    if char.guid ~= PB.DB.GetCharKey() and rested < Rest.CAP then
        rested = math.min(Rest.CAP, rested + math.max(0, time() - (tonumber(saved.at) or time())) * rate)
    end
    return { rested = rested, xp = tonumber(saved.xp) or 0, inn = saved.inn, full = math.max(0, Rest.CAP - rested) / rate }
end

-- Every character, the most rested first; then the ones at the top level and
-- the ones without data.
function Rest.List()
    local list = PB.DB.ListChars()
    local order = {}
    for index, entry in ipairs(list) do
        entry.rest = Rest.Of(entry.char)
        order[entry.key] = index
    end
    local function group(entry) return not entry.rest and 3 or entry.rest.top and 2 or 1 end
    table.sort(list, function(a, b)
        if group(a) ~= group(b) then return group(a) < group(b) end
        if group(a) == 1 and a.rest.rested ~= b.rest.rested then return a.rest.rested > b.rest.rested end
        return order[a.key] < order[b.key]
    end)
    return list
end

function Rest.Percent(rest)
    return math.floor(rest.rested * 100 + 0.5)
end

local frame = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_UPDATE_RESTING",
    "PLAYER_LEVEL_UP", "PLAYER_LOGOUT" }) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event) Rest.Save(event) end)
