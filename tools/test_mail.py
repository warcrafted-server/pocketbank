"""Simulated-client checks for the saved mail (python + lupa): scan, window, counts, search and warnings."""

import sys

from test_window import boot, check, failures

MAIL = """
NOW = 1794871143
DAY = 86400
time = function() return NOW end
function Mail(sender, money, cod, days, items)
    return { sender = sender, money = money, cod = cod, days = days, items = items or {} }
end
INBOX = {
    Mail("Abel", 0, 0, 20.5, { { "Lino", 2589, 1, 12, 1 }, { "Seda", 4306, 2, 5, 1 } }),
    Mail("Subasta", 1500, 0, 2.5),
    Mail("Vendedor", 0, 900, 1, { { "Trampa", 9999, 3, 1, 4 } }),
    Mail("Carta", 0, 0, 0.5),
    Mail("Zelda", 250, 0, 5, { { "Espada", 7777, 4, 1, 3 } }),
}
function GetInboxNumItems() return #INBOX, #INBOX end
function GetInboxHeaderInfo(index)
    local mail = INBOX[index]
    return "package", "stationery", mail.sender, "asunto", mail.money, mail.cod, mail.days, #mail.items
end
function GetInboxItem(index, attachment)
    local item = INBOX[index].items[attachment]
    if item then return item[1], item[2], item[3], item[4], item[5], true end
end
function GetInboxItemLink(index, attachment)
    local item = INBOX[index].items[attachment]
    if item and item[2] ~= 7777 then return "|Hitem:" .. item[2] .. "|h[" .. item[1] .. "]|h" end
end
EVENTS = {}
local create = CreateFrame
function CreateFrame(...)
    local f = create(...)
    f.RegisterEvent = function(self, event)
        EVENTS[event] = EVENTS[event] or {}
        EVENTS[event][self] = true
    end
    f.UnregisterEvent = function(self, event) if EVENTS[event] then EVENTS[event][self] = nil end end
    return f
end
function Fire(event, ...)
    local list = {}
    for f in pairs(EVENTS[event] or {}) do list[#list + 1] = f end
    for _, f in ipairs(list) do f.scripts.OnEvent(f, event, ...) end
end
"""


