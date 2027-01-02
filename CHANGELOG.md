# Changelog

## 1.5.0-alpha.15 (development)

- Organize navigation into Overview, Market, Inventory and Activity. Restore the corresponding view from previous last-tab preferences.
- Combine Favorites and explicit All Items search in Market. Share the existing price inspector with Inventory.
- Expand Listings, Transactions and Sales by Item across the window. Separate incoming amounts from bids and buyouts. Keep Alpha.14 totals and coverage.
- Select an Activity row and use Inspect Item to open Market. Keep unresolved records visible and explain unavailable inspection.

## 1.5.0-alpha.14 (development)

- Add rolling 24h, 7d, 30d and 90d History summaries by first recorded date. Separate payable net sales, purchases, lost deposits, pending payouts and known sold units.
- Add sortable By Item sales and matched unit averages beside Transactions. Both reuse search and the price inspector.
- Preserve observed fill counts during payment transitions. Keep uncertain copies visible and explain missing or excluded evidence on hover.

## 1.5.0-alpha.13 (development)

- Bridge missing balances with dashed connections between comparable observations. Preserve market breaks and explain gaps on hover.
- Align strokes and fill edges, tighten currency labels and place time ticks on whole hours and calendar boundaries.
- Keep chart hover compact. Hold Shift for precise times and recorded valuation details. Distinguish daily lows from timed prices and current Market Value.
- Fit recipe margins to their contents, restore native row widths, color estimates by sign and constrain inspector labels.
- Update the roadmap and document the evidence available for a future History audit.

## 1.5.0-alpha.12 (development)

- Connect comparable readings across sessions and irregular intervals with consistent strokes and a uniform primary fill. Keep gaps for missing balances and incompatible markets.
- Add an opaque charcoal chart surface, adaptive time and currency grids, a right-side scale and separate latest-value labels. Keep Gold and Net Worth together.
- Show current base-item Market Value as a dashed mint reference in place of the chart median. Preserve original observations, hover details, prior readings and independent Market Depth.

## 1.5.0-alpha.11 (development)

- Label Market Value, Latest Price and Estimated Net consistently. Distinguish small AH gains, ties, vendor wins and deposit risk. The default minimum remains 5 silver per listing.
- Simplify Crafting Margin and Owned Value explanations. Keep uncertainty about holdings, auctions and mail in Net Worth details.
- Use the configurable Inspect hovered item binding in bags. Alt + right-click inspection remains available on supported profession and AH controls.
- Clarify settings and optional updates. Remove bundled market data from the roadmap.

## 1.5.0-alpha.10 (development)

- Estimate Market Value using the median of the last seven observed UTC daily asking-price lows, one minimum across sources per date. Average the middle pair for even counts, rounding half up. Retain sparse dates across gaps, use a single low alone and leave unknowns blank. Exact variants use their own last ask, with a labeled base fallback when missing.
- Apply Market Value to lists, estimated assets, crafting and selling. Preserve historical balances, raw chart and listing data and confirmed transactions. Mark new wealth readings.
- Compare Market Value and the latest observation in item details, tooltips and `/ne price`. Preserve suffixes in item-link searches.

## 1.5.0-alpha.9 (development)

- Inspect retained estimates with `/ne price` and check database coverage, import counts and listing depth with `/ne status`.
- Check item identity before using variant keys and hide mismatched listing depth in the inspector.
- Ignore copper values too large for decimal history storage and skip empty current-only timestamps.

## 1.5.0-alpha.8 (development)

- Draw prices, selling advice, the seven-day median and observation details together to prevent tooltip height changes during hover. Skip redundant tooltip rebuilds on repeated Auction House updates.

## 1.5.0-alpha.7 (development)

- Share retained prices across characters on the same faction market. Import existing scan and search history as each character logs in. Merge companion observations and keep compact provider history across export replacements.
- Keep estimates available indefinitely. Show neutral source and age information and the oldest contributing price for holdings and recipes. Identify missing reagents or outputs. Listing depth still requires recent local observations.
- Show the actual snapshot time and age in the optional Windows companion. Save new prices even when daily history is unavailable and treat cached downloads and cooldowns as normal.

