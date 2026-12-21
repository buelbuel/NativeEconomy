# NativeEconomy

Market prices, wealth and auction tracking for World of Warcraft: Forever. Part of [NativeSuite](https://github.com/buelbuel/NativeSuite). Works independently.

## Features

- **Dashboard** tracks gold, unbound inventory, character bank, auctions and wealth history. Hover a balance or the estimate status for details.
- **Watchlist** mirrors Blizzard’s Favorites. **Items** shows unbound bags and the last verified bank snapshot, including bound bank items. Only unbound items contribute to net worth.
- **Auctions** shows active listings and incoming sales. **History** records up to 90 days of confirmed sales, purchases, cancellations and expirations. Pending proceeds and uncollected auction items count once when verified.
- **Search** accepts names, IDs and item links. Select an item to see current pricing, owned quantity and value, daily lows and medians. Dashed chart lines mark medians. Faint connections bridge gaps without inventing observations.
- Item tooltips show unit and stack prices. Recipe estimates use required materials, minimum output and a 5% auction commission. Deposits and optional materials are excluded.

## Installation and controls

Download the addon ZIP from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases) or CurseForge. Extract `NativeEconomy` into `Interface/AddOns`. Check for `Interface/AddOns/NativeEconomy/NativeEconomy.toc`.

Use `/ne`, the addon compartment or the Combined Backpack coin to toggle the last tab. Use `/ne wealth` to open Dashboard directly. Alt + right-click a supported item outside combat to open its chart. Use `/ne 2447` or `/ne search` if Blizzard reserves the click. Name matches depend on the local item cache.

Use `/ne options` to open **Settings → AddOns → NativeEconomy**. Choose Native or Modern appearance, the default chart period, docking and tracking options.

- Docked windows open and close with the Auction House or Combined Backpack. Narrow docks stack the list above the chart and move dashboard balances to a second row. If neither side has room, the window uses the floating position. You can still open it manually with the parent closed.
- Floating mode remembers your position per character. **Reset position** centers the floating window. **Reset settings** restores display and tracking defaults while keeping your position, scans, favorites and wealth history.

## Market opportunities and depth

Open **Market** with `/ne market` after a faction Auction House scan or a complete Auction House item search. Rows rank the estimated gain per unit if you buy at the cheapest ask and resell at the next distinct price after a 5% cut. Qty is the supply at the cheapest ask. **Minimum auction profit** applies per unit here. Verify demand, variants, deposits and your own listings before trading. Transactions stay manual.

Select **Market depth** in the item inspector to view the five lowest unit prices, quantities at each price, cumulative quantities and total supply. Depth lasts for this UI session while its matching quote is current, up to 60 minutes. Browse minima and companion quotes alone cannot supply depth.

## Realized profit

With wealth tracking enabled, check owned auctions and open your mailbox so the addon can match sold listings to invoices. Use `/ne profit` for sales or `/ne history` for all trades. The summary follows the current filter. A delivered seller invoice supplies proceeds after commission, excluding the returned deposit.

Costs use the character's last 90 days of recorded AH purchases in first-confirmed, first-out order by base item ID. Pending sales reserve quantity. Only fully matched, delivered sales enter the profit total. Missing IDs, quantities, costs or unverified proceeds leave profit unknown. Shared base IDs, missing transactions and use of items outside the AH can affect matching. The total excludes crafting costs and deposits lost on failed listings.

## Selling recommendations

Hover an item to compare its vendor value with the estimated proceeds of a faction auction. Bag tooltips use the hovered stack. Items and owned-value details use up to one unbound stack from bags, then bank stock if bags are empty. A generic item link uses one unit.

Hold **Shift** for the [5% faction cut](https://umbralmarket.com/forever/auction-houses), break-even price, advantage and potential deposit loss for the selected duration. A sale returns the deposit. An expired listing loses it. Estimates use the latest eligible quote and cannot predict a sale.

The default minimum advantage is **5 silver per listing**. Smaller gains favor the vendor. A qualifying gain that one expiry could erase is marked marginal. Adjust the minimum from any profit to 1 gold or disable recommendations in Settings. All selling stays manual.

## Pricing and troubleshooting

At a faction capital auction house, choose **Scan AH** and leave it open until the scan finishes. Scans have a 15-minute cooldown. A local scan wins a timestamp tie. A newer Auction House search updates just the items it prices. Tooltips show **AH search** and the age of that result. The full scan and its history keep their original timestamps. Prices are minimum unit buyouts for the selected market. Variants can share a base price. A dash means information is unavailable.

Visit the character bank, Blizzard’s Auctions tab and the full inbox to refresh holdings. Incomplete data can leave estimates partial. Sold items are excluded from owned quantity. Ordinary mail, equipment, unpriced items and account or guild banks are excluded from net worth. Use `/ne status` to check the market, snapshot age and rejected auction results.

## Optional companion

The optional Windows x64 companion shows the selected installation, market and refresh times in a native window. It can minimize to the system tray. It imports prices and history from [Umbral Market](https://umbralmarket.com/forever). All quotes, including local scans and individual searches, expire 60 minutes after observation, even after a fresh download. Older history remains chartable. Only fresh quotes contribute to estimates.

Download [NativeEconomy-Companion.exe](https://github.com/buelbuel/NativeEconomy/releases/latest/download/NativeEconomy-Companion.exe) from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases). See the [companion guide](tools/companion/README.md) for market selection and updates.

[Changelog](CHANGELOG.md) · [CurseForge description](curseforge/description.md)

Extracted from [NativeUI Economy at f3bc143](https://github.com/buelbuel/NativeUI/tree/f3bc1438c698383b6d1fcb66a77dd6b745d56e62/NativeUI_PriceHistory). The original project provided no separate license for this code. No new license is granted here.
