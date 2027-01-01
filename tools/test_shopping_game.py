"""Simulated-client checks for auction, mail and floating shopping panel integration."""

import sys

from test_window import boot, check, failures


def main():
    lua = boot()
    lua.execute("PocketBankDB = nil; PB_NS.DB.Init(); PB_NS.DB.SaveCharMeta()")
    current = lua.eval("PB_NS.DB.GetCharKey()")
    lua.execute("""
        PocketBankDB.chars['Player-2'] = { name = 'Alt', fullName = 'Alt Two', class = 'MAGE' }
        PB_NS.Shopping.Add('item', 2319, 3, 'Player-2')
        C_AuctionHouse = {
            ConfirmCommoditiesPurchase = function() end,
            PlaceBid = function() end,
            GetAuctionInfoByID = function() return { itemID = 2319, quantity = 2, buyoutAmount = 50 } end,
        }
        HOOKS = {}
        hooksecurefunc = function(target, method, callback)
            if type(target) == 'string' then callback = method end
            HOOKS[#HOOKS + 1] = callback
        end
        PB_NS.ShoppingGame.frame.scripts.OnEvent(PB_NS.ShoppingGame.frame, 'ADDON_LOADED', 'Blizzard_AuctionHouseUI')
        HOOKS[1](2319, 2)
        PB_NS.ShoppingGame.frame.scripts.OnEvent(PB_NS.ShoppingGame.frame, 'COMMODITY_PURCHASE_SUCCEEDED', 2319, 2)
    """)
    check(lua.eval("PocketBankDB.shopping.bought['" + current + "'][2319]") == 2,
          "a listed commodity purchase records after server success")
    lua.execute("PB_NS.ShoppingGame.frame.scripts.OnEvent(PB_NS.ShoppingGame.frame, 'COMMODITY_PURCHASE_SUCCEEDED', 2319, 2)")
    check(lua.eval("PocketBankDB.shopping.bought['" + current + "'][2319]") == 2,
          "the same purchase confirmation is not recorded twice")

    lua.execute("HOOKS[1](2320, 1); PB_NS.ShoppingGame.frame.scripts.OnEvent(PB_NS.ShoppingGame.frame, 'COMMODITY_PURCHASE_SUCCEEDED', 2320, 1)")
    check(lua.eval("PocketBankDB.shopping.bought['" + current + "'][2320] == nil") is True,
          "purchase results for items not on a missing shopping line are ignored")

    lua.execute("""
        local char = PocketBankDB.chars['Player-2']
        char.bank = { tabs = {} }
        char.bags = { tabs = {} }
        local mine = PB_NS.DB.GetChar(true)
        mine.bags = { tabs = { { items = { [1] = { id = 2319, count = 2 } } } } }
        C_Container = {
            GetContainerNumSlots = function() return 1 end,
            GetContainerItemInfo = function(bag, slot)
                if bag == 0 then return { itemID = 2319, stackCount = 2 } end
            end,
            PickupContainerItem = function() CURSOR = 2 end,
            SplitContainerItem = function(_, _, amount) CURSOR = amount end,
        }
        ATTACHED, SENT, SENDS = {}, {}, 0
        SendMailNameEditBox = CreateFrame('EditBox')
        SendMailNameEditBox.GetText = function(self) return self.text end
        SendMailNameEditBox.SetText = function(self, text) self.text = text end
        SendMailSubjectEditBox = CreateFrame('EditBox')
        SendMailSubjectEditBox.GetText = function(self) return self.text or '' end
        SendMailSubjectEditBox.SetText = function(self, text) self.text = text end
        ClickSendMailItemButton = function(slot) ATTACHED[slot] = CURSOR end
        HasSendMailItem = function(slot) return ATTACHED[slot] ~= nil end
        GetSendMailItem = function(slot)
            if ATTACHED[slot] then return 'Leather', 2319, 1, ATTACHED[slot], 1 end
        end
        ClearCursor = function() end
        SendMail = function() SENDS = SENDS + 1 end
        local fire = PB_NS.ShoppingGame.frame.scripts.OnEvent
        fire(PB_NS.ShoppingGame.frame, 'ADDON_LOADED', 'PocketBank')
        BUY_HOOKS = #HOOKS
        fire(PB_NS.ShoppingGame.frame, 'ADDON_LOADED', 'Other')
        PB_NS.ShoppingGame.PrepareMail('Player-2')
        HOOKS[#HOOKS]('Alt Two')
        fire(PB_NS.ShoppingGame.frame, 'MAIL_SEND_SUCCESS')
    """)
    check(lua.eval("#HOOKS == BUY_HOOKS") is True, "other addons loading never hooks twice")
    check(lua.eval("SendMailNameEditBox.text") == "Alt Two", "mail preparation targets the saved full character name")
    check(lua.eval("SENDS") == 0, "preparing mail never sends it")
    check(lua.eval("PocketBankDB.shopping.transit['Player-2'][2319]") == 2,
          "sent items enter transit only after MAIL_SEND_SUCCESS")

    lua.execute("PocketBankDB.shopping.transit['Player-2'][2319] = nil; "
                "ATTACHED = {}; PB_NS.ShoppingGame.PrepareMail('Player-2'); HOOKS[#HOOKS]('alt two')")
    check(lua.eval("PocketBankDB.shopping.transit['Player-2'][2319] == nil") is True,
          "preparing another shipment does not record it before success")
    lua.execute("PB_NS.ShoppingGame.frame.scripts.OnEvent(PB_NS.ShoppingGame.frame, 'MAIL_SEND_SUCCESS')")
    check(lua.eval("PocketBankDB.shopping.transit['Player-2'][2319]") == 2,
          "MAIL_SEND_SUCCESS records the attached shipment")

    lua.execute("PocketBankDB.settings = {}; PB_NS.DB.GetChar(true).bags = { tabs = {} }; "
                "PocketBankDB.shopping.entries = {}; PocketBankDB.shopping.bought = {}; PocketBankDB.shopping.transit = {}; "
                "PB_NS.Shopping.Add('item', 2319, 1, 'Player-2'); "
                "PocketBankDB.settings.shoppingPanel = true; PB_NS.UI.ShoppingPanel:Event('AUCTION_HOUSE_SHOW')")
    check(lua.eval("PocketBankShoppingPanel:IsShown()") is True,
          "the panel opens at the auction house when a missing item exists")
    lua.execute("PocketBankDB.settings.shoppingPanel = false; PocketBankShoppingPanel:Hide(); "
                "PB_NS.UI.ShoppingPanel:Event('AUCTION_HOUSE_SHOW')")
    check(lua.eval("PocketBankShoppingPanel:IsShown()") is False,
          "the options setting disables the floating panel")
    lua.execute("PocketBankDB.settings.shoppingPanel = true; PocketBankDB.shopping.entries = {}; "
                "PB_NS.UI.ShoppingPanel:Event('AUCTION_HOUSE_SHOW')")
    check(lua.eval("PocketBankShoppingPanel:IsShown()") is False,
          "the panel stays closed when the list has nothing to show")

    lua.execute("PocketBankDB.shopping.entries = {}; PocketBankDB.shopping.transit = {}; "
                "PB_NS.Shopping.Add('item', 2319, 1, 'Player-2'); PB_NS.UI.ShoppingPanel:Event('AUCTION_HOUSE_CLOSED'); "
                "PB_NS.ShoppingGame.frame.scripts.OnEvent(PB_NS.ShoppingGame.frame, 'MAIL_SHOW'); "
                "PB_NS.DB.GetChar(true).bags = { tabs = { { items = { [1] = { id = 2319, count = 2 } } } } }; "
                "PB_NS.ShoppingGame.frame.scripts.OnEvent(PB_NS.ShoppingGame.frame, 'MAIL_SHOW')")
    check(lua.eval("PocketBankShoppingPanel:IsShown()") is True,
          "the panel opens at the mailbox when there is something to post")

    lua.execute("C_Container = nil; SendMailNameEditBox = nil; AuctionHouseFrame = nil; "
                "C_AuctionHouse = nil; C_TradeSkillUI = nil; "
                "PB_NS.ShoppingGame.PrepareMail('Player-2'); PB_NS.UI.ShoppingPanel:Event('MAIL_SHOW')")
    check(True, "missing game APIs fail safely")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