## 1.5.0-alpha.6 (development)

- Bind **Inspect hovered item** in Blizzard Keybindings for bags, professions and Auction House items. Check Alt + right-click on release and report the last inspection in `/ne status` without repeated chat warnings.
- Draw wealth and price history with one renderer in Native and Modern. Keep actual observations connected, use lighter unshaded segments for uncertain intervals and show prior values when a period has no new readings.
- Keep the latest recorded faction price and estimated values as prices age. Show the source and age in the inspector and the oldest contributing price on Dashboard and recipe tooltips. Local depth still expires after an hour.

## 1.5.0-alpha.5 (development)

- Move Net Worth high, low and change under the asset totals. Show snapshot age and coverage in the footer and shorten the button to “Reload local data”.
- Align the Net Worth fill, keep tracking gaps visible and refine line weights, grid lines, item price guides and depth bars. Keep recorded timestamps and incoming balances.
- Show a single delay note with the snapshot age in tooltips. Keep usable quotes, estimated proceeds and selling advice available until expiry.

## 1.5.0-alpha.4 (development)

- Restore incoming Gold and Net Worth lines independently. Include visible boundaries in the scale, keep last-known balances separate from new observations and move scale details to hover. Align neighboring gradient edges and keep lines readable at smaller UI scales.
- Prepare the Economy window outside combat for read-only inspection. Keep bag scans, auction actions, reloads and docking changes guarded.
- Place one coin beside the Combined Backpack close button. Leave Blizzard’s search field and sort control untouched.

## 1.5.0-alpha.3 (development)

- Restore Net Worth and Gold together with one scale, a shared hover timestamp and a Net Worth summary. Remove the metric selector and its preference.
- Reconnect legacy observations and preserve each series’ peaks and lows when reducing dense history. Use faint connectors across known interruptions and missing values. Leave saved observations intact.

## 1.5.0-alpha.2 (development)

- Choose Net Worth or Gold on the Dashboard. Compare recorded highs, lows and changes over 24h, 7d, 30d or 90d on a labeled, dynamically scaled step chart.
- Hover for the exact observation, recorded components and estimate warnings. Leave breaks in tracking visible. Keep item and transaction price charts separate.
- Keep successive balance changes within a quarter hour and record available component values and continuity for new observations. Existing history is not backfilled. Busy characters may have larger SavedVariables within the existing 90-day retention period.

## 1.5.0-alpha.1 (development)

- Select the newest usable price per item. Keep local quotes and depth under one hour. Mark Umbral estimates delayed at 90 minutes and remove them from current values at 180 minutes.
- Show recipe costs, post-commission proceeds, margin, oldest observation and missing prices on hover. Refresh open rows as quotes age. Mark delayed selling comparisons explicitly.
- Explain current and expired prices in item diagnostics and clarify the dashboard's local reload action.
- Check publication time before downloading bulk data. Report snapshot age, coverage, attempt times and whether data changed. Retain the previous export when validation or downloads fail.

## 1.4.1-alpha.1 (development)

- Apply the local choice to the addon tooltip at login and paint the window once its controls exist.
- Restore native tab text anchors when leaving Modern. Keep History charts, docking and tracking independent of appearance.

## 1.4.0

- Restore Blizzard backpack artwork in Native. Modern integrates the tabs, close control, search fields, scroll thumb, lists and charts.
- Align dashboard metrics and the backpack launcher. Include the tabs in dock height and show the source and age of observed availability.
- Refresh bags when new listings arrive, exclude ambiguous duplicate payouts from estimates and refresh indicators at the delayed-price boundary. Keep History focused on transactions and price charts.

## 1.3.4

- Show the shared item price chart directly when selecting a History transaction. Remove the redundant transaction details panel and its toggle; retain invoice information in row tooltips.
- Expand the History search field and hide market-depth controls in the History tab.

## 1.3.3

- Replace the profit and cashflow interface with a compact transaction history: item, quantity, type, recorded amount and date, plus simple filters and details.
- Remove FIFO acquisition tracking, crafting-cost attribution and loot accounting from the runtime. Preserve the complete implementation on `feature/profit`.
- Retain auction and invoice reconciliation, price history, wealth tracking, recipe estimates and vendor comparisons.

