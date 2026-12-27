local ADDON, PB = ...

-- Saves the mailbox of the character every time it is open: items, gold, who
-- sent them and when they expire. The items live in char.mail.tabs, like the
-- bank and the bags, so the window, the tooltip and the search read them alike.
local MailScan = {}
PB.MailScan = MailScan

local DAY = 24 * 60 * 60
local WARN = 3 * DAY
local WARN_DELAY = 8       -- seconds after logging in, once the chat is there
local OPEN_DELAY = 1
local CHANGE_DELAY = 0.3
local MAX_ATTACHMENTS = 16

local mailOpen = false
local scanScheduled = false

local function readItems(index, sender, expires, items)
    for attachment = 1, ATTACHMENTS_MAX_RECEIVE or MAX_ATTACHMENTS do
        local ok, name, itemID, icon, count, quality = pcall(GetInboxItem, index, attachment)
        if ok and name and itemID then
            local linkOk, link = pcall(GetInboxItemLink, index, attachment)
            items[#items + 1] = {
                id = itemID,
                name = name,
                count = count,
                link = linkOk and link or nil,
                icon = icon,
                quality = quality,
                sender = sender,
                expires = expires,
            }
        end
    end
end

local function readContents(now)
    local items, cash = {}, {}
    for index = 1, GetInboxNumItems() or 0 do
        local ok, _, _, sender, _, money, cod, daysLeft = pcall(GetInboxHeaderInfo, index)
        if ok then
            local expires = now + (tonumber(daysLeft) or 0) * DAY
            -- Cash on delivery: nothing in that mail belongs to the character yet.
            if (tonumber(cod) or 0) == 0 then readItems(index, sender, expires, items) end
            if (tonumber(money) or 0) > 0 then
                cash[#cash + 1] = { amount = money, sender = sender, expires = expires }
            end
        end
    end
    table.sort(items, function(a, b)
        if a.expires ~= b.expires then return a.expires < b.expires end
        return a.id < b.id
    end)
    return items, cash
end

function MailScan.Scan()
    local char = PB.DB and PB.DB.GetChar(true)
    if not char or type(GetInboxNumItems) ~= "function" then return end
    local now = time()
    local items, cash = readContents(now)
    char.mail = { scanned = now, tabs = { { size = #items, items = items } }, cash = cash }
    PB.FireCallback("MAIL_SCANNED", char)
    return char.mail
end

local function keepAlive(list, now)
    local kept = {}
    for _, entry in ipairs(list or {}) do
        if (entry.expires or 0) > now then kept[#kept + 1] = entry end
    end
    return kept, #kept ~= #(list or {})
end

-- The game deletes or returns expired mail while the character is offline.
function MailScan.Purge()
    if type(PocketBankDB) ~= "table" or type(PocketBankDB.chars) ~= "table" then return end
    local now, changed = time(), false
    for _, char in pairs(PocketBankDB.chars) do
        local mail = char.mail
        if type(mail) == "table" and type(mail.tabs) == "table" and mail.tabs[1] then
            local items, lostItems = keepAlive(mail.tabs[1].items, now)
            local cash, lostCash = keepAlive(mail.cash, now)
            if lostItems or lostCash then
                mail.tabs[1].items, mail.tabs[1].size, mail.cash = items, #items, cash
                changed = true
            end
        end
    end
    if changed then PB.FireCallback("MAIL_SCANNED") end
end

-- Gold waiting in the mailbox and when its first mail expires (nil if empty).
function MailScan.Summary(char)
    local mail = type(char) == "table" and char.mail
    if type(mail) ~= "table" then return 0, nil end
    local money, first = 0, nil
    for _, entry in ipairs(mail.cash or {}) do
        money = money + (entry.amount or 0)
        if not first or entry.expires < first then first = entry.expires end
    end
    for _, item in ipairs(mail.tabs and mail.tabs[1] and mail.tabs[1].items or {}) do
        if not first or item.expires < first then first = item.expires end
    end
    return money, first
end

function MailScan.IsSoon(expires)
    return expires ~= nil and expires - time() <= WARN
end

function MailScan.TimeLeft(expires)
    local days = math.floor((expires - time()) / DAY)
    if days < 1 then return PB.L.LESS_THAN_A_DAY end
    if days == 1 then return PB.L.ONE_DAY end
    return string.format(PB.L.DAYS, days)
end

function MailScan.IsEnabled()
    local settings = type(PocketBankDB) == "table" and PocketBankDB.settings
    return not (type(settings) == "table" and settings.mailAlert == false)
end

-- Characters whose mail is about to expire: { char, key, expires }, first the most urgent.
function MailScan.Expiring()
    local list = {}
    if not MailScan.IsEnabled() then return list end
    local now = time()
    for _, entry in ipairs(PB.DB.ListChars()) do
        local _, first = MailScan.Summary(entry.char)
        if first and first > now and MailScan.IsSoon(first) then
            list[#list + 1] = { char = entry.char, key = entry.key, expires = first }
        end
    end
    table.sort(list, function(a, b)
        if a.expires ~= b.expires then return a.expires < b.expires end
        return a.key < b.key
    end)
    return list
end

function MailScan.ExpiringText(entry)
    local name = entry.char.fullName or entry.char.name or entry.key
    local color = entry.char.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.char.class]
    if color and color.colorStr then name = "|c" .. color.colorStr .. name .. "|r" end
    return string.format(PB.L.MAIL_ALERT, name, MailScan.TimeLeft(entry.expires))
end

local function warn()
    for _, entry in ipairs(MailScan.Expiring()) do
        print("|cffffd100PocketBank:|r " .. MailScan.ExpiringText(entry))
    end
end

local function schedule(delay, onlyWithMail)
    if scanScheduled then return end
    scanScheduled = true
    C_Timer.After(delay, function()
        scanScheduled = false
        if not mailOpen then return end
        -- Right after opening, an empty inbox may just not have arrived yet.
        if onlyWithMail and (GetInboxNumItems() or 0) == 0 then return end
        MailScan.Scan()
    end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("MAIL_SHOW")
frame:RegisterEvent("MAIL_CLOSED")
frame:RegisterEvent("MAIL_INBOX_UPDATE")
frame:SetScript("OnEvent", function(self, event, isInitialLogin)
    if event == "MAIL_SHOW" then
        mailOpen = true
        schedule(OPEN_DELAY, true)
    elseif event == "MAIL_CLOSED" then
        mailOpen = false
    elseif event == "MAIL_INBOX_UPDATE" then
        if mailOpen then schedule(CHANGE_DELAY) end
    else
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        MailScan.Purge()
        if isInitialLogin then C_Timer.After(WARN_DELAY, warn) end
    end
end)