def main():
    lua = boot(MAIL)
    lua.execute("Fire('ADDON_LOADED', 'PocketBankDev'); Fire('PLAYER_LOGIN'); Fire('PLAYER_ENTERING_WORLD', true)")
    check(lua.eval("#PRINTED") == 0, "nothing to warn about before the first visit to a mailbox")

    lua.execute("Fire('MAIL_INBOX_UPDATE')")
    check(lua.eval("PB_NS.DB.GetChar(false).mail") is None, "the inbox is not read while the mailbox is closed")
    lua.execute("local full = INBOX; INBOX = {}; Fire('MAIL_SHOW'); INBOX = full")
    check(lua.eval("PB_NS.DB.GetChar(false).mail") is None, "an inbox that has not arrived yet is not saved as empty")
    lua.execute("Fire('MAIL_INBOX_UPDATE'); MAIL = PB_NS.DB.GetChar(false).mail; ITEMS = MAIL.tabs[1].items")
    check(lua.eval("#ITEMS") == 3 and lua.eval("MAIL.tabs[1].size") == 3, "the items of every mail are saved")
    check(lua.eval("ITEMS[1].id") == 7777, "what expires first goes first")
    check(lua.eval("ITEMS[1].sender") == "Zelda", "with its sender")
    check(lua.eval("ITEMS[2].expires") == 1794871143 + 20.5 * 86400, "and its date")
    check(lua.eval("#PB_NS.Tooltip.GetCounts(9999)") == 0, "cash on delivery is not counted as owned")
    money, first = lua.eval("PB_NS.MailScan.Summary(PB_NS.DB.GetChar(false))")
    check(money == 1750, "the gold of the mail is added up")
    check(first == 1794871143 + 2.5 * 86400, "a letter without items or gold does not count as expiring")

    check(lua.eval("PB_NS.Tooltip.GetCounts(2589)[1].mail") == 12, "the tooltip counts the mail")
    check(lua.eval("PB_NS.Search.Find('espada')[1].name") == "Espada", "the search finds an item whose link was missing")

    lua.execute("PB_NS.ToggleWindow(); TAB = PocketBankFrame.sideTabs[4]; TAB.scripts.OnClick()")
    check(lua.eval("PocketBankFrame.title") == "Correo de Charman", "the mail tab shows the mail")
    check(lua.eval("PocketBankFrame.notice.shown") is False, "with no notice over the items")
    text = lua.eval("PocketBankFrame.scanned.text")
    check("El primero en caducar" in text and "2 días" in text, "it says when the first one expires")
    check(lua.eval("PocketBankFrame.money.text") == "coins:1750", "the box shows the gold in the mail")
    check(lua.eval("PocketBankFrame.moneyLabel.shown") is True, "labelled, so it is not taken for the gold carried")
    lua.execute("PocketBankFrame.sideTabs[1].scripts.OnClick()")
    check(lua.eval("PocketBankFrame.moneyLabel.shown") is False, "the bank does not carry the label")
    check(lua.eval("PocketBankFrame.money.text") == "coins:16454", "and shows the gold of the character")

    lua.execute("INBOX = {}; Fire('MAIL_INBOX_UPDATE'); TAB.scripts.OnClick()")
    check(lua.eval("PocketBankFrame.empty.text") == "El buzón está vacío.", "an empty mailbox says so")
    check(lua.eval("PocketBankFrame.footer.shown") is False, "without a money box")
    lua.execute("Fire('MAIL_CLOSED')")

    lua.execute("""
        PocketBankDB.chars['Player-2'] = { name = 'Abel', fullName = 'Abel', mail = { scanned = 1,
            tabs = { { size = 2, items = {
                { id = 1, name = 'A', count = 1, expires = NOW + DAY * 1.5 },
                { id = 2, name = 'B', count = 1, expires = NOW - 5 } } } },
            cash = { { amount = 5, expires = NOW - 1 } } } }
        PocketBankDB.chars['Player-3'] = { name = 'Zoe', fullName = 'Zoe', mail = { scanned = 1,
            tabs = { { size = 1, items = { { id = 3, name = 'C', count = 1, expires = NOW + DAY * 9 } } } }, cash = {} } }
        PB_NS.MailScan.Purge()
    """)
    check(lua.eval("PocketBankDB.chars['Player-2'].mail.tabs[1].size") == 1, "expired mail is dropped")
    check(lua.eval("#PocketBankDB.chars['Player-2'].mail.cash") == 0, "and so is its gold")
    check(lua.eval("#PB_NS.MailScan.Expiring()") == 1, "only the mail about to expire is worth a warning")
    check(lua.eval("PB_NS.MailScan.ExpiringText(PB_NS.MailScan.Expiring()[1])")
          == "Abel tiene correo que caduca en 1 día.", "the warning names the character and the time")
    lua.execute("PocketBankDB.settings.mailAlert = false")
    check(lua.eval("#PB_NS.MailScan.Expiring()") == 0, "the warning can be turned off")

    again = boot(MAIL)
    again.execute("""PocketBankDB = { schemaVersion = 2, chars = { ['Player-2'] = { name = 'Abel', mail = { scanned = 1,
        tabs = { { size = 1, items = { { id = 1, name = 'A', expires = NOW + 3600 } } } }, cash = {} } } } }
        Fire('ADDON_LOADED', 'PocketBankDev'); Fire('PLAYER_LOGIN'); Fire('PLAYER_ENTERING_WORLD', true)""")
    check(again.eval("#PRINTED") == 1 and "menos de un día" in again.eval("PRINTED[1]"),
          "one line in the chat when logging in")
    again.execute("Fire('PLAYER_ENTERING_WORLD', false)")
    check(again.eval("#PRINTED") == 1, "and none when changing zones")

    if failures:
        print(f"\n{len(failures)} check(s) failed")
        return 1
    print("\nall checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