## 1.3.2

- Retain hourly Umbral snapshots as explicitly delayed valuation references from 60 minutes up to three hours after observation. Keep local quotes and depth limited to one hour.
- Require fresh quotes for selling recommendations and crafting profitability; show delayed prices in the dashboard, lists, inspector and tooltips.
- Clarify companion snapshot validity without increasing download frequency.

## 1.3.1

- Remove the experimental Market tab and its dedicated trading controls from the main addon. The full implementation is preserved on `feature/market`.
- Keep item price history, market depth, scanning, wealth, transaction and crafting features.

## 1.3.0

- Check local and Umbral coverage separately with `/ne status` for Peacebloom or `/ne status 4424` for another item. Daily history survives missing intraday data and expired quotes.
- Wealth and price charts retain the line entering the selected period. Only actual visible observations count toward statistics.
- Improve Native background contrast and keep recycled list rows tied to their own tab and History layout.
- Separate active, sold and returned quantities. A cancellation notice stays unconfirmed until a return attachment supplies the quantity.
- Keep automatic FIFO costs through partial sales and matched returns. History separates pending margin, settled profit and material value at craft time. Hover a row for invoice and posting details.

## 1.2.1

- Bind ScrollBox rows to their own column layout and detach old providers before changing tabs.
- Remove manual acquisition-cost entry. Unknown cost stays unknown; automatic evidence is used when available.
- Report accepted companion history coverage or rejection reason in `/ne status`.

## 1.2.0

- History separates settled revenue, expenses, lost deposits, cashflow and matched profit. Inspect invoices without an item ID, see why costs are missing or enter the total cost per sale.
- Reconcile auction and mail evidence across reloads. Automatic FIFO costs are estimates. Use `/ne status` to see matching coverage.
- Local searches and scans now share persistent charts with source, time and coverage. Keep 24 hours of detail and 90 days of daily lows.
- Market compares total resale estimates, discounts, low supply and price moves. Filter by ownership, favorites, profit, ROI and investment.
- Switch between History and Market depth. Scan, manage Favorites or open Blizzard’s buying and selling screens directly from Market. All trades remain manual.
- Modern now uses flat controls and an anthracite window. Choose docking side, width and scale. The list and inspector stay side by side.

