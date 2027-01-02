# NativeEconomy

**Understand your economy.**

Development build `1.5.0-alpha.15` for manual testing. This addon has its own Settings page and needs no other NativeSuite addon.

Market prices, wealth and auction tracking for World of Warcraft: Forever. Part of [NativeSuite](https://github.com/buelbuel/NativeSuite). Works independently.

## Features

- **Overview** tracks Gold, Net Worth, inventory, bank, auctions and wealth history. Hover a balance or the estimate status for details.
- **Market** opens Favorites or All Items. Favorites mirrors Blizzard’s list. Filter it without changing native favorites. In All Items, enter a name, item ID or link and press Enter or Search. Name searches return up to 100 locally known matches.
- **Inventory** shows unbound bags and the last verified bank snapshot, including bound bank items. Only unbound items contribute to net worth. Market and Inventory share the price inspector, including Market Value, Latest Price, owned quantity and value, chart, depth and market link.
- **Activity** uses the full width for Listings, Transactions and Sales by Item. Hover for details. Select a row and choose **Inspect Item** to open Market → All Items. Unconfirmed IDs, including name-only matches, stay visible with inspection disabled. Return through Activity to resume your previous view.
- Item tooltips show unit and stack prices. Recipe estimates use required materials, minimum output and a 5% auction commission. Deposits and optional materials are excluded.

## Installation and controls

Use the supplied development ZIP for manual checks. [Published downloads](https://github.com/buelbuel/NativeEconomy/releases) are separate. Extract `NativeEconomy` into `Interface/AddOns`. Check for `Interface/AddOns/NativeEconomy/NativeEconomy.toc`.

New installations open on **Overview**. Use `/ne`, the addon compartment or the Combined Backpack coin to toggle the last view. Older saved tabs open their corresponding view. Search, selection and sort are separate per list during the session.

| Command | Destination |
| --- | --- |
| `/ne wealth` or `/ne gold` | Overview |
| `/ne search` | Market → All Items |
| `/ne <name, item ID or link>` or the inspection binding | Market → All Items with the requested search |
| `/ne history` | Activity → Transactions |

In **Settings → Keybindings → NativeEconomy**, assign a free keyboard key to **Inspect hovered item**. Outside combat, hover a bag item, profession output or reagent, or Auction House item and press that key. No mouse click is needed. The binding starts unassigned.

**Use the keyboard binding in bags.** Blizzard owns bag clicks and may use, equip, sell, transfer or open an item even with Alt held. NativeEconomy ignores that gesture for bag inspection. Alt + right-click remains a secondary shortcut on supported profession and Auction House controls. It does not cancel Blizzard actions. Use `/ne status` to check the binding and latest inspection result.

During combat you can open the prepared panel to inspect history and cached prices. Bag quantities use the last unbound inventory scan. Scans, reloads, dragging and docking changes wait until combat ends. A login during combat defers panel and coin creation until combat ends. The coin sits beside the Combined Backpack close button and disappears with that frame in separate-bag mode.

Use `/ne options` to open **Settings → AddOns → NativeEconomy**. Choose Native (default) or Modern for the addon window, the default chart period, docking and tracking options.

- **Native** uses Blizzard’s Combined Backpack background and controls. **Modern** uses an integrated tab strip, compact scrollbar and charcoal controls. Hover a Favorites row for the time of its last AH Favorites count. Both use the same four tabs.
- Set width and scale in `/ne options`. Floating remembers the character’s position. **Reset position** centers it. Docking follows the Auction House (right by default) or Combined Backpack (left by default). Choose a side for each. The window opens and closes with its target.
- Market and Inventory keep the inspector beside the list. Activity uses full-width tables. If the chosen side cannot fit the window and tabs, the window temporarily floats. Reduce width or scale, or choose the other side. Opening manually with the parent closed also floats. Dragging while floating saves that position.

## Reading the wealth chart

Open `/ne wealth` to compare **Net Worth** (mint) and **Gold** (gold) on a shared scale. High, low and change describe Net Worth only. Change compares the first and last available valuations in the selected window. One valuation has no change and a zero opening balance has no percentage. Net worth includes estimates and pending proceeds. Its change is not realized profit.

Mint tracks Net Worth and gold tracks cash. Both use the same right-hand currency scale. The fill below Net Worth ends at the labeled floor, which can be above zero. Colored labels show the latest recorded amounts for each series in the window. Short pointers keep nearby labels tied to their original heights.

## Reading the charts

Straight segments connect comparable records across reloads, combat, logout and irregular sampling. The line and fill between records are visual interpolation. Hover snaps to a saved observation. A dashed line bridges comparable readings around a missing balance. Hover explains the gap. A numeric partial valuation remains a reading. Incompatible markets break the line and fill. The first point has no incoming line unless an earlier comparable reading is available.

A previous reading can establish the left boundary without entering High, Low or Change. **Prev** identifies a last-known value when there is no reading in the period. A horizontal reference has no new observations. An isolated reading appears as a short tick at its timestamp. A blank history shows an empty state.

Item charts show **base-item** observations in gold, even when the inspector above shows an exact variant. **Low** identifies a dated daily low. **MV** is the current base-item Market Value. The dashed mint guide appears only within the observed chart scale. It does not reconstruct past valuations or contribute a sample. Hover shows the current reference separately. Market Depth still shows recent local listings only.

Read the right axis in gold (g), silver (s) and copper (c). The 24h grid follows whole local hours. Longer windows follow calendar boundaries in UTC for items and local time for wealth. Timed observations show local timestamps on hover. A daily low has a UTC date only.

Hover for amounts and recorded components. Hold Shift over the same point for exact timed observations, recorded valuation details and full partial-valuation reasons. Older observations cannot supply missing component values. Unpriced units, an incomplete bank read or expired listings can reduce the estimate until coverage returns. Hover **Details** for observation dates, unpriced holdings and unresolved bank, auction or mail records. Compare components and warnings on either side of a spike before attributing it to a transaction.

## Market Value

**Latest Price** is the winning observed ask or dated daily reference. **Market Value** estimates a unit's economic worth. The Market Value column, inventory, bank, unsold auction assets, recipe inputs and output, and selling comparison use Market Value. The tooltip shows the latest price separately when it differs. Its source and age describe that observation alone. Actual listings, chart observations, gold, pending proceeds and confirmed transactions retain their own amounts.

For each base item, take the lowest positive unit ask or daily low available for each UTC date. Combine retained local and Umbral observations, including the latest price. Repeated searches, snapshot reimports and overlapping history rows get one vote in total per day. The same price observed on another date is evidence for that date. Take the median of the seven most recent **observed** dates. Ignore gaps. For an even count average the middle pair and round half copper up. Use one day's low on its own and show a dash with no knowledge.

For five daily lows of 28, 30, 29, 27 and 28 copper, a sixth day at 5 gives 28 copper. A sixth day at 200 gives 29 copper. Sustained changes replace earlier days. A cheap listing can set a whole day's low, and one or two dates give little outlier protection. An increase may take several observed days to register. This measures asking-price lows, with no sale or volume data.

A matching variant uses its own last ask. Hover **Owned** or **Owned Value** for the quantity breakdown and the shared price used across variants. Otherwise the shared base estimate is indicative and can include other variants. Links identify suffixes only. Owned quantities aggregate all variants, so their estimated total always uses the base value. The chart uses base-item observations and the current base-item Market Value guide.

The first valuation reads that item's retained archives and saves up to seven compact day/low pairs on the market's base record. These survive chart pruning and inactivity. History already lost before first valuation cannot be reconstructed. Characters can add evidence as their local history becomes available. Session results are cached by item and refreshed on relevant new observations. No periodic market pass is needed.

New wealth samples carry `valuation=1`. The first Market Value reading can change Net Worth without a transaction. Prior balances remain as recorded under normal retention. Crafting margins include owned materials at Market Value and are estimates only.

Use `/ne price 2447` or `/ne price ` followed by an item link to compare the latest observation, basis, contributing dates, fallback and Market Value. The count measures daily representatives or one exact variant observation.

## Saved prices, history and depth

A scan in town, a search for one item or a companion import adds to your account’s price knowledge. Leave the capital for weeks and those prices still support tooltips, crafting, selling advice and Net Worth. The source and age appear together. They describe the observation, not a promise that an auction is still available.

Forever has separate faction houses for each region and realm type. Characters using the same house share saved estimates. At first login on each character, NativeEconomy reads its existing scan and search history, including chart boundaries. WoW only loads one character’s save at a time. No new scan is needed. Wealth, transactions, Favorites and local chart samples remain with the character.

The newest valid observation for an item wins. At the same timestamp a direct ask takes priority over a UTC daily low, then local data wins a tie. Missing listings and invalid prices leave the previous estimate intact. A daily low has a date only. Downloading or reloading never changes the observation time. Favorites and auction entries can use detailed search keys, and scans can distinguish random suffixes. Charts, aggregate holdings and companion data use base item IDs.

In Market or Inventory, switch between **History** and **Market depth** in the shared inspector. Searches retain quarter-hour closes for 24 hours, the preceding change within a bucket and daily lows for 90 UTC days. The account also retains compact Umbral history. Older chart data rolls off independently of saved prices. Hover a point for its source and time.

Depth shows the latest complete local scan or detailed search, including quantities and cumulative supply. A specific search can cover just one variant. Commodity results may group listings. Browse and companion prices supply no depth.

**Market depth** requires actual local listings less than 60 minutes old. Last-known prices cannot supply depth, confirm a listing or change a recorded transaction. Check the Auction House before trading.

## Recipe margins

Hover the signed amount on a profession row for **Crafting Margin**. The tooltip shows output after the AH cut, material value and estimated margin per craft. The margin takes only the space needed for its amount. Green indicates a gain, red a loss and neutral text a zero or unavailable estimate. The ≥ sign uses minimum output for a variable yield. A dash means the recipe cannot be priced. For supported recipes the tooltip identifies the first item without a price.

Required materials count at their full market cost even when owned. Forever exposes offers at the open merchant and an item's vendor resale value. Neither establishes a generally available purchase cost. Missing quotes therefore stay unknown. These margins do not track realized profit.

## Activity

**Listings** shows the last observed owned auctions with quantities, status, bids, buyouts and remaining time. Incoming payments have their own column. Check the AH and mailbox timestamps below the list. Historical periods and financial summaries apply only to Transactions and Sales by Item.

Enable wealth tracking, visit Blizzard’s Auctions tab and check the mailbox. Open `/ne history` and choose **24h**, **7d**, **30d** or **90d** (default). The summary covers all retained activity first recorded during that rolling period for this character and market. Payment updates stay with the original recording date. Search and filters change rows only. The price chart has its own period.

**Transactions** starts newest first. Filter by All, Sales, Purchases or Returns. Amount shows the recorded or expected payout including any deposit refund, net proceeds if payout is unavailable, purchase cost or confirmed deposit loss. Hover for the original breakdown, payment state and any exclusion. Payable mail may still be in the mailbox. Collection is inferred only from available letter evidence.

**Sales by Item** ranks identified sales by known Net Sales. Click a heading to sort, search by name or ID, and choose Inspect Item after selecting a row. Sales with uncertain IDs stay in Transactions. Distinct recorded variants have separate rows. Hover for the variant, pending payouts and matched units. Price charts remain base-item history.

| Metric | What it counts |
| --- | --- |
| Net Sales | Payable and inferred-collected proceeds after commission, excluding refunded deposits. |
| Purchases | Known confirmed purchase expenditure. |
| Lost Deposits | Attributable recorded losses on fully returned listings. No proportional loss on remainders. |
| Net Auction Flow | Net Sales less purchases and lost deposits. This measures recorded activity. Actual cash collection dates and acquisition costs are unavailable. |
| Pending | Known unpaid payouts, possibly including refunded deposits. Excluded from flow. |
| Units Sold | Known sold quantities including pending sales. Active listings and returns do not count. |
| Avg. Net | Sum of payable or inferred-collected net proceeds divided by units from those same sales with both fields known. Rounded half up to whole copper. |

Hover the summary for coverage, known gross sales before commission across payment states, missing fields and exclusions. **Known subtotals** can omit amounts on either side of the calculation. A dash means no supported value, including when there are no matching records. Zero requires recorded evidence or an exact balance of known terms. Tracking gaps and mail already removed can leave no record at all.

See the [transaction audit and manual acceptance checklist](docs/alpha-14-transaction-evidence.md). Alpha.13 chart visuals received owner acceptance. Incomplete and excluded transactions still need verification in Forever before the Alpha.16 Overview work.

The experimental realized-profit and acquisition-cost tracker is preserved on [feature/profit](https://github.com/buelbuel/NativeEconomy/tree/feature/profit), but is not part of the main addon. Recipe and auction-versus-vendor estimates remain available.

## Selling recommendations

Hover an item to compare its vendor value with the estimated proceeds of a faction auction. Bag tooltips use the hovered stack. Inventory and owned-value details use up to one unbound stack from bags, then bank stock if bags are empty. A generic item link uses one unit.

Hold **Shift** for the [5% faction cut](https://umbralmarket.com/forever/auction-houses), break-even price, advantage and potential deposit loss for the selected duration. A sale returns the deposit. An expired listing loses it. Estimates use Market Value and cannot predict a sale.

The default minimum advantage is **5 silver per listing**. **Estimated Net** uses Market Value after the AH cut. **Small AH gain** means the auction pays more than the vendor if it sells, but the difference falls below your minimum. **Vendor better** means the vendor pays more. Equal amounts show **Same return**. A qualifying gain that one lost deposit could erase shows **AH gain at risk if unsold**. Adjust the minimum from any profit to 1 gold or disable recommendations in Settings. All selling stays manual.

## Pricing and troubleshooting

At a faction capital auction house, choose **Scan AH** and leave it open until the scan finishes. Scans have a 15-minute cooldown. A local scan wins a timestamp tie. A newer Auction House search updates just the items it prices. Tooltips show **AH search** and the age of that result. The full scan and its history keep their original timestamps. Observed asks are minimum unit buyouts for the selected market. Variants can share a base price. A dash means information is unavailable.

Visit the character bank, Blizzard’s Auctions tab and the full inbox to refresh holdings. Incomplete data can leave estimates partial. Sold items are excluded from owned quantity. Ordinary mail, equipment, unpriced items and account or guild banks are excluded from net worth. Use `/ne status` to check the market, snapshot age and rejected auction results.

## Optional companion

The companion is optional. NativeEconomy ships without third-party market data. Your own AH scans and searches build lasting knowledge. Once imported, prices survive closing or uninstalling it and replacing or removing `Data.lua`. Before updating an older version, back up a generated export if you have never imported it into this build. The ZIP includes an empty stub. Check the companion points to the active `_forever_/Interface/AddOns/NativeEconomy` directory and the correct market. Choose **Refresh now** to restore the validated cache, then **Reload local data** in Overview. The button reloads the UI and reads the local file. Only the companion downloads data.

Use `/ne status` for Peacebloom (2447), or `/ne status <itemID>`. Accepted timestamps describe the entire market. The item lines count positive observations in the last 90 UTC days and 24 hours. Coincident times share one chart point. Provider coverage varies by item. Intraday coverage accumulates from companion snapshots. The item status reports the selected source and age or explains why no estimate is available.

The optional Windows x64 companion reports the market, installation, last attempt, last successful download, next permitted refresh, snapshot age and coverage. It checks [Umbral Market](https://umbralmarket.com/forever) hourly while open and skips unchanged snapshots. It can minimize to the system tray.

Download [NativeEconomy-Companion.exe](https://github.com/buelbuel/NativeEconomy/releases/latest/download/NativeEconomy-Companion.exe) from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases). See the [companion guide](tools/companion/README.md) for market selection and updates.

[Changelog](CHANGELOG.md) · [CurseForge description](curseforge/description.md)

Extracted from [NativeUI Economy at f3bc143](https://github.com/buelbuel/NativeUI/tree/f3bc1438c698383b6d1fcb66a77dd6b745d56e62/NativeUI_PriceHistory). The original project provided no separate license for this code. No new license is granted here.

## Development references

The experimental Market and Profit implementations remain archived on `feature/market` and `feature/profit`. The [Sales and Split Ledger research, including AHT and Forever Profiteer ideas](https://github.com/buelbuel/NativeEconomy/blob/7d7462ddcd26a734974f6a0905a9414ee4d687d7/docs/sales-and-split-ledger.md) provide historical context. See the [Alpha.14 transaction review](docs/alpha-14-transaction-evidence.md) for what the current records support. The Market tab groups existing Favorites and search functionality.

## Alpha.15 manual checks

Owner verification in Forever remains open. Use the same character, market and observation window for financial comparisons.

| Check | Expected in the client |
| --- | --- |
| A | Open a fresh installation. Verify four primary tabs with Overview selected. |
| B | Compare balances, chart periods, hover, details, Scan AH and Reload local data with Alpha.14. |
| C | Check Favorites stars, sorting, cached quantities and observation times against Blizzard Favorites. |
| D | Submit All Items searches by name, ID and suffix link. Check the inspector and bounded results. |
| E | Switch Market views mid-search. Restore the Favorites filter and selection without stale results. |
| F | Verify Inventory bag and bank quantities, bank snapshot date, valuation and inspector. |
| G | Open Listings. Check full-width rows, incoming amounts, time remaining and AH/mail status without period controls. |
| H | Check Transactions filters, all four periods, sorting, statuses and evidence including unknowns. |
| I | Compare Sales by Item quantities, unit averages, net amounts and variant groups with Alpha.14. |
| J | Compare all six metrics and coverage counts for identical records. Search and filters affect only the rows. |
| K | Select each kind of Activity row and use Inspect Item. Check exact variant where supported and base chart context. |
| L | Select an unresolved transaction. Expect a visible row, disabled inspection and an explanation. |
| M | Return to Activity. Verify view, selection, period, filter, search and sort when the record is still present. |
| N | Test commands, addon compartment, backpack coin, inspection binding and supported AH and profession gestures. |
| O | Dock on either side of the AH and Combined Backpack, close and reopen, then float. Check placement and active view. |
| P | Check Native and Modern at minimum and maximum widths and different scales for clipped controls or cells. |
| Q | Test login, launcher use, cached views and deferred docking across combat transitions. Check for protected-action errors. |
| R | Upgrade from each prior last-tab preference. Compare retained prices, holdings, favorites, wealth and transactions. |
| S | Resize and switch rapidly during searches, price refreshes and item loads. Check for stray controls, duplicate rows and hidden inspectors resurfacing. |

## Alpha.9 development notes

Use `/ne status` for the active market, retained base and variant counts, their observation range, current listing depth and companion state. Import counts describe valid current inputs and accepted time axes, including repeats. They do not count changed estimates. A missing export is normal. Database totals are calculated on demand.

Use `/ne price 2447` or type `/ne price ` and shift-click an item link. Compare with `/ne status 2447` for chart coverage. Dates are UTC. A daily low has no known time of day. A later UTC day can supersede an earlier direct ask. At equal timestamps direct wins, then local. An open daily low can decrease. Exact keys win within their own series even if the shared base estimate is newer.

Links identify random suffixes only. A native AH key can also include level and pet species. Searches for a variant contribute to the shared item estimate. A base fallback cannot establish the exact variant, an executable listing or a sale. Local and Umbral lines show the latest surviving base evidence in this character's history and the account database. Losing observations can be unavailable, especially across characters. No second permanent price log is kept.

Each character imports its legacy market records once before pruning. Unchanged aligned companion rows can skip decoding. A changed time axis can still require rebuilding many rows at login. Decimal history rows require positive whole copper amounts of at most 14 digits to avoid scientific notation in Lua 5.1. Only install trusted companion files. Data.lua executes as Lua before table validation.

### Owner acceptance in Forever

The owner accepted alpha.9 for normal gameplay with 7,871 items and 27 variants. They verified local versus Umbral selection, updates and play without the companion, full restart and multiple character switches. Exact durations, export removal, incomplete imports, cross-market isolation, long-term retention and other unreported checks remain open. Record the market, item, amount and UTC stamp before and after each check.

| Check | Action and expected result |
| --- | --- |
| A | Import, close the companion and play away from the AH for four hours. Prices, crafting and selling estimates remain usable. |
| B | Reload the UI. Amounts and original observation timestamps survive. |
| C | Quit fully and restart. Saved prices remain. |
| D | Switch to a character on the same market. Shared prices appear immediately. |
| E | Switch faction or market. Only that market's observations appear. |
| F | Load a newer incomplete snapshot twice. Missing items retain prices and repeats leave estimates unchanged. |
| G | Back up Data.lua after import, remove it and restart. Saved estimates remain. Restore the file afterward. |
| H | Compare an older local ask with newer Umbral data using `/ne price`. Check the rules above, then compare two suffixes and their depth. |
| I | Return after several days without scans. Known prices remain available. |
| J | Hold quantities, gold, listing state and price inputs fixed across former freshness thresholds. Net Worth stays unchanged. |
| K | Hover for 30 seconds, move rapidly between bag slots and pause again. Expect stable height, correct item, no flicker or duplicate lines. |
| L | With history unavailable, valid current data still imports. A rejected or wrong-market export leaves saved knowledge usable. |

## Alpha.10 observation sources

- Replication takes the lowest open unit buyout per base item and separately per visible random suffix. Complete AH searches take the lowest commodity unit price or rounded unit buyout for the requested native key. A search also updates the shared base item. Search archives retain quarter-hour closes, a prior change and daily minima. Scan archives retain timed snapshots and daily minima.
- The companion selects positive base rows with empty bkey and minimum minp. Current and hourly rows can describe the same provider snapshot at items.TS. The daily series contains minp by UTC date, without a time of sale or listing. No row supplies a completed trade or a volume-weighted average.
- Exact keys retain one winning observation. Through alpha.11 the chart median summarized plotted points, excluding predecessors. Alpha.12 replaces that guide with current Market Value. The valuation formula is unchanged.

### Alpha.10 manual checks

The owner verified Market Value presentation in normal play. The individual edge cases below still need confirmation in Forever.

| Check | Expected result |
| --- | --- |
| A | Inspect a traded material. Compare daily inputs and stable Market Value with the latest ask. |
| B | One cheap listing changes the latest ask with limited effect across many dates. |
| C | One high ask leaves a well-sampled inventory estimate representative. |
| D | Sustained changes across observed dates move the median. |
| E | One observation supplies the estimate. |
| F | Unknown item shows no price, never a zero estimate. |
| G | After weeks away, saved Market Value remains usable. |
| H | Compare suffix links and native keys. Exact asks stay separate and base fallback is labeled. |
| I | Compare item lists, inventory, recipe inputs and selling net using the same basis and relevant quantities and fees. |
| J | Check confirmed transactions against their original amounts. |
| K | Play and restart without the companion. Both latest and estimated prices remain usable. |
| L | Hover for 30 seconds and switch slots rapidly. Check stability and correct amounts. |
| M | Compare old wealth readings before and after upgrade. Prior balances remain intact, with new readings identified separately. |

## Alpha.11 manual checks

Owner verification in Forever is pending for all checks below.

| Check | Expected result |
| --- | --- |
| A | Hover an ordinary item. Market Value comes first. Latest Price appears only when different. Daily lows are identified. |
| B | Compare a cheap item with a positive AH gain below 5 silver at default settings. Expect Small AH gain. Also check a tie, a vendor win and deposit risk. |
| C | Check a stack against unit value, vendor total, commission and the whole-listing minimum. Hold Shift for details. |
| D | Hover for 30 seconds and switch slots quickly. Check for stable sizing, correct values and no duplicate lines. |
| E | Check profitable and loss-making recipes for green and red amounts. |
| F | Verify output quantity, minimum yield, owned material cost, margin and a missing reagent price on hover. |
| G | Compare Overview totals, Gold and Net Worth, High, Low, Change and each period with the existing history. |
| H | Old observations remain usable without freshness warnings. |
| I | Play and restart without the companion. Saved estimates remain available. |
| J | Bind a free keyboard key and inspect bags, including equipment and lootable items, without clicking. Verify no item actions occur. Check profession and AH inspection separately. |
| K | Check both appearances at narrow and wide settings. Verify currency alignment, sorting, suffix selection, owned totals, docking and header readability. |
| L | Enter and leave combat with bags open. Check launcher placement, tooltip stability and protected-action errors. |
| M | Hover Details during uncertain listings or incomplete mail. Verify each unresolved issue remains visible and amounts reconcile after confirmation. |
| N | Upgrade an existing installation. Compare price history, Market Value, wealth, Favorites and actual transactions with prior records. |

## Chart rendering and verification

The shared renderer pools native lines and textures. It keeps first, low, high and last readings per time column for drawing while retaining original samples for hover. In a burst of more than 32 balance records in one second, hover compares a bounded selection including the first and last. Line thickness and endpoints use [Forever SimpleLine](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleLineAPIDocumentation.lua). No custom antialiasing is applied. The uniform translucent fill uses shared pixel boundaries and [texture vertex offsets](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleTextureBaseAPIDocumentation.lua). A line can cover another line or the guide at identical values. Read the separate labels or hover for exact values.

All visual checks below require owner verification in Forever.

| Check | Expected in the client |
| --- | --- |
| Overview | Try 24h, 7d, 30d and 90d. Compare both lines, legend, Net Worth High, Low and Change against the recorded balances. Only Net Worth has a fill. |
| Item history | Try all four periods from Market and Inventory, then through Inspect Item in Activity. Check the gold series, daily lows and current base-item MV against the inspector and `/ne price`. Check a suffix item. Toggle Market Depth separately. |
| Boundaries | Check empty, single, sparse and predecessor-only periods. Verify no backward extrapolation, no invented hover points and no predecessor in statistics. |
| Session changes | Compare before and after combat, reload, logout and a long absence. Check steady line opacity, no vertical bands and no fill across incompatible markets. |
| Scale | Check copper-only prices, flat histories, large gold amounts and a nonzero floor. Bring latest values close together. Verify pointers, currency precision and label separation. |
| Appearance | Check Native and Modern over busy world text at minimum, default and maximum window widths and scales. Check floating and docked heights, grid alignment, clipped endpoints and joins. |
| Dense history | Inspect known spikes and troughs in a long period. Hover for original times, amounts, item sources, both balances, valuation method and available breakdowns. |
| Redraw | Rapidly switch items and periods, resize, close during drawing and reopen. Check for stale lines, fills, crosshairs, badges, guides or missing controls. |

## Alpha.13 manual checks

Alpha.12 received initial visual review. These checks remain open for the owner in Forever.

| Check | Expected in the client |
| --- | --- |
| A | Compare wealth over 24h, 7d, 30d and 90d. Verify High, Low and Change against actual in-window observations. |
| B | Hover a Gold-only row between valuations. Look for uninterrupted Gold, a dashed Net Worth connection and an unavailable balance. Check numeric partial readings remain visible. |
| C | Check an incompatible market between readings. Neither stroke nor fill should cross it. |
| D | Inspect steep and flat fills at several UI scales for seams, dark joins or isolated segments. |
| E | Check whole hours, midnight and longer calendar intervals against grid lines and local or UTC dates. |
| F | Resize near coincident values. Follow each right-side label to its true level and verify copper precision. |
| G | Compare wealth hover with and without Shift against saved components, exact time, method and full warning. |
| H | Toggle Shift repeatedly without moving the cursor. Details should expand and collapse immediately. |
| I | Compare item source, observed price, variant and current Market Value. Daily lows should show only a UTC date. |
| J | Check empty, single and sparse histories and last-known predecessors. Look for blank time before the first record. |
| K | Check large datasets for responsiveness, preserved extrema and hover on original records. |
| L | Switch items and periods rapidly, resize, close mid-draw and reopen. Check for stale geometry or hover. |
| M | In Native and Modern, check all tabs and the docked and floating inspector for clipping and overlap. |
| N | Compare long recipes with small and large margins, both signs, zero and unknown. Scroll, disable and re-enable to verify native labels, counts and icons. |
| O | Hover a bag item for 30 seconds. Check for flicker, duplicate lines and changes to unrelated Blizzard tooltips. |
| P | Enter and leave combat. Verify inspection restrictions, native clicks and profession row recovery. |
| Q | Compare saved market prices, wealth readings and transactions before and after reload, restart and character changes. Check operation without the companion. |
