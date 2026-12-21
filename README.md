# NativeEconomy

Market prices, wealth and auction tracking for World of Warcraft: Forever. Part of [NativeSuite](https://github.com/buelbuel/NativeSuite). Works independently.

## Features

- **Dashboard** tracks gold, unbound inventory, character bank, auctions and wealth history. Hover a balance or the estimate status for details.
- **Watchlist** mirrors Blizzard’s Favorites. **Items** shows unbound bags and the last verified bank snapshot, including bound bank items. Only unbound items contribute to net worth.
- **Auctions** shows active listings and incoming sales. **History** records up to 90 days of confirmed sales, purchases, cancellations and expirations. Pending proceeds and uncollected auction items count once when verified.
- **Search** accepts names, IDs and item links. Select an item to see current pricing, owned quantity and value, daily lows and medians. Dashed chart lines mark medians. Faint connections bridge gaps. A line entering the period uses the preceding price or balance for drawing only.
- Item tooltips show unit and stack prices. Recipe estimates use required materials, minimum output and a 5% auction commission. Deposits and optional materials are excluded.

## Installation and controls

Download the addon ZIP from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases) or CurseForge. Extract `NativeEconomy` into `Interface/AddOns`. Check for `Interface/AddOns/NativeEconomy/NativeEconomy.toc`.

Use `/ne`, the addon compartment or the Combined Backpack coin to toggle the last tab. Use `/ne wealth` to open Dashboard directly. Alt + right-click a supported item outside combat to open its chart. Use `/ne 2447` or `/ne search` if Blizzard reserves the click. Name matches depend on the local item cache.

Use `/ne options` to open **Settings → AddOns → NativeEconomy**. Choose Native or Modern appearance, the default chart period, docking and tracking options.

- **Modern** uses a charcoal surface, flat navigation and compact controls. **Native** keeps Blizzard’s artwork. Both use the same seven tabs.
- Set width and scale in `/ne options`. Floating remembers the character’s position. **Reset position** centers it. Docking follows the Auction House (right by default) or Combined Backpack (left by default). Choose a side for each. The window opens and closes with its target.
- The list and inspector stay side by side. If the chosen side cannot fit the window and tabs, the window temporarily floats. Reduce width or scale, or choose the other side. Opening manually with the parent closed also floats. Dragging while floating saves that position.

## Market and manual trading

Open `/ne market`. At a faction capital Auction House choose **Scan AH**, or complete an individual search in Blizzard’s auction window. The mode menu shows all opportunities, resale, asks below the prior seven-day median, low supply (up to five units), increases or decreases since the previous observation. **Filters** limits results to favorites, owned items, minimum total profit, minimum ROI or maximum investment. Monetary filters use silver. Zero clears a limit.

Resale ranks estimated **total** profit across the five lowest distinct levels. The estimate buys eligible whole lots below a target ask, subtracts their exact buyouts from projected proceeds after a 5% cut and excludes identifiable own lots. Hover a row for return, deposit risk and historical context. Deposits are refundable on sale and can be lost on expiry. These are asking prices. Verify demand, variants and ownership before buying.

**Search in AH** opens Blizzard’s buying UI or searches by name when a scan lacks an exact key. **Sell owned item** selects a matching auctionable bag item. Confirm purchases and listings in Blizzard’s UI. The Watchlist action uses Blizzard Favorites. Mixed or unverified variants require a specific search for resale and variant actions.

## History and depth

Switch between **History** and **Market depth** in the shared inspector. Depth shows the latest complete scan or detailed search for that base item, including quantities and cumulative supply. A specific search can cover just one variant. Commodity results may group listings. Browse and companion prices supply no depth.

Searches retain quarter-hour closing observations for 24 hours, the preceding change within a bucket and daily lows for 90 UTC days. Local scans, searches and optional companion data share a chart. Hover for source and time. Day-only observations are marked as such. History groups variants by base item ID. Local records are saved per character and isolated by region, ruleset and faction.

Current quotes and depth expire independently after 60 minutes, including across reloads. Expiration leaves historical charts available.

## Transactions and profit

Enable wealth tracking and visit Blizzard’s Auctions tab and mailbox. Open `/ne history` for **All**, **Sales**, **Purchases** or **Profit**. Use `/ne profit` to open Profit directly. Choose Today, 7, 30 or 90 local calendar days. The totals cover all transaction types matching the search and period.

