# NativeEconomy

**Understand your economy.**

Development build `1.5.0-alpha.5` for manual testing. This addon has its own Settings page and needs no other NativeSuite addon.

Market prices, wealth and auction tracking for World of Warcraft: Forever. Part of [NativeSuite](https://github.com/buelbuel/NativeSuite). Works independently.

## Features

- **Dashboard** tracks gold, unbound inventory, character bank, auctions and wealth history. Hover a balance or the estimate status for details.
- **Watchlist** mirrors Blizzard’s Favorites. **Items** shows unbound bags and the last verified bank snapshot, including bound bank items. Only unbound items contribute to net worth.
- **Auctions** shows active listings and incoming sales. **History** records up to 90 days of confirmed sales, purchases, cancellations and expirations. Pending proceeds and uncollected auction items count once when verified.
- **Search** accepts names, IDs and item links. Select an item to see recorded pricing, owned quantity and value, daily lows and medians. Dashed chart lines mark medians. Faint connections bridge gaps. A line entering the period uses the preceding price or balance for drawing only.
- Item tooltips show unit and stack prices. Recipe estimates use required materials, minimum output and a 5% auction commission. Deposits and optional materials are excluded.

## Installation and controls

Use the supplied development ZIP for manual checks. [Published downloads](https://github.com/buelbuel/NativeEconomy/releases) are separate. Extract `NativeEconomy` into `Interface/AddOns`. Check for `Interface/AddOns/NativeEconomy/NativeEconomy.toc`.

Use `/ne`, the addon compartment or the Combined Backpack coin to toggle the last tab. Use `/ne wealth` to open Dashboard directly. Use `/ne search` to search by name in the local item cache.

In **Settings → Keybindings → NativeEconomy**, assign a free keyboard key to **Inspect hovered item**. Outside combat, hover a bag item, profession output or reagent, or Auction House item and press that key. No mouse click is needed. The binding starts unassigned.

**Alt + right-click** is a secondary shortcut. Blizzard owns the click. [Forever’s bag button](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua#L1683) checks `IsModifiedClick()` on release. Alt alone does not guarantee a modified click. If unmodified, Blizzard can use, equip, sell or move the item. Lootable items can also take the normal path. Use the keyboard binding in bags whenever unsure, especially at a merchant, bank, mailbox, trade or auction window. NativeEconomy cannot cancel native actions. It skips inspection on an unmodified release, a changed bag target, loot, a busy cursor, an open merchant or a conflicting item modifier. It leaves [Blizzard’s modifier assignments](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_FrameXML/Bindings_Camelot.xml#L1533) untouched. Check `/ne status` for the latest inspection result and press-time modifier state.

During combat you can open the prepared panel to inspect history and cached prices. Bag quantities use the last unbound inventory scan. Scans, reloads, dragging and docking changes wait until combat ends. A login during combat defers panel and coin creation until combat ends. The coin sits beside the Combined Backpack close button and disappears with that frame in separate-bag mode.

Use `/ne options` to open **Settings → AddOns → NativeEconomy**. Choose Native (default) or Modern for the addon window, the default chart period, docking and tracking options.

- **Native** uses Blizzard’s Combined Backpack background and controls. **Modern** uses an integrated tab strip, compact scrollbar and charcoal controls. Hover a Watchlist row for the time of its last AH Favorites count. Both use the same six tabs.
- Set width and scale in `/ne options`. Floating remembers the character’s position. **Reset position** centers it. Docking follows the Auction House (right by default) or Combined Backpack (left by default). Choose a side for each. The window opens and closes with its target.
- The list and inspector stay side by side. If the chosen side cannot fit the window and tabs, the window temporarily floats. Reduce width or scale, or choose the other side. Opening manually with the parent closed also floats. Dragging while floating saves that position.

## Reading the wealth chart

Open `/ne wealth` to compare **Net Worth** (mint) and **Gold** (gold) on a shared scale. High, low and change describe Net Worth only. Change compares the first and last available valuations in the selected window. One valuation has no change and a zero opening balance has no percentage. Net worth includes estimates and pending proceeds. Its change is not realized profit.

Both lines connect recorded balances. Faint unshaded segments cross interruptions or missing readings, including reloads. Shading follows Net Worth down to the labeled lower bound, which can be above zero. Each line starts with its own last known value at the left edge if available. A faint horizontal reference means there were no new observations for that series. A single reading with no predecessor appears as a short vertical tick at its timestamp. The same conventions apply to item prices. References are excluded from summaries and medians.

Hover for the timestamp, exact amount and any recorded breakdown and warnings. Older observations cannot supply missing component values. Unpriced units, an incomplete bank read or expired listings can reduce the estimate until coverage returns. The footer shows the oldest contributing price and flags last-known estimates. Compare components and warnings on either side of a spike before attributing it to a transaction.

## History and depth

Outside the transaction tab, switch between **History** and **Market depth** in the shared inspector. Depth shows the latest complete scan or detailed search for that base item, including quantities and cumulative supply. A specific search can cover just one variant. Commodity results may group listings. Browse and companion prices supply no depth.

Searches retain quarter-hour closing observations for 24 hours, the preceding change within a bucket and daily lows for 90 UTC days. Local scans, searches and optional companion data share a chart. Hover for source and time. Day-only observations are marked as such. History groups variants by base item ID. Local records are saved per character and isolated by region, ruleset and faction.

The newest valid unit price for the item in the same faction market wins. Local observations win timestamp ties. A newer snapshot that omits an item leaves its previous price available. Day-only observations keep their UTC date without an invented time.

**Latest Price** and **Owned Value** stay available as long as a price is recorded. Local observations become last known after 60 minutes and Umbral observations after 90 minutes. Older or history-only prices still support holdings, Net Worth, crafting and selling estimates. A tilde (~) marks these estimates in lists. The source and age appear once in the inspector. Downloading or reloading never resets the observation time.

**Market depth** requires actual local listings less than 60 minutes old. Last-known prices cannot supply depth, confirm a listing or change a recorded transaction. Check the Auction House before trading.

## Recipe margins

Hover the signed amount on a profession row for net proceeds, material cost, estimated margin per craft and the oldest observation used. Green indicates a gain, red a loss. A tilde (~) marks a last-known input or output. The ≥ sign uses minimum output for a variable yield. A dash means the recipe cannot be priced. For supported recipes the tooltip identifies the first item without a price.

Required materials count at their full market cost even when owned. Forever exposes offers at the open merchant and an item's vendor resale value. Neither establishes a generally available purchase cost. Missing quotes therefore stay unknown. These margins do not track realized profit.

## Transaction history

Enable wealth tracking and visit Blizzard’s Auctions tab and mailbox. Open `/ne history` to see the last 90 days of recorded transactions, newest first. Filter by All, Sales, Purchases or Returns, or search for an item.

The list shows item, quantity, type, recorded amount and date. Sales awaiting payment are marked Pending. Amounts are the observed auction payout (including returned deposit), known net proceeds when no payout is available, purchase total or confirmed lost deposit. Hover a transaction for its amount breakdown and payment status. Missing amounts remain blank rather than being estimated.

Select a transaction to display the item's price history directly. If its ID is unknown, the chart is unavailable until the item can be resolved. Cancellation and expiry quantities require a confirmed return attachment. Partial sales and incoming payments are reconciled with owned auctions and mail. Previously collected mail cannot supply fields the addon never observed.

The experimental realized-profit and acquisition-cost tracker is preserved on [feature/profit](https://github.com/buelbuel/NativeEconomy/tree/feature/profit), but is not part of the main addon. Recipe and auction-versus-vendor estimates remain available.

## Selling recommendations

Hover an item to compare its vendor value with the estimated proceeds of a faction auction. Bag tooltips use the hovered stack. Items and owned-value details use up to one unbound stack from bags, then bank stock if bags are empty. A generic item link uses one unit.

Hold **Shift** for the [5% faction cut](https://umbralmarket.com/forever/auction-houses), break-even price, advantage and potential deposit loss for the selected duration. A sale returns the deposit. An expired listing loses it. Estimates use the latest recorded price and cannot predict a sale.

The default minimum advantage is **5 silver per listing**. Smaller gains favor the vendor. A qualifying gain that one expiry could erase is marked marginal. Adjust the minimum from any profit to 1 gold or disable recommendations in Settings. All selling stays manual.

## Pricing and troubleshooting

At a faction capital auction house, choose **Scan AH** and leave it open until the scan finishes. Scans have a 15-minute cooldown. A local scan wins a timestamp tie. A newer Auction House search updates just the items it prices. Tooltips show **AH search** and the age of that result. The full scan and its history keep their original timestamps. Prices are minimum unit buyouts for the selected market. Variants can share a base price. A dash means information is unavailable.

Visit the character bank, Blizzard’s Auctions tab and the full inbox to refresh holdings. Incomplete data can leave estimates partial. Sold items are excluded from owned quantity. Ordinary mail, equipment, unpriced items and account or guild banks are excluded from net worth. Use `/ne status` to check the market, snapshot age and rejected auction results.

## Optional companion

An addon update can replace generated `Data.lua` with the empty bundled file. Check the companion points to the active `_forever_/Interface/AddOns/NativeEconomy` directory and the correct market. Choose **Refresh now** to restore the validated cache, then **Reload local data** in Dashboard. The button reloads the UI and reads the local file. Only the companion downloads data.

Use `/ne status` for Peacebloom (2447), or `/ne status <itemID>`. Accepted timestamps describe the entire market. The item lines count positive observations in the last 90 UTC days and 24 hours. Coincident times share one chart point. Provider coverage varies by item. Intraday coverage accumulates from companion snapshots. The item status reports the selected source and age or explains why no estimate is available.

The optional Windows x64 companion reports the market, installation, last attempt, last successful download, next permitted refresh, snapshot age and coverage. It checks [Umbral Market](https://umbralmarket.com/forever) hourly while open and skips unchanged snapshots. It can minimize to the system tray.

Download [NativeEconomy-Companion.exe](https://github.com/buelbuel/NativeEconomy/releases/latest/download/NativeEconomy-Companion.exe) from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases). See the [companion guide](tools/companion/README.md) for market selection and updates.

[Changelog](CHANGELOG.md) · [CurseForge description](curseforge/description.md)

Extracted from [NativeUI Economy at f3bc143](https://github.com/buelbuel/NativeUI/tree/f3bc1438c698383b6d1fcb66a77dd6b745d56e62/NativeUI_PriceHistory). The original project provided no separate license for this code. No new license is granted here.

## Development references

Market and Profit remain archived on `feature/market` and `feature/profit`. The [Sales and Split Ledger research, including AHT and Forever Profiteer ideas](https://github.com/buelbuel/NativeEconomy/blob/7d7462ddcd26a734974f6a0905a9414ee4d687d7/docs/sales-and-split-ledger.md) are deferred design work. The current History view uses recorded transactions and opens the price chart directly.
