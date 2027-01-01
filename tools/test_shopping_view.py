"""Simulated-client checks for the shared shopping view (python + lupa)."""

import sys

from test_window import ROOT, boot, check, failures


def main():
    lua = boot()
    lua.execute("PocketBankDB = nil; PB_NS.DB.Init(); PB_NS.DB.SaveCharMeta(); PB_NS.ToggleWindow()")
    check(lua.eval("#PocketBankFrame.sideTabs == 6 and PocketBankFrame.sideTabs[5].view.rest"),
          "shopping is the sixth tab and rest stays fifth")
    lua.execute("PB_NS.Shopping.Add('item', 2319, 1, PB_NS.DB.GetCharKey())")
    lua.execute("PocketBankFrame.sideTabs[6].scripts.OnClick()")
    check(lua.eval("PB_NS.UI.ShoppingView ~= nil and PocketBankFrame.selector.dropdown.shown == false"),
          "the shopping view opens without the character selector")
    check(lua.eval("(function() for _, r in ipairs(PB_NS.UI.ShoppingView.rows) do if r.shown and r.entry then return true end end return false end)()"),
          "saved shopping entries appear when the view opens")
    check(lua.eval("PocketBankFrame.searchBox.shown == false and PocketBankFrame.footer.shown == false and (function() for _, p in ipairs(PocketBankFrame.gridParts) do if p.shown then return false end end return true end)()"),
          "the bank grid, search box and money are hidden")
    lua.execute("SHOPBOX = PocketBankFrame and FRAMES['PocketBankFrame']; SHOP = PB_NS.UI.ShoppingView")
    lua.execute("PB_NS.Shopping.ClearDone(); PB_NS.Shopping.Remove(PB_NS.Shopping.List()[1].id); SHOPBOX.sideTabs[6].scripts.OnClick(); SHOP.controls.search:SetText('gasolina de cohete'); SHOP.controls.search.scripts.OnTextChanged(SHOP.controls.search)")
    has_recipe = lua.eval("(function() for _, b in ipairs(BUTTONS) do if b.result and b.result.kind == 'recipe' then return true end end return false end)()")
    check(has_recipe, "catalog search offers a recipe result")
    lua.execute("(function() for _, b in ipairs(BUTTONS) do if b.result and b.result.kind == 'recipe' then b.scripts.OnClick(b); break end end end)()")
    lua.execute("SHOP.controls.quantity:SetText('2'); SHOP.controls.add.scripts.OnClick(SHOP.controls.add)")
    check(lua.eval("#PB_NS.Shopping.List() == 1 and PB_NS.Shopping.List()[1].kind == 'recipe' and PB_NS.Shopping.List()[1].qty == 2"),
          "a recipe can be added with its requested product quantity")
    lua.execute("PB_NS.Shopping.Add('item', 2319, 1, PB_NS.DB.GetCharKey()); SHOP:Refresh()")
    check(lua.eval("(function() local n=0 for _, r in ipairs(SHOP.rows) do if r.shown and r.entry then n=n+1 end end return n end)()") == 2,
          "each product has its own heading row")
    lua.execute("for _, e in ipairs(PB_NS.Shopping.List()) do if e.kind == 'item' then PB_NS.Shopping.Remove(e.id); break end end")
    check(lua.eval("(function() local n=0 for _, r in ipairs(SHOP.rows) do if r.shown and r.data and r.data.type == 'material' then n=n+1 end end return n >= 1 end)()"),
          "recipe materials appear below the entry")
    lua.execute("(function() for _, r in ipairs(SHOP.rows) do if r.entry then r.plus.scripts.OnClick(r.plus); return end end end)()")
    check(lua.eval("PB_NS.Shopping.List()[1].qty == 3"), "the plus control changes quantity")
    lua.execute("(function() for _, r in ipairs(SHOP.rows) do if r.entry then r.remove.scripts.OnClick(r.remove); return end end end)()")
    check(lua.eval("#PB_NS.Shopping.List() == 0 and PB_NS.Shopping.CanUndo()"), "remove enables undo")
    lua.execute("SHOP.controls.undo.scripts.OnClick(SHOP.controls.undo)")
    check(lua.eval("#PB_NS.Shopping.List() == 1"), "undo restores the removed recipe")
    lua.execute("PB_NS.Shopping.List()[1].made = PB_NS.Shopping.List()[1].qty; SHOP:Refresh(); SHOP.controls.clearDone.scripts.OnClick(SHOP.controls.clearDone)")
    check(lua.eval("#PB_NS.Shopping.List() == 0"), "clear done removes completed entries")
    # A craftable material can be swapped for its components and back.
    lua.execute("""
        PB_NS.CatalogData.items = PB_NS.CatalogData.items .. '\\n900002\\tBarra\\tBar\\n900003\\tMena\\tOre\\n900004\\tCasco\\tHelm'
        PB_NS.CatalogData.recipes = PB_NS.CatalogData.recipes .. '\\n990001\\t900002\\t1\\t186\\tBarra\\tBar\\t900003:1\\n990002\\t900004\\t1\\t164\\tCasco\\tHelm\\t900002:4'
    """)
    catalog = (ROOT / "Modules/Catalog.lua").read_text(encoding="utf8")
    lua.eval("function(code) assert(loadstring(code))('PocketBankDev', PB_NS) end")(catalog)
    lua.execute("PocketBankDB.shopping.entries = {}; PB_NS.Shopping.Add('recipe', 990002, 2, PB_NS.DB.GetCharKey()); SHOP:Refresh()")
    lua.execute("function RowsOfType(t) local out = {} for _, r in ipairs(SHOP.rows) do if r.shown and r.data and r.data.type == t then out[#out + 1] = r end end return out end")
    lua.execute("local r = RowsOfType('material')[1]; r.choices.craft.scripts.OnClick(r.choices.craft)")
    check(lua.eval("#RowsOfType('group') == 1 and RowsOfType('material')[1].data.itemID == 900003 and RowsOfType('material')[1].data.amount == 8"),
          "crafting a material keeps its row and lists its components")
    check(lua.eval("RowsOfType('group')[1].choices.craft.selected and not RowsOfType('group')[1].choices.ah.selected"),
          "the craft selector stays lit")
    lua.execute("local r = RowsOfType('group')[1]; r.choices.ah.scripts.OnClick(r.choices.ah)")
    check(lua.eval("#RowsOfType('group') == 0 and RowsOfType('material')[1].data.itemID == 900002"),
          "the material goes back to the auction house")
    lua.execute("local r = RowsOfType('material')[1]; r.choices.vendor.scripts.OnClick(r.choices.vendor)")
    check(lua.eval("PB_NS.Shopping.Source(900002) == 'vendor' and PB_NS.Shopping.Lines()[1].source == 'vendor' and RowsOfType('material')[1].choices.vendor.selected"),
          "the chosen place to buy is remembered")
    lua.execute("SHOP.controls.tabs.vendor.scripts.OnClick()")
    check(lua.eval("#RowsOfType('total') == 1 and RowsOfType('total')[1].data.amount == 8"),
          "the vendor tab adds up what is bought there")
    lua.execute("local r = RowsOfType('total')[1]; r.choices.ah.scripts.OnClick(r.choices.ah)")
    check(lua.eval("#RowsOfType('total') == 0"), "moving it to the auction house empties the vendor tab")
    lua.execute("SHOP.controls.tabs.ah.scripts.OnClick()")
    check(lua.eval("#RowsOfType('total') == 1"), "the auction tab lists it")
    lua.execute("SHOP.controls.tabs.product.scripts.OnClick()")
    check(lua.eval("PB_NS.Catalog.UsedIn(900002) == 1 and (function() local f = PB_NS.Catalog.Search('', 30, 164) for _, r in ipairs(f) do if r.profession == nil or r.kind ~= 'recipe' then return false end end return #f > 0 end)()"),
          "a profession can be browsed without typing")
    # Every other tab, including the ones that return early, hides the list.
    for tab in (1, 5):
        lua.execute(f"SHOPBOX.sideTabs[6].scripts.OnClick(); SHOPBOX.sideTabs[{tab}].scripts.OnClick()")
        check(lua.eval("SHOP.area.shown == false"), f"tab {tab} hides the shopping list")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