- **Net sales** use the selling price minus commission. A returned deposit is separate. A pending invoice can show its expected amount before settlement.
- **AH cashflow** counts sales when first observed payable, purchases when confirmed and lost deposits on confirmed full-lot cancellations or expirations with a known posting deposit. Missing amounts mark cashflow partial. Purchases include unsold stock.
- **Profit** subtracts matched acquisition costs from settled net sales. **Unmatched** shows net revenue with unknown costs. Tracked buyer mail, bag changes and postings allow a first-in, first-out estimate marked **~**. Mixed stock or unexplained inventory movement can break the match. Unknown acquisition costs remain unknown; confirmed net revenue is still reported.

Select a transaction for its status and amounts. Hover the row for IDs, invoice details and auction quantities. Cancellation notices are pending until an attachment confirms the return. When a return uniquely matches the posting, its remaining cost follows the stock through collection and reposting. FIFO divides integer copper by cumulative quantity, rounding down each cumulative share. Selling 5 of 48 units purchased for 9,085 copper assigns 946 copper to the sale and leaves 8,139 copper with the remainder.

For simple crafts, NativeEconomy compares the actual product and quantity with bag changes for required ingredients. Observed non-container loot has zero direct purchase cost. Existing materials of unknown origin have unknown cost. The estimated material value uses fresh prices observed at crafting time. Crafting margin subtracts that value from net proceeds. Realized profit uses direct costs only. Optional or alternative reagents, ambiguous changes and missing evidence can leave costs unknown.

**Price history** requires a verified ID or a unique exact name match. Ambiguous names stay unresolved. Seller letters lack auction IDs, so not every sale can be linked. Collected mail cannot supply fields the addon never observed. Use `/ne status` for transaction counts and matching gaps.

## Selling recommendations

Hover an item to compare its vendor value with the estimated proceeds of a faction auction. Bag tooltips use the hovered stack. Items and owned-value details use up to one unbound stack from bags, then bank stock if bags are empty. A generic item link uses one unit.

Hold **Shift** for the [5% faction cut](https://umbralmarket.com/forever/auction-houses), break-even price, advantage and potential deposit loss for the selected duration. A sale returns the deposit. An expired listing loses it. Estimates use the latest eligible quote and cannot predict a sale.

The default minimum advantage is **5 silver per listing**. Smaller gains favor the vendor. A qualifying gain that one expiry could erase is marked marginal. Adjust the minimum from any profit to 1 gold or disable recommendations in Settings. All selling stays manual.

## Pricing and troubleshooting

At a faction capital auction house, choose **Scan AH** and leave it open until the scan finishes. Scans have a 15-minute cooldown. A local scan wins a timestamp tie. A newer Auction House search updates just the items it prices. Tooltips show **AH search** and the age of that result. The full scan and its history keep their original timestamps. Prices are minimum unit buyouts for the selected market. Variants can share a base price. A dash means information is unavailable.

Visit the character bank, Blizzard’s Auctions tab and the full inbox to refresh holdings. Incomplete data can leave estimates partial. Sold items are excluded from owned quantity. Ordinary mail, equipment, unpriced items and account or guild banks are excluded from net worth. Use `/ne status` to check the market, snapshot age and rejected auction results.

## Optional companion

An addon update can replace generated `Data.lua` with the empty bundled file. Check the companion points to the active `_forever_/Interface/AddOns/NativeEconomy` directory and the correct market. Choose **Refresh now** to restore the validated cache, then **Reload companion data** in Dashboard. The button reloads the UI and reads the local file. Only the companion downloads data.

Use `/ne status` for Peacebloom (2447), or `/ne status <itemID>`. Accepted timestamps describe the entire market. The item lines count positive observations in the last 90 UTC days and 24 hours. Coincident times share one chart point. Provider coverage varies by item. Intraday coverage accumulates from companion snapshots.

The optional Windows x64 companion shows the selected installation, market and refresh times in a native window. It can minimize to the system tray. It imports prices and history from [Umbral Market](https://umbralmarket.com/forever). All quotes, including local scans and individual searches, expire 60 minutes after observation, even after a fresh download. Older history remains chartable. Only fresh quotes contribute to estimates.

Download [NativeEconomy-Companion.exe](https://github.com/buelbuel/NativeEconomy/releases/latest/download/NativeEconomy-Companion.exe) from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases). See the [companion guide](tools/companion/README.md) for market selection and updates.

[Changelog](CHANGELOG.md) · [CurseForge description](curseforge/description.md)

Extracted from [NativeUI Economy at f3bc143](https://github.com/buelbuel/NativeUI/tree/f3bc1438c698383b6d1fcb66a77dd6b745d56e62/NativeUI_PriceHistory). The original project provided no separate license for this code. No new license is granted here.
