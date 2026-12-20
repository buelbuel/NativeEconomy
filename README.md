# NativeEconomy

**0.1.0-beta.4 · WoW Forever 1.60.1 · masHugac**

NativeEconomy tracks gold, inventory value and auction prices. It adds a watchlist, item charts, tooltip prices and recipe estimates to Blizzard’s interface. It runs on its own with no other addon or external library required.

## Install

1. Download the addon ZIP from [Releases](https://github.com/buelbuel/NativeEconomy/releases), then copy the `NativeEconomy` folder into the Forever installation's `Interface/AddOns` folder. The resulting path must be `Interface/AddOns/NativeEconomy/NativeEconomy.toc`.
2. Enable **NativeEconomy** at character select. Use **Settings → AddOns → NativeEconomy** to select a default chart period and toggle wealth tracking, tooltip prices and crafting estimates.
3. Type **/ne** to open the dashboard. At a supported faction auction house, click **Scan AH** to get local prices. The optional companion can supply prices outside the AH.

## In the game

| Entry point | Action |
| --- | --- |
| Coin in the Combined Backpack | Toggle the last-used NativeEconomy tab. |
| AddOn compartment or `/ne` | Toggle the dashboard. |
| Alt + right-click a bag item, AH browse result, profession reagent or output | Open the item’s chart in Search outside combat. Blizzard retains its normal click behavior. |
| `/ne search` or `/ne <item ID, link or name>` | Open Search or look up an item directly. |
| `/ne status` | Show the market, snapshot, owned counts, rejected rows, mailbox state and last-click diagnostics. |

Dashboard, Watchlist, Items, Auctions, History and Search share one window. Dashboard uses the full width for the wealth chart and shows a text-first asset breakdown; shares remain available on hover. In native addon settings, **Window docking** chooses Floating, Auction House (default) or Combined Backpack. The window matches the target's body height when enough screen space is available, preferring the AH's right side or the backpack's left side. Docked windows are locked, require the selected target to be open, and close with it. If there is not enough room beside the target, the window uses a locked fallback position. Choose Floating for independent access and movement. The floating position is remembered per character. **Appearance** chooses Native or Modern (a minimal flat dark style); apply the appearance with /reload.

**List filters.** Watchlist, Items, Auctions and History each have a search field. Filter the current list by item name, ID or item link; clear the field to restore all rows. Filters are remembered per tab for the current session. No additional auction queries are sent.

**Search.** Enter an item name, ID or item link and press Enter or click Search. Choose a row to display its chart. Partial names match up to 100 locally known items from favorites, holdings, transactions and market data. Results depend on which names the game has cached. Use the item ID or link when a name is missing. Search works away from the auction house and sends no AH queries.

**Pricing.** Scans are manual and limited to recognized faction capitals with an identifiable market. There is a 15-minute request cooldown. Keep the AH open until the scan finishes. Combat, closing the AH or incomplete results leave the last complete snapshot available. Every view uses the newest complete snapshot for the active market. If the character’s market cannot be identified, pricing stays unavailable. A companion download cannot select the character’s market. A local scan wins a timestamp tie. Umbral Market current prices expire after 60 minutes. Older provider data remains available only for historical charts. A missing listing stays unknown. Prices are minimum listed buyouts per unit. Different variants can share a base item price.

**Charts.** The shared item panel shows the latest unit price, seven-day median of observed daily lows, owned quantity and estimated value. **24h** shows observations over the last day. **7d**, **30d** and **90d** show daily lows in UTC. Hover for exact values. The dashed median uses all observations in the selected period for each line. Faint connectors bridge gaps without adding observations. **Owned Value** multiplies **Owned Quantity** by the current market price. Hover either field for carried copies, cached bank items, active auctions, confirmed returns, uncollected purchases, the unit price and the total. This estimate includes bound copies. Sold copies and pending payments are excluded. The quantity remains visible without a current price. Copy Market Link selects the Umbral Market URL. Tooltips use the hovered stack and may add the median on the next frame.

**Wealth.** Net worth includes liquid gold, unbound bag and character-bank items, active auctions, verified pending proceeds, uncollected purchases and auction returns. Equipment, ordinary mail, unpriced items, bound stacks and guild or account banks are excluded. Hover Gold for the change since login. Hover Inventory, Bank or Auctions for counts, unpriced units and up to five items contributing the most value. Hover the estimate status for missing prices and stale caches. Gold and net worth are recorded per character and market, keeping the first and latest changed observation in each 15-minute interval. History is pruned daily to about 90 days. Existing imported observations and recorded reasons are retained with the character data.

**Auction reconciliation.** Native sale, cancellation and expiration notices update cached listings by auction ID. A listing timer running out alone does not prove a return. Open the mailbox to verify seller invoices and returned attachments, including transactions that happened offline. The addon reads available inbox data without opening letters, taking attachments or requesting pages. Incoming amounts on Blizzard’s sold rows, seller invoices and attached money count once under Auctions. A listing price alone never becomes a payout. The mailbox check replaces estimates for items in transit. An unchecked mailbox leaves net worth partial. Hover Auctions for returns, uncollected purchases, pending proceeds and cache times.

Invoices can lack an auction ID. NativeEconomy keeps uncertain listing records, withholds possible overlaps from estimates and marks them partial. An incomplete inbox can temporarily exclude previously recorded mail. Check your full inbox and Blizzard’s owned auctions to refresh the estimates. The addon records auction amounts and items without retaining mail bodies or sender names.

**Bank.** Visit the character bank after upgrading to populate bound stacks. The Items tab and Owned Quantity include them. Only unbound items contribute to Bank value. An incomplete scan leaves the previous verified snapshot intact. Outside the bank, item-count queries cannot distinguish binding or establish that all tabs are loaded, so they do not overwrite that snapshot.

**Watchlist.** Use Blizzard’s native AH star and Favorites search. NativeEconomy observes complete results and confirmed membership. It never submits a favorites query or advances pages. An unseen, unlisted favorite may be missing until Blizzard returns it. A missing listing alone never removes a favorite. The Available column uses the last complete Favorites search. Hover an item to see when its quantity was recorded.

**Items and Auctions.** Items shows unbound inventory and cached bank quantities. Auctions shows active listings and incoming sales using the same indexed results as Blizzard’s Auctions tab. Split commodity sales remain separate, even when they share an ID. Native updates cancel redundant refreshes. If a listing is missing, open Blizzard’s Auctions tab and check `/ne status`. Unidentified notices and incomplete results leave the estimate partial. The AH snapshot and mailbox check have separate timestamps.

**History.** The book opens 90 days of confirmed purchases, sales, cancellations and expirations for this character and market. Wealth tracking must be enabled to record transactions. Click a heading to sort. The date is when NativeEconomy first confirmed the transaction. Value shows the total paid for purchases or actual proceeds for sales when available. A dash means the information is unavailable. A sale notice alone cannot establish the sold portion of a stack. Offline invoices can supply a name without an item ID. Those rows have no item chart. Incoming sales appear in History as soon as confirmed and leave Auctions on delivery or verified settlement.

**Purchases.** A confirmed buyout or commodity purchase appears as **Bought**. Bids, unconfirmed quotes and failed purchases do not count. Open the mailbox to reconcile available buyer invoices. They can supply a missing amount or recover purchases missed while tracking was disabled. If the invoice is gone and the purchase was never recorded, the addon cannot reconstruct it. Purchases do not create pending proceeds or deduct gold a second time. Confirmed purchases count at current market value under Auctions until the next complete mailbox check. From then on only verified, still-attached stacks count there. Collected items move to inventory. A paid invoice with no attachment adds no item value.

**Crafting.** Visible recipes use required reagents with unambiguous prices, minimum output and AH commission. Variable results use ≥. Green means profit, red means a loss, gray means zero or an unavailable estimate (—). Estimates exclude deposits, optional materials and likelihood of sale.

## Optional Windows companion

**Distribution paused.** Windows Defender reported `Trojan:Win32/Sabsik.FL.A!ml` on the beta.1 companion. Leave the executable removed while the detection is investigated. The addon ZIP contains no executable. Use **Scan AH** at a supported auction house for local prices.

The companion source supports hourly refreshes for the selected market. The console reports download time and the age of Umbral’s snapshot separately. A download or reload never resets the 60-minute price lifetime. If prices expire before the next permitted request, the addon uses the last complete local scan or shows no current prices. Press Enter to restore cached prices or request an online refresh when the hourly cooldown and any longer provider wait allow. The installed projection or newest valid cached market is preferred. A new installation defaults to EU / normal / horde. See [market selection and build details](tools/companion/README.md).

[Umbral Market](https://umbralmarket.com/forever) provides daily history and listing prices from Blizzard’s Battle.net API. Hourly history accumulates as the companion runs. No Blizzard credentials or character uploads are needed. The companion keeps market-specific downloads, request timestamps and hourly observations in `%LOCALAPPDATA%\NativeEconomy`. This source revision restores a cached `Data.lua` at startup, on Enter or at the next scheduled refresh after an addon update. Click **Import online history** or use `/reload` to read the file. The game loads it on startup or reload.

## Upgrading from alpha.10

No migration is needed. Keep both SavedVariables files. The formats for wealth observations, scan history and transactions are unchanged. Open the bank, Blizzard’s Auctions tab and the mailbox for current holdings. The [alpha.10 source tree](https://github.com/buelbuel/NativeEconomy/tree/v0.1.0-alpha.10) retains the old packages and offline cleanup tools.

## Storage and support

The default chart period uses account-wide `NativeEconomyDB`. Character wealth history, transaction history, scan archives, holdings, favorites, toggle settings and the window position use `NativeEconomyCharacterDB`. Both files belong to NativeEconomy. Renaming addon folders does not transfer WoW SavedVariables.

Report the addon version, Forever build, first Lua error and reproduction steps in the NativeEconomy repository's Issues tab when available. Keep character files private.

Extracted from [NativeUI Economy at f3bc143](https://github.com/buelbuel/NativeUI/tree/f3bc1438c698383b6d1fcb66a77dd6b745d56e62/NativeUI_PriceHistory). The original project provided no separate license for this code. No new license is granted here.

## Releases

Download the addon from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases). See [CHANGELOG.md](CHANGELOG.md) for user-facing changes. The addon ZIP contains only installable addon folders. Release notes use the latest changelog entry and can be copied directly to CurseForge.
