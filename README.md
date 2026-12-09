# Simple Writs and Crates

A WoW: Forever addon that adds two tabs to the auction house: **Writs** and **Crates**. It needs no other addons.

## Writs tab
Clicking the tab scans the auction house and lists every Craftsman's Writ for sale with these columns:

| Column | Where it comes from |
|---|---|
| Writ | The item the writ asks for, read from the writ's name (`Craftsman's Writ: <item>`). If the writ needs more than one, the count is shown as `x<count>`. |
| Profession | From the built-in writ table. For writs not in the table, it's guessed from the item type and shown in grey. |
| Deliver to | Writ tooltips don't say where a writ goes. The zone comes from the built-in table in `Data/WritData.lua`, which has a profession for all 150 writs and a zone for 144. It's compiled from the ConquestCapped writ guide, warcraftmaps.com and the Icy Veins WoW Forever database. Hovering the row shows the customer, coordinates, tier and skill. |

When you turn in a writ, the addon records the customer, zone and map position. What it records replaces the built-in entry, which fills in the writs the table is missing.
| Rep | Reputation with your side's supply faction for turning it in: Journeyman 175, Expert 225, Artisan 300 (raised in the December 8, 2026 hotfixes; each writ can now be turned in once per character). Hovering the row shows the cost per rep. |
| Writ price | The cheapest listing of the writ. |
| Item price | The cheapest listing of the requested item, times the count. |
| Total | Writ price plus item price. |

- Click any header to sort by that column, and click it again to reverse the order.
- The dropdowns filter by zone and by profession.
- Click a row to search for the writ on the Buy tab. Right-click a row to search for the item.

## Crates tab
This tab lists every crate for sale. The ways to fill a crate are read from its tooltip, from lines like `20 x Copper Bar`. Each way is priced from the scan.

The tab shows the crate price, the cheapest way to fill it, the price of that fill, and the total. Hovering a row lists every way to fill it and what each one costs.

The **Favor** column shows the Merchant's Favor for turning the filled crate in. Gathered-goods crates (Herbs, Ore, Textiles, Curiosities) give 5, 10 or 15 at Apprentice, Journeyman and Expert. Crafted-goods crates (Fabrics, Ingots, Parts) give 10, 20 or 30. Artisan isn't confirmed yet, so its expected 20 or 40 is shown grey with a `~`. These amounts are player-reported, from [Out of Games](https://outof.games/realms/forever/auctions/waylaid-crates/). Hovering the row shows the cost per Favor.

- Click a row to search for the crate.
- Right-click a row to search for the cheapest fill item.

## Scanning
- **Quick scan** (the **Rescan** button, and the automatic scan when you first open a tab): searches only for the items the addon cares about. That's every writ, requested item, crate and fill item it has seen, kept in `SimpleWritsAndCratesDB.watch`. It searches 100 at a time, so it takes seconds rather than minutes.
- **Full scan**: one blank search of the whole auction house, paged until every result is in. It runs automatically when there's no watch list yet. Use it now and then to pick up items the watch list hasn't seen. An item missing from the watch list just shows as "not listed" until a full scan finds it.
- Both tabs are worked out from the same scan. While a scan is running, Rescan reads **Stop**.
- The last scan is saved, so the table fills immediately the next time you open the tab.

## Buying
Each row has a **Buy** button. It opens a panel beside the auction house with the steps for that row: the writ and then its item, or the crate and then its cheapest fill. Each step shows its current price.

WoW Forever doesn't let addons buy from the auction house. When an addon tries, the game shows "Interface action failed because of an AddOn". So the panel's button reads **Find in Buy tab**. It opens Blizzard's Buy tab already searched for that step's item, and you buy it with Blizzard's own Buyout button. The panel spots the purchase and moves on to the next step.
- For single items, the panel tells you how many to buy.
- For goods that come with a Quantity box, like herbs, ore, bars and leather, it tells you what quantity to enter.
- **Skip** passes a step, for example an item you'll craft yourself.
- If the live price is more than 25% above what the scan found, the panel warns you.
- After the last step, a quick scan refreshes the tables.

The code for buying directly with one click per purchase is still there behind `manualBuy = false`, in case a client allows it. If the game blocks a call, the addon records it in `SimpleWritsAndCratesDB.blockedCalls` and switches back.

## Slash commands
- `/swc scan`: quick scan (the auction house must be open)
- `/swc fullscan`: scan the whole auction house
- `/swc tooltips`: shows how many writ and crate tooltips have been saved
- `/swc clear`: forgets the saved tooltips and the last scan

## Tooltip capture
Every writ and crate tooltip the scanner reads is saved in `SimpleWritsAndCratesDB.tooltips` in SavedVariables. The game writes that file on `/reload` or logout. It's there so the zone, count and crate-fill parsing can be checked against the real tooltip text.

## Install
Link or copy this folder into `World of Warcraft\_forever_\Interface\AddOns\SimpleWritsAndCrates`.
