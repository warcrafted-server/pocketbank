"""Simulated-client checks for the catalogue and shopping-list data model."""

import sys
from pathlib import Path

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parent.parent
FIXTURES = r"""
PB.CatalogData.items = PB.CatalogData.items .. [[
900001	Poción de curación	Healing Potion
900002	Polvo fino	Fine Dust
900003	Esencia clara	Bright Essence
900004	Producto terminado	Finished Product
900005	Otro producto	Other Product
]]
PB.CatalogData.recipes = PB.CatalogData.recipes .. [[
990001	900004	3	171	Brebaje claro	Clear Brew	900002:2
990002	900002	1	171	Polvo preparado	Prepared Dust	900003:2
990003	900003	1	171	Esencia refinada	Refined Essence	900002:1
990004	900005	1	171	Poción doble	Double Potion	900001:2
990005	900005	1	171	Receta fantasma	Ghost Recipe	900001:1,999999:1
]]
PB.CatalogData.professions[171] = { 'Alquimia', 'Alchemy' }
"""

HARNESS = r"""
PB = { callbacks = {} }
CURRENT_KEY = 'Player-1'
PocketBankDB = { schemaVersion = 2, chars = {} }
function PB.RegisterCallback(name, fn)
    PB.callbacks[name] = PB.callbacks[name] or {}
    table.insert(PB.callbacks[name], fn)
end
function PB.FireCallback(name, ...)
    for _, fn in ipairs(PB.callbacks[name] or {}) do fn(...) end
end
function GetLocale() return 'esES' end
function UnitGUID() return CURRENT_KEY end
function AddChar(key, name)
    PocketBankDB.chars[key] = { name = name, fullName = name, class = 'MAGE' }
end
function AddItems(key, field, items)
    PocketBankDB.chars[key][field] = { tabs = { { items = items } } }
end
function Checks(text)
    local found = {}
    for _, line in ipairs(text) do found[#found + 1] = tostring(line) end
    return table.concat(found, '\n')
end
"""

failures = []


def check(lua, condition, message):
    ok = bool(lua.eval("function() return " + condition + " end")())
    print(("PASS " if ok else "FAIL ") + message)
    if not ok:
        failures.append(message)


def boot():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(HARNESS)
    pb = lua.globals().PB
    for name in ("Core/DB.lua", "Data/Catalog.lua"):
        source = (ROOT / name).read_text(encoding="utf-8")
        chunk = lua.eval("loadstring")(source, name)
        if chunk is None:
            raise SystemExit(f"cannot load {name}")
        chunk("PocketBank", pb)
    lua.execute(FIXTURES)
    for name in ("Modules/Catalog.lua", "Modules/ShoppingList.lua"):
        source = (ROOT / name).read_text(encoding="utf-8")
        chunk = lua.eval("loadstring")(source, name)
        if chunk is None:
            raise SystemExit(f"cannot load {name}")
        chunk("PocketBank", pb)
    lua.execute("AddChar('Player-1', 'Uno'); AddChar('Player-2', 'Dos'); AddChar('Player-3', 'Tres')")
    return lua


