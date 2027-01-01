local ADDON, PB = ...

local Game = {}
PB.ShoppingGame = Game

local MAIL_SLOTS = 12
local commodity, bids, outgoing = nil, {}, nil
local hooked = {}

local function safe(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function currentKey()
    if not PB.DB then return nil end
    local ok, key = safe(PB.DB.GetCharKey)
    return ok and key or nil
end

local function listed(itemID)
    for _, line in ipairs(PB.Shopping and PB.Shopping.Lines() or {}) do
        if tonumber(line.id) == tonumber(itemID) and (line.missing or 0) > 0 then return true end
    end
    return false
end

function Game.SearchAuction(itemID)
    local frame = AuctionHouseFrame
    local bar = frame and frame.SearchBar
    local box = bar and bar.SearchBox
    if not box or type(box.SetText) ~= "function" or type(bar.StartSearch) ~= "function" then return false end
    local name
    if C_Item and type(C_Item.GetItemNameByID) == "function" then
        local ok, value = safe(C_Item.GetItemNameByID, itemID)
        if ok then name = value end
    end
    local item = PB.Catalog and PB.Catalog.Item(itemID)
    name = name or (item and item.name)
    if not name then return false end
    if not safe(box.SetText, box, name) then return false end
    return safe(bar.StartSearch, bar)
end

local function hook(name, target, method, callback)
    if hooked[name] or type(hooksecurefunc) ~= "function" then return end
    if target then
        if type(target) ~= "table" or type(target[method]) ~= "function" then return end
        hooked[name] = pcall(hooksecurefunc, target, method, callback)
    else
        if type(_G[method]) ~= "function" then return end
        hooked[name] = pcall(hooksecurefunc, method, callback)
    end
end

local function hookPurchases()
    -- Only one commodity purchase can be in flight: a newer one replaces it.
    hook("commodity", C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
        itemID, quantity = tonumber(itemID), tonumber(quantity)
        commodity = nil
        if itemID and quantity and quantity > 0 and listed(itemID) then
            commodity = { itemID = itemID, quantity = quantity }
        end
    end)
    hook("bid", C_AuctionHouse, "PlaceBid", function(auctionID, amount)
        local ok, info = safe(C_AuctionHouse.GetAuctionInfoByID, auctionID)
        if not ok or type(info) ~= "table" then return end
        local itemID = tonumber(info.itemID or (type(info.itemKey) == "table" and info.itemKey.itemID))
        local quantity, buyout = tonumber(info.quantity) or 1, tonumber(info.buyoutAmount)
        if itemID and buyout and tonumber(amount) and tonumber(amount) >= buyout and listed(itemID) then
            bids[auctionID] = { itemID = itemID, quantity = quantity }
        end
    end)
end

local function record(buy)
    if buy then PB.Shopping.RecordBought(buy.itemID, buy.quantity) end
end

local function charFullName(key)
    if not PB.DB then return nil end
    local ok, char = safe(PB.DB.GetCharByKey, key)
    return ok and type(char) == "table" and char.fullName or nil
end

local function bagCount(itemID)
    local key = currentKey()
    if not key then return 0 end
    local ok, char = safe(PB.DB.GetCharByKey, key)
    local total = 0
    if ok and type(char) == "table" and type(char.bags) == "table" then
        for _, tab in ipairs(char.bags.tabs or {}) do
            for _, item in pairs(type(tab.items) == "table" and tab.items or {}) do
                if tonumber(item.id) == tonumber(itemID) then total = total + (tonumber(item.count) or 1) end
            end
        end
    end
    return total
end

-- What this character can post now for a line, not counting what is already on its way.
function Game.Sendable(line)
    if line.forKey == currentKey() then return 0 end
    local wanted = math.max(0, (line.need or 0) - (line.have or 0) - (line.transit or 0))
    return math.min(bagCount(line.id), line.mine or 0, wanted)
end

local function emptySlot()
    for slot = 1, MAIL_SLOTS do
        local ok, has = safe(HasSendMailItem, slot)
        if not ok then return nil end
        if not has then return slot end
    end
end

local function attachedCount(itemID)
    local total = 0
    for slot = 1, MAIL_SLOTS do
        local ok, _, id, _, count = safe(GetSendMailItem, slot)
        if ok and tonumber(id) == tonumber(itemID) then total = total + (tonumber(count) or 1) end
    end
    return total
end

-- Attaches the whole stack in a bag slot, never keeping more than "amount".
local function attach(bag, slot, amount)
    local target = emptySlot()
    if not target then return false end
    if not safe(C_Container.PickupContainerItem, bag, slot) or not safe(ClickSendMailItemButton, target) then
        safe(ClearCursor)
        return false
    end
    local ok, has = safe(HasSendMailItem, target)
    if not ok or not has then safe(ClearCursor); return false end
    local got, _, _, _, count = safe(GetSendMailItem, target)
    if got and (tonumber(count) or 0) > amount then
        safe(ClickSendMailItemButton, target, true)
        return false
    end
    return true
end

local function slotInfo(bag, slot)
    local ok, info = safe(C_Container.GetContainerItemInfo, bag, slot)
    return ok and type(info) == "table" and info or nil
end

local function freeBagSlot()
    for bag = 0, 4 do
        -- Quivers and profession bags do not take every item.
        local typed, _, family = safe(C_Container.GetContainerNumFreeSlots, bag)
        if not typed or (family or 0) == 0 then
            local ok, slots = safe(C_Container.GetContainerNumSlots, bag)
            for slot = 1, (ok and tonumber(slots) or 0) do
                if not slotInfo(bag, slot) then return bag, slot end
            end
        end
    end
end

local preparing = 0

local function chat(text)
    if DEFAULT_CHAT_FRAME then
        safe(DEFAULT_CHAT_FRAME.AddMessage, DEFAULT_CHAT_FRAME, "|cffffd100PocketBank:|r " .. text)
    end
end

-- The mail takes a whole stack even from a split cursor, so a partial amount has to be
-- put in an empty bag slot first and attached once the server has moved it.
local function runJobs(jobs, index, run, complete)
    local job = jobs[index]
    if run ~= preparing then return end
    if not job then
        if not complete then chat(PB.L.SHOPPING_MAIL_PARTIAL) end
        return
    end
    local function nextJob(done) runJobs(jobs, index + 1, run, complete and done) end
    if job.amount >= job.stack then return nextJob(attach(job.bag, job.slot, job.amount)) end
    local bag, slot = freeBagSlot()
    if not bag then chat(PB.L.SHOPPING_MAIL_NOSPACE); return nextJob(false) end
    if not safe(C_Container.SplitContainerItem, job.bag, job.slot, job.amount)
        or not safe(C_Container.PickupContainerItem, bag, slot) then
        safe(ClearCursor)
        return nextJob(false)
    end
    local tries = 0
    local function wait()
        if run ~= preparing then return end
        local info = slotInfo(bag, slot)
        if info and not info.isLocked and tonumber(info.stackCount) == job.amount then
            return nextJob(attach(bag, slot, job.amount))
        end
        tries = tries + 1
        if tries >= 30 or not (C_Timer and C_Timer.After) then return nextJob(false) end
        C_Timer.After(0.1, wait)
    end
    wait()
end

function Game.CancelMail()
    preparing = preparing + 1
end

function Game.PrepareMail(forKey)
    local recipient = charFullName(forKey)
    local current = currentKey()
    if not recipient or not current or forKey == current then return false end
    local nameBox = SendMailNameEditBox
    if not nameBox or type(nameBox.SetText) ~= "function" or type(C_Container) ~= "table" then return false end
    local holding, cursor = safe(CursorHasItem)
    if holding and cursor then return false end
    safe(MailFrameTab_OnClick, nil, 2)
    safe(nameBox.SetText, nameBox, recipient)
    if SendMailSubjectEditBox and type(SendMailSubjectEditBox.GetText) == "function" then
        local got, subject = safe(SendMailSubjectEditBox.GetText, SendMailSubjectEditBox)
        if got and (subject or "") == "" then
            safe(SendMailSubjectEditBox.SetText, SendMailSubjectEditBox, PB.L.SHOPPING_MAIL_SUBJECT)
        end
    end
    local jobs, complete, attached = {}, true, {}
    for _, line in ipairs(PB.Shopping.Lines()) do
        local wanted = line.forKey == forKey and Game.Sendable(line) or 0
        -- What is already in the letter counts, so pressing twice does not send double.
        attached[line.id] = attached[line.id] or attachedCount(line.id)
        local used = math.min(wanted, attached[line.id])
        wanted, attached[line.id] = wanted - used, attached[line.id] - used
        for bag = 0, 5 do
            local ok, slots = safe(C_Container.GetContainerNumSlots, bag)
            for slot = 1, (ok and tonumber(slots) or 0) do
                if wanted <= 0 then break end
                local info = slotInfo(bag, slot)
                if info and tonumber(info.itemID) == line.id and not info.isLocked then
                    local stack = tonumber(info.stackCount) or 1
                    local amount = math.min(wanted, stack)
                    jobs[#jobs + 1] = { bag = bag, slot = slot, amount = amount, stack = stack }
                    wanted = wanted - amount
                end
            end
        end
        if wanted > 0 then complete = false end
    end
    preparing = preparing + 1
    runJobs(jobs, 1, preparing, complete)
    return true
end

local function recipientKey(name)
    if type(name) ~= "string" then return nil end
    name = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
    local ok, chars = safe(PB.DB and PB.DB.ListChars)
    for _, saved in ipairs(ok and chars or {}) do
        local full = charFullName(saved.key)
        if saved.key ~= currentKey() and full and full:lower() == name then return saved.key end
    end
end

-- Reads what is really attached, so mail filled in by hand counts as well.
local function onSendMail(recipient)
    outgoing = nil
    local key = recipientKey(recipient)
    if not key then return end
    local items = {}
    for slot = 1, MAIL_SLOTS do
        local ok, _, itemID, _, count = safe(GetSendMailItem, slot)
        if ok and tonumber(itemID) then items[#items + 1] = { id = tonumber(itemID), count = tonumber(count) or 1 } end
    end
    outgoing = { key = key, items = items }
end

local function recordMailSent()
    local mail = outgoing
    outgoing = nil
    if not mail then return end
    local wanted = {}
    for _, line in ipairs(PB.Shopping.Lines()) do
        if line.forKey == mail.key then wanted[line.id] = true end
    end
    for _, item in ipairs(mail.items) do
        if wanted[item.id] then PB.Shopping.RecordSent(mail.key, item.id, item.count) end
    end
end

local function scanRecipes()
    for _, blocked in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
        local ok, value = safe((C_TradeSkillUI and C_TradeSkillUI[blocked]) or _G[blocked])
        if ok and value then return end
    end
    if not C_TradeSkillUI or type(C_TradeSkillUI.GetAllRecipeIDs) ~= "function" then return end
    local ok, ids = safe(C_TradeSkillUI.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" then return end
    if not PB.DB then return end
    local charOk, char = safe(PB.DB.GetChar, true)
    if not charOk or type(char) ~= "table" then return end
    char.recipes = type(char.recipes) == "table" and char.recipes or {}
    for _, id in ipairs(ids) do
        local got, info = safe(C_TradeSkillUI.GetRecipeInfo, id)
        if got and type(info) == "table" and info.learned then char.recipes[id] = true end
    end
end

local function searchFocused()
    local view = PB.UI and PB.UI.ShoppingView
    local box = view and view.controls and view.controls.search
    if not box then return false end
    local ok, focused = safe(box.HasFocus, box)
    return ok and focused and true or false
end

local function onInsertLink(link)
    local shifted, isShift = safe(IsShiftKeyDown)
    if not shifted or not isShift or type(link) ~= "string" or not searchFocused() then return end
    local itemID = tonumber(link:match("|?Hitem:(%d+)") or link:match("^item:(%d+)"))
    if itemID then PB.Shopping.Add("item", itemID, 1, currentKey()); return end
    local spellID = tonumber(link:match("enchant:(%d+)"))
    if spellID then PB.Shopping.Add("recipe", spellID, 1, currentKey()) end
end

local function hookLinks()
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.InsertLink) == "function" then
        hook("link", ChatFrameUtil, "InsertLink", onInsertLink)
    else
        hook("link", nil, "ChatEdit_InsertLink", onInsertLink)
    end
end

local professionButton
local function addProfessionButton()
    local form = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    if not form or professionButton then return end
    local ok, button = pcall(CreateFrame, "Button", nil, form, "UIPanelButtonTemplate")
    if not ok or not button then return end
    professionButton = button
    button:SetSize(110, 22); button:SetText(PB.L.SHOPPING_ADD_LIST)
    button:SetPoint("BOTTOMRIGHT", form, "BOTTOMRIGHT", -8, 8)
    button:SetScript("OnClick", function()
        local got, info = safe(form.GetRecipeInfo, form)
        local spellID = got and type(info) == "table" and tonumber(info.recipeID)
        if not spellID or not PB.Catalog or not PB.Catalog.Recipe(spellID) then return end
        local choices = { 1, 2, 5, 10, 20 }
        if MenuUtil and type(MenuUtil.CreateContextMenu) == "function" then
            safe(MenuUtil.CreateContextMenu, button, function(_, root)
                for _, quantity in ipairs(choices) do
                    root:CreateButton(tostring(quantity), function()
                        PB.Shopping.Add("recipe", spellID, quantity, currentKey())
                    end)
                end
            end)
        else PB.Shopping.Add("recipe", spellID, 1, currentKey()) end
    end)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(PB.L.SHOPPING_ADD_LIST)
        GameTooltip:AddLine(PB.L.ADDON_TOOLTIP, .7, .7, .7); GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local frame = CreateFrame("Frame")
Game.frame = frame
for _, event in ipairs({ "ADDON_LOADED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "COMMODITY_PURCHASE_SUCCEEDED",
    "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "MAIL_SHOW", "MAIL_CLOSED", "MAIL_SEND_SUCCESS",
    "MAIL_FAILED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "UNIT_SPELLCAST_SUCCEEDED" }) do
    pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local loaded = ...
        hookPurchases(); hookLinks()
        hook("mail", nil, "SendMail", onSendMail)
        if loaded == "Blizzard_Professions" or loaded == ADDON then addProfessionButton() end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        local buy = commodity
        commodity = nil
        record(buy)
    elseif event == "COMMODITY_PURCHASE_FAILED" then commodity = nil
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        local auctionID = ...
        if auctionID then
            record(bids[auctionID])
            bids[auctionID] = nil
        end
    elseif event == "MAIL_CLOSED" then Game.CancelMail()
    elseif event == "MAIL_SEND_SUCCESS" then recordMailSent()
    elseif event == "MAIL_FAILED" then outgoing = nil
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
        addProfessionButton()
        scanRecipes()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit == "player" and PB.Catalog and PB.Catalog.Recipe(spellID) then PB.Shopping.RecordCrafted(spellID) end
    else
        if event == "AUCTION_HOUSE_CLOSED" then commodity, bids = nil, {} end
        if PB.UI and PB.UI.ShoppingPanel then PB.UI.ShoppingPanel:Event(event) end
    end
end)
