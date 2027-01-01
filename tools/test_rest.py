"""Simulated-client checks for the rested experience of every character (python + lupa)."""

import sys

from test_mail import MAIL
from test_window import boot, check, failures

REST = MAIL + """
XP, NEEDED, RESTED, RESTING, TOP = 500, 1000, 300, true, false
function UnitXP() return XP end
function UnitXPMax() return NEEDED end
function GetXPExhaustion() return RESTED end
function IsResting() return RESTING end
function IsPlayerAtEffectiveMaxLevel() return TOP end
LINES = {}
GameTooltip.AddLine = function(_, text) LINES[#LINES + 1] = text end
GameTooltip.AddDoubleLine = function(_, left, right) LINES[#LINES + 1] = left .. "=" .. right end
function Percent(key)
    local rest = PB_NS.Rest.Of(PocketBankDB.chars[key])
    return rest and PB_NS.Rest.Percent(rest)
end
function Shown(text)
    for _, fs in ipairs(ALL_FS) do if fs.text and tostring(fs.text):find(text, 1, true) then return true end end
    return false
end
"""


def main():
    lua = boot(REST)
    lua.execute("Fire('ADDON_LOADED', 'PocketBankDev'); Fire('PLAYER_LOGIN'); Fire('PLAYER_ENTERING_WORLD', true)")
    lua.execute("ME = PB_NS.DB.GetCharKey()")
    check(lua.eval("Percent(ME)") == 30, "rest saved as part of a level")
    lua.execute("RESTED = nil; Fire('UPDATE_EXHAUSTION')")
    check(lua.eval("Percent(ME)") == 0, "no rest is not an error")
    lua.execute("RESTED = 300; Fire('PLAYER_XP_UPDATE'); NOW = NOW + 3600; RESTED, NEEDED, RESTING = 0, 0, false; Fire('PLAYER_LOGOUT')")
    check(lua.eval("PocketBankDB.chars[ME].rest.rested") == 0.3 and lua.eval("PocketBankDB.chars[ME].rest.inn") is True,
          "logging out keeps the good values")
    check(lua.eval("PocketBankDB.chars[ME].rest.at == NOW"), "logging out saves the time")

    lua.execute("""
        local function add(key, class, rest, level)
            PocketBankDB.chars[key] = { guid = key, name = key, fullName = key, class = class, level = level, lastSeen = NOW, rest = rest }
        end
        add("Player-Inn", "MAGE", { at = NOW - 8 * 3600, xp = 0.2, rested = 0.5, inn = true }, 20)
        add("Player-Out", "DRUID", { at = NOW - 32 * 3600, xp = 0.2, rested = 0.1, inn = false }, 21)
        add("Player-Full", "HUNTER", { at = NOW - 40 * 86400, xp = 0.2, rested = 0, inn = true }, 22)
        add("Player-Top", "ROGUE", { at = NOW, top = true, xp = 0, rested = 0, inn = true }, 60)
        add("Player-Old", "PRIEST", nil, 9)
    """)
    check(lua.eval("Percent('Player-Inn')") == 55, "5% every 8 hours in an inn")
    check(lua.eval("Percent('Player-Out')") == 15, "four times slower outside")
    check(lua.eval("Percent('Player-Full')") == 150, "never over a level and a half")
    check(lua.eval("PB_NS.Rest.Of(PocketBankDB.chars['Player-Full']).full") == 0, "nothing left to rest at the cap")
    check(lua.eval("PB_NS.Rest.Of(PocketBankDB.chars['Player-Inn']).full / 3600") - 152 < 0.01, "hours left to the cap")
    order = lua.eval("(function() local t = {} for _, e in ipairs(PB_NS.Rest.List()) do t[#t + 1] = e.char.name end return table.concat(t, ',') end)()")
    check(order == "Player-Full,Player-Inn,Charman,Player-Out,Player-Top,Player-Old", f"most rested first ({order})")

    lua.execute("PB_NS.ToggleWindow(); PocketBankFrame.sideTabs[5].scripts.OnClick()")
    check(lua.eval("PocketBankFrame.title") == "Descanso de tus personajes", "the tab opens the list")
    for text in ("150 %: al máximo", "55 %: al máximo en 6 días", "Fuera de posada", "Nivel máximo", "Entra con este personaje una vez"):
        check(lua.eval(f"Shown('{text}')"), f"shows «{text}»")
    check(lua.eval("PocketBankFrame.selector.dropdown.shown") is False and lua.eval("PocketBankFrame.footer.shown") is False,
          "no character selector nor money in the list")
    lua.execute("for _, b in ipairs(BUTTONS) do if b.entry and b.entry.key == 'Player-Inn' then ROW = b end end ROW.scripts.OnEnter(ROW)")
    check(lua.eval("#LINES") == 5, "tooltip with level, rest, place, last time and click")
    lua.execute("ROW.scripts.OnClick(ROW)")
    check(lua.eval("PocketBankFrame.title") == "Bolsas de Player-Inn", "clicking a character opens its bags")
    check(lua.eval("PocketBankFrame.selector.dropdown.shown") is True, "the selector comes back")

    lua.execute("LINES = {}; PocketBankMinimapButton.scripts.OnEnter(PocketBankMinimapButton)")
    lines = lua.eval("table.concat(LINES, '|')")
    check("Player-Full" in lines and "=150 %" in lines and "Player-Top" not in lines, "the minimap tooltip lists the most rested")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