Install by extracting the NativeEconomy folder into Interface/AddOns. The optional [Windows companion](https://github.com/buelbuel/NativeEconomy/releases/download/v1.1.0/NativeEconomy-Companion.exe) remains a separate download.

## 1.1.0

- Market quotes, scans and individual search results expire after 60 minutes. Historical charts retain older observations.
- All launchers toggle the last tab. Selecting a visible docking target opens the window immediately.
- Wealth warnings reflect incomplete scans and uncertain listings even when balances stay the same.
- Newer faction Auction House searches update individual prices, even when the lowest listing has gone up. Other items keep their original prices and timestamps.
- Item tooltips compare auction proceeds with vendor value for the stack. Hold Shift to see the commission, break-even price and potential deposit loss.
- Choose the minimum extra profit per listing in Settings. The default is 5 silver. You can also turn recommendations off.
- The [optional Windows companion](https://github.com/buelbuel/NativeEconomy/releases/latest/download/NativeEconomy-Companion.exe) now has a native window with refresh status, market and installation details, a folder picker and optional system tray controls. Run `/reload` in WoW after updating prices.

## 1.0.0

- The six tabs share one native WoW window. Dock to the Auction House or Combined Backpack to open and close automatically with it, or move the window freely. Open it manually even when the docking target is closed.
- Filter large transaction histories faster and return to your original selection after clearing a filter.
- Umbral quotes switch to a local scan or become unavailable at 60 minutes, even if an update runs late. Historical prices remain on charts.
- Incomplete inventory and bank transfers are marked partial. Unpriced holdings display a dash instead of a misleading zero. Partial auction results retain the last complete balance.
- The addon works on its own. Download the optional Windows companion from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases) to update Umbral Market prices and history.

## 0.1.0-beta.4 — 2026-12-20

- Corrected overlapping native tab artwork using Blizzard's standard tab spacing.
- Docked windows are locked and close automatically with their selected Auction House or Combined Backpack.
- Floating mode remains independently movable.

## 0.1.0-beta.3 — 2026-12-20

- Added consistent search fields to Watchlist, Items, Auctions and History.
- Local filters remember their text per tab and support item names, IDs and links.
- Dashboard remains unchanged; Search retains its full local market lookup.

## 0.1.0-beta.2 — 2026-12-20

- Simplified the dashboard into a clean text-first asset breakdown without tinted panels or a stacked bar.
- Optional magnetic docking to the Auction House or Combined Backpack, with matching window height and movable positioning.
- Native auction house tabs.
- Replaced five backpack shortcuts with one coin button that opens the last-used tab.

The addon data model and companion are unchanged.

## 0.1.0-beta.1 — 2026-12-19

- **Auctions** keeps split sales separate, handles incomplete owned results and clears settled rows. Verified invoices can fill missing transaction details.
- **Net worth** includes confirmed purchases awaiting collection. A mailbox check replaces in-transit estimates with the stacks still attached, including after partial collection.
- **Charts** have more room. The dashboard groups net worth, the muted asset bar and valuation status in one row. Item details also use one row. Dashed median guides remain, with exact values on hover.
- Market prices stay isolated by region, ruleset and faction. The optional Windows companion restores cached downloads using folder notifications and prevents overlapping instances.

Upgrading from alpha.10 requires no history conversion. Visit the bank, owned auctions and mailbox to refresh holdings.

## 0.1.0-alpha.10 — 2026-12-19

- **History** now records confirmed individual buyouts and commodity purchases as **Bought**. Value shows the total paid when known. Failed orders and ordinary bids stay out of History.
- Open the mailbox to fill in missing purchase details or recover earlier purchases with a buyer invoice still in the inbox. Collecting an item does not record another purchase.
- **Dashboard, Watchlist, Items, Auctions, History and Search** share one movable window. The dashboard chart spans the window. Backpack shortcuts switch directly to their tabs.
- **Alt + right-click** opens the selected item’s chart in **Search**. Search by item ID, link or name from that tab or with `/ne <query>`. Partial names match locally known items without querying the AH.

Existing histories keep their formats. The optional Windows companion is unchanged. This is an alpha prerelease pending live Forever verification.

## 0.1.0-alpha.9 — 2026-12-19

- **Auctions** reads Blizzard’s indexed owned results. A malformed row no longer blocks valid rows. Split sales, identical lots and active remainders can share an auction ID. Use `/ne status` to see skipped rows and incomplete refreshes.
- Confirmed posts and notifications update holdings. Refreshes wait for the client’s throttle and yield to native results. Incoming balances use sold amounts and delivery times. Verified payments and returned items move out of pending holdings when collected.
- **History** shows 90 days of confirmed sales, cancellations and expirations. Sort by item, quantity, type, value or date first confirmed. Missing quantities and amounts stay unknown.
- The Combined Backpack has five shortcuts for the dashboard, Watchlist, Items, Auctions and History. Charts and hover details now use a single median guide per series.
- Net worth stays partial until the mailbox has been checked. Full market scans skip sold lots. Removed the old `/nph` alias and alpha compatibility code.

**Upgrade** — Visit the bank, Blizzard’s Auctions tab and the mailbox to populate the new cache. Wealth and price histories stay in place. The optional offline cleanup tool backs up each changed file first. The Windows companion is unchanged.

This is an alpha prerelease. Live Forever verification is still required before beta.

## 0.1.0-alpha.8 — 2026-12-19

- **Owned Value** replaces **Inventory Value** in the inspector and all three tabs. Both ownership fields include carried items, cached bank stacks, active auctions and confirmed returns. Hover either field for the breakdown and unit price. Bound copies count toward this estimate but stay out of dashboard net worth.
- **Auctions** shows separate AH and mailbox timestamps and verified mail proceeds. Incoming sales appear first in the default time sort. Collecting an earlier payment leaves later sales in transit.
- Confirmed posts trigger a single owned-list refresh per batch when needed and allowed by the client. If the AH closes or the client is busy, the addon flags the cache for a refresh.
- Improved handling of identical sales, unrelated payments and open item windows when holdings change or listings expire.

Existing settings and history carry over. The optional companion is unchanged.

## 0.1.0-alpha.7 — 2026-12-19

- Native auction notifications now track sales, cancellations and expirations by auction ID. Opening the mailbox and receiving inbox updates reconciles auction invoices and returned items, including offline transactions.
- The four dashboard categories stay the same. **Auctions** includes verified pending proceeds and uncollected returns. Hover for the breakdown and cache times. **Gold** remains cash on hand.
- Uncertain records are preserved and estimates are marked partial. A listing price alone never becomes a payout.
- Fixed missing bank quantities in **Items** and **Owned Quantity**. Character-bank scans include bound stacks for display and exclude them from market value. Incomplete scans keep the last verified snapshot.

Visit the character bank, your owned auctions and the mailbox after updating. Existing settings and history carry over. The optional companion is unchanged.

## 0.1.0-alpha.6 — 2026-12-19

- Hover **Inventory Value** in the inspector or any Watchlist tab to see the carried quantity, unit price and estimated total. The count remains visible when prices are unavailable.
- Average and median guides are now one physical pixel thick with muted colors. The legend draws a solid sample for the average and a dashed sample for the median.

Existing settings and history carry over. The optional companion is unchanged.

## 0.1.0-alpha.5 — 2026-12-19

- Open the backpack star for a larger window with **Watchlist**, **Items** and **Auctions** tabs. Sort auction-style columns and select a row to inspect its chart. Watchlist availability comes from the last complete Favorites search.
- Browse unbound inventory and cached bank quantities, plus active and sold auction listings. Sold listings stay out of net worth.
- Hover **Owned Quantity** for a location breakdown. Hover the four values below the wealth bar for gold changes, item counts and the largest contributors to each estimate.
- Charts show a solid average and dashed median for each series over the selected period. Faint lines connect gaps without counting missing values as observations.

Visit the bank and open your auctions at the AH to refresh cached details. Existing history and settings carry over. The optional companion is unchanged.

## 0.1.0-alpha.4 — 2026-12-19

- **Auction scans** now check the faction auction house again before saving results. A complete local scan takes priority over an older or equally timed Umbral snapshot, even when the companion is configured for another faction.
- **Price expiry** uses the time Umbral observed the market. At 60 minutes, open tooltips and price views fall back to the last complete local scan or show no current price. Historical charts and daily lows remain available.
- **Optional Windows companion** reports download time, snapshot age and expiry separately. Manual refreshes and restarts respect the hourly limit and longer provider retry delays. Restoring a cached download does not extend its lifetime.

Existing SavedVariables and price history need no migration.

## 0.1.0-alpha.3 — 2026-12-18

- **Auction Scans:** Fixed scans being cancelled by normal item-cache update events generated while reading auction results.
- **Price Freshness:** Umbral Market current prices are no longer displayed after 60 minutes. Historical charts remain available, and local auction scans can still provide current prices.

## 0.1.0-alpha.2 — 2026-12-18

First CurseForge release.

- **Auction Scans:** Manual faction auction house scans with locally stored market prices.
- **Price History:** Historical item prices, daily lows and seven-day medians.
- **Wealth Tracking:** Gold, inventory, bank and active auction valuations with historical charts.
- **Item Tooltips and Inspector:** Current unit and stack prices, estimates and historical charts.
- **Watchlist:** Price tracking based on Blizzard's native auction house favorites.
- **Crafting:** Profitability estimates in the native profession interface.
- **Performance:** Incremental auction scan and chart processing, bounded history caches and compact price storage.
- **Fix:** Repeated auction result updates no longer immediately abort an active scan; incomplete scans retain the previous prices.

The addon is standalone. The optional Windows companion provides additional market prices and history from [Umbral Market](https://umbralmarket.com/forever).

[Optional companion on GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases)
