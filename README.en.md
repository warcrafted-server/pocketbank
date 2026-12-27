# PocketBank

[Español](README.md)

Addon for **WoW Forever** (Interface 16001) that shows the bank, bags, gear and mail of your character, and those of the other characters on your account, without visiting the bank. A modern alternative to BankItems, which is no longer supported.

> **Status:** version 0.10.0. New features arrive in small, regular updates.

![Bank of a character](docs/img/capturas/PocketBank-0.10.0-banco.png)

![How many of an item each character has](docs/img/capturas/PocketBank-0.10.0-recuento.png)

![Mail of a character, with its expiry](docs/img/capturas/PocketBank-0.10.0-correo-tooltip.png)

![Gear of a character](docs/img/capturas/PocketBank-0.10.0-equipo.png)

![Account-wide search](docs/img/capturas/PocketBank-0.10.0-buscar.png)

## Requirements

- WoW Forever (`_forever_` client, Interface 16001).

## Installation

From the CurseForge app (select your Forever installation) or at https://www.curseforge.com/wow/addons/pocketbank. Manually: copy the `PocketBank` folder into `World of Warcraft\_forever_\Interface\AddOns\` and restart the game.

## Usage

1. With each character, visit the bank and a mailbox once: PocketBank saves what is there, and saves it again every time you open them. Bags and gear save themselves (not the keyring).
2. Click the minimap button to open or close the window, wherever you are. `Esc` also closes it.
3. Pick a character in the dropdown at the top and use the tabs on the right: bank, bags, gear and mail.
4. In the mail, items with three days or less show the days on top. Hover one to see who sent it and when it expires; the gold waiting is below. Cash on delivery is left out.
5. When you log in, one line in the chat warns you if the mail of any of your characters expires in three days or less. You also see it when you hover the minimap button.
6. Anywhere in the game (bags, chat, vendors, auction house…), an item's tooltip shows how many each character has and where, and the total when several have it. Shift + click in the window links it in chat.
7. To find an item, type part of its name in the search box: it shows the matches of the whole account, one per item with its total (up to 80).

The 3D model of the gear is shown for the logged-in character and for others of the same race and sex; for other races the game does not allow loading it.

The window and the minimap button can be dragged and remember their position.

### Options

Click the gear in the window, right-click the minimap button or open Esc → Options → AddOns → PocketBank. There you can put the window back in its place, hide the minimap button, turn off the tooltip counts and the warnings, and delete the data of a character you no longer play.

A gold arrow on the minimap button tells you there is a newer version. Addons cannot reach the internet: PocketBank finds out from players in your guild or in your group who already have it. It only sends its name and version.

For diagnostics there are `/pb debug`, `/pb frames` and `/pb paperdoll`, saved on `/reload`.

## Credits and license

**PocketBank** is developed and maintained by **WarCrafted**.
Copyright (C) 2026 WarCrafted.

Licensed under [WNCL-1.0](LICENSE): free to use, study, modify and share for non-commercial purposes. Selling or any commercial use requires written permission.

Copies and forks must keep this attribution and link to https://github.com/warcrafted-server/pocketbank.

### Third-party material

This project contains no third-party material.

Web: https://campfire.techmarc.es/pocketbank