def main():
    lua = boot()
    check(lua, "PB.Catalog.Item(900001).name == 'Poción de curación'", "loads generated catalogue and selects esES names")
    check(lua, "(function() local rows=PB.Catalog.Search('pocion cura'); for _, row in ipairs(rows) do if row.id == 900001 then return true end end return false end)()",
          "search ignores accents and requires every word")
    check(lua, "PB.Catalog.Recipe(990005) == nil and PB.Catalog.UsedIn(999999) == 0", "recipe with an unknown reagent is hidden")
    check(lua, "PB.Catalog.Recipe(990001).yield == 3 and PB.Catalog.Recipe(990001).profession == 'Alquimia' and PB.Catalog.RecipesFor(900004)[1].id == 990001",
          "recipe yield and product index are available")
    check(lua, "PB.Catalog.Search('BREBAJE CLARO')[1].kind == 'recipe'", "search is case-insensitive and finds recipes")
    lua.execute("local id = PB.Shopping.Add('recipe', 990001, 4, 'Player-2'); PB.Shopping.SetPart(id, 900002, 990002)")
    check(lua, "PB.Shopping.Materials(PB.Shopping.List()[1])[1].id == 900003 and PB.Shopping.Materials(PB.Shopping.List()[1])[1].count == 8",
          "materials use ceil crafts and recursively expand chosen parts")
    lua.execute("PB.Shopping.SetPart(1, 900003, 990003)")
    check(lua, "PB.Shopping.Materials(PB.Shopping.List()[1])[1].id == 900002 and PB.Shopping.Materials(PB.Shopping.List()[1])[1].count == 8",
          "recursive part expansion stops a material cycle")
    lua.execute("PB.Shopping.Add('recipe', 990001, 2, 'Player-2')")
    check(lua, "PB.Shopping.List()[1].qty == 6 and #PB.Shopping.List() == 1", "matching entries merge quantities")
    lua.execute("PB.Shopping.Add('item', 900001, 2, 'Player-3'); PB.Shopping.Remove(1)")
    check(lua, "#PB.Shopping.List() == 1 and PB.Shopping.Undo() and #PB.Shopping.List() == 2 and PB.Shopping.List()[1].id == 1",
          "remove and undo restore the entry at its prior position")
    lua.execute("PB.Shopping.List()[1].parts = {}; PB.Shopping.List()[2].ref = 900001")
    check(lua, "PB.Shopping.List()[1].kind == 'recipe'", "undo preserves recipe entry data")
    lua.execute("AddItems('Player-1', 'bags', { [1] = { id = 900001, count = 5 } }); PB.Shopping.List()[1].parts = {}")
    # Two recipients share the current character's stock; it can satisfy only the first demand.
    lua.execute("PocketBankDB.shopping.entries = {}; PB.Shopping.Add('item', 900001, 4, 'Player-2'); PB.Shopping.Add('item', 900001, 4, 'Player-3')")
    check(lua, "PB.Shopping.Lines()[1].mine == 4 and PB.Shopping.Lines()[2].mine == 1 and PB.Shopping.Lines()[2].missing == 3",
          "available stock is allocated once across recipients")
    lua.execute("PB.Shopping.RecordBought(900001, 2); PB.Shopping.RecordSent('Player-2', 900001, 3)")
    check(lua, "PB.Shopping.Lines()[1].bought == 0 and PB.Shopping.Lines()[2].bought == 2 and PB.Shopping.Lines()[2].missing == 1 and PB.Shopping.Lines()[1].transit == 3",
          "purchase and sent records appear on their shopping lines")
    lua.execute("CURRENT_KEY = 'Player-2'")
    check(lua, "PB.Shopping.Lines()[1].bought == 2", "purchases by another character still count")
    lua.execute("PB.FireCallback('MAIL_SCANNED')")
    check(lua, "PB.Shopping.Lines()[1].transit == 0",
          "mail scan clears received transit for the current character")
    lua.execute("CURRENT_KEY = 'Player-1'; PB.FireCallback('MAIL_SCANNED')")
    check(lua, "PB.Shopping.Lines()[1].bought == 0", "mail scan clears purchases for the current character")
    lua.execute("PB.Shopping.Add('recipe', 990001, 6, 'Player-1'); PB.Shopping.RecordCrafted(990001)")
    check(lua, "PB.Shopping.List()[3].made == 3 and PB.Shopping.EntryStatus(PB.Shopping.List()[3]) == 'missing'",
          "craft records advance the current character's recipe entry by its yield")
    lua.execute("PB.FireCallback('CHAR_DELETED', 'Player-3')")
    check(lua, "#PB.Shopping.List() == 2", "deleting a character removes its shopping entries")
    lua.execute("PB.Shopping.List()[2].made = PB.Shopping.List()[2].qty; PB.Shopping.ClearDone()")
    check(lua, "#PB.Shopping.List() == 1 and PB.Shopping.Undo() and #PB.Shopping.List() == 2",
          "ClearDone can be undone as one batch")
    if failures:
        print(f"\n{len(failures)} check(s) failed")
        return 1
    print("\nall checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
