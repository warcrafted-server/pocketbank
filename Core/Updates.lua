local ADDON, PB = ...

-- Tells the player that a newer version exists. Addons cannot reach the internet, so the copies of
-- the addon tell each other their version through hidden addon messages: guild, group and players
-- nearby. Only the addon name and its version travel, never in combat nor inside instances.
local Updates = {}
PB.Updates = Updates

local PREFIX = "CampfireVer" -- shared by every Campfire addon; each one only reads its own name
local NAME = (ADDON:gsub("Dev$", ""))
local FIRST_MIN, FIRST_MAX = 15, 45   -- seconds after entering the world
local REPLY_MIN, REPLY_MAX = 3, 12    -- random, so only one of the players nearby answers
local GAP, REPLY_GAP = 120, 20        -- seconds between two messages on the same channel
local ROUND = 600                     -- seconds between two announcements
local FORGET = 14 * 24 * 60 * 60      -- a version nobody has mentioned for this long is dropped

local own                             -- { major, minor, patch }, nil in development copies
local lastSent, lastEqual, refused, replying = {}, {}, {}, {}
local groupSize = 0

local function parse(text)
    if type(text) ~= "string" then return nil end
    local a, b, c = text:match("^v?(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)$")
    if not a then return nil end
    return { tonumber(a), tonumber(b), tonumber(c) }
end

local function compare(a, b)
    for i = 1, 3 do
        if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1 end
    end
    return 0
end

local function toText(version)
    return table.concat(version, ".")
end

local function settings()
    if type(PocketBankDB) ~= "table" then return nil end
    if type(PocketBankDB.settings) ~= "table" then PocketBankDB.settings = {} end
    return PocketBankDB.settings
end

function Updates.IsEnabled()
    local store = settings()
    return not (store and store.updates == false)
end

function Updates.SetEnabled(value)
    local store = settings()
    if not store then return end
    store.updates = value and true or false
    PB.FireCallback("UPDATE_CHANGED")
end

-- The newer version other players are using, or nil.
function Updates.Available()
    local store = settings()
    local known = store and store.newVersion
    if not own or not Updates.IsEnabled() or type(known) ~= "table" then return nil end
    local version = parse(known.version)
    if not version or compare(version, own) <= 0 or time() - (tonumber(known.at) or 0) > FORGET then
        store.newVersion = nil
        return nil
    end
    return known.version
end

local function blocked()
    return InCombatLockdown() or IsInInstance()
        or (C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown())
end

local function groupChannel()
    if not IsInGroup() then return nil end
    return IsInRaid() and "RAID" or "PARTY"
end

local function send(channel, gap)
    if not own or not channel or refused[channel] or not Updates.IsEnabled() or blocked() then return end
    if channel == "GUILD" and not IsInGuild() then return end
    if (channel == "PARTY" or channel == "RAID") and groupChannel() ~= channel then return end
    local now = GetTime()
    if lastSent[channel] and now - lastSent[channel] < (gap or GAP) then return end
    lastSent[channel] = now
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, NAME .. " " .. toText(own), channel)
    local results = Enum and Enum.SendAddonMessageResult
    if not ok or (results and result == results.InvalidChatType) then refused[channel] = true end
    Updates.lastResult = Updates.lastResult or {}
    Updates.lastResult[channel] = ok and result or "error"
end

local function announce()
    send("GUILD")
    send(groupChannel())
    send("YELL")
end

local function reply(channel)
    if replying[channel] then return end
    replying[channel] = true
    local heard = GetTime()
    C_Timer.After(math.random(REPLY_MIN, REPLY_MAX), function()
        replying[channel] = nil
        if lastEqual[channel] and lastEqual[channel] >= heard then return end
        send(channel, REPLY_GAP)
    end)
end

local function onMessage(prefix, text, channel)
    if issecretvalue and (issecretvalue(prefix) or issecretvalue(text) or issecretvalue(channel)) then return end
    if prefix ~= PREFIX or not own or type(text) ~= "string" then return end
    local name, number = text:match("^(%S+) (%S+)$")
    local version = name == NAME and parse(number)
    if not version then return end
    local order = compare(version, own)
    if order >= 0 then lastEqual[channel] = GetTime() end
    if order < 0 then
        if channel == "GUILD" or channel == "YELL" or channel == groupChannel() then reply(channel) end
        return
    end
    -- Anybody can send a made-up number: an impossible jump is ignored.
    if order == 0 or version[1] > own[1] + 1 then return end
    local store = settings()
    if not store then return end
    local before = Updates.Available()
    local known = before and parse(before)
    if known and compare(version, known) < 0 then return end
    store.newVersion = { version = toText(version), at = time() }
    if store.newVersion.version ~= before then PB.FireCallback("UPDATE_CHANGED") end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "CHAT_MSG_ADDON" then
        onMessage(...)
    elseif event == "GROUP_ROSTER_UPDATE" then
        local size = GetNumGroupMembers() or 0
        if size > groupSize then
            C_Timer.After(math.random(REPLY_MIN, REPLY_MAX), function() send(groupChannel()) end)
        end
        groupSize = size
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        local get = C_AddOns and C_AddOns.GetAddOnMetadata
        own = parse(get and get(ADDON, "Version"))
        if not own or not (C_ChatInfo and C_ChatInfo.SendAddonMessage and C_ChatInfo.RegisterAddonMessagePrefix) then
            own = nil
            return
        end
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
        groupSize = GetNumGroupMembers() or 0
        self:RegisterEvent("CHAT_MSG_ADDON")
        self:RegisterEvent("GROUP_ROSTER_UPDATE")
        C_Timer.After(math.random(FIRST_MIN, FIRST_MAX), announce)
        C_Timer.NewTicker(ROUND, announce)
        PB.FireCallback("UPDATE_CHANGED")
    end
end)
