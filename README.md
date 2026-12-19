# NativeEconomy

**0.1.0-alpha.8 · WoW Forever 1.60.1 · masHugac**

NativeEconomy tracks gold, inventory value and auction prices. It adds a watchlist, item charts, tooltip prices and recipe estimates to Blizzard’s interface. It runs on its own with no other addon or external library required.

## Install

1. Download the addon ZIP from [Releases](https://github.com/buelbuel/NativeEconomy/releases), then copy the `NativeEconomy` folder into the Forever installation's `Interface/AddOns` folder. The resulting path must be `Interface/AddOns/NativeEconomy/NativeEconomy.toc`.
2. Enable **NativeEconomy** at character select. Use **Settings → AddOns → NativeEconomy** to select a default chart period and toggle wealth tracking, tooltip prices and crafting estimates.
3. Type **/ne** to open the dashboard. At a supported faction auction house, click **Scan AH** to get local prices. The optional companion can supply prices outside the AH.

## In the game

| Entry point | Action |
| --- | --- |
| Coin in the Combined Backpack, AddOn compartment or `/ne` | Toggle the dashboard. |
| Star beside the coin | Open the Watchlist, Items and Auctions tabs. |
| Alt + right-click a bag item, AH browse result, profession reagent or output | Open the item inspector outside combat. Blizzard retains its normal click behavior. |
| `/ne <item ID or link>` | Inspect an item directly. |
| `/ne status` | Show loaded prices, import status, observation counts and last-click diagnostics. |

The old `/nph` alias is available when free. All three windows remember their positions per character.

**Pricing.** Scans are manual and limited to recognized faction capitals with an identifiable market. There is a 15-minute request cooldown. Keep the AH open until the scan finishes. Combat, closing the AH or incomplete results leave the last complete snapshot available. Every view uses the newest complete snapshot for the active market. A local scan wins a timestamp tie. Umbral Market current prices expire after 60 minutes; older provider data remains available only for historical charts. A missing listing stays unknown. Prices are minimum listed buyouts per unit, not completed sales. Different variants can share a base item price.

**Charts.** The Inspector and Watchlist show the latest unit price, seven-day median of observed daily lows, owned quantity and estimated value. **24h** shows observations over the last day. **7d**, **30d** and **90d** show daily lows in UTC. Hover for exact values. The solid average and dashed median use all recorded values in the selected period for each line. Faint connectors bridge gaps without adding observations. **Owned Value** multiplies **Owned Quantity** by the current market price. Hover either field for carried copies, cached bank items, active auctions, confirmed returns, the unit price and the total. This estimate includes bound copies. Sold copies and pending payments are excluded. The quantity remains visible without a current price. Copy Market Link selects the Umbral Market URL. Tooltips use the hovered stack and may add the median on the next frame.

**Wealth.** Net worth includes liquid gold, unbound bag and character-bank items, active auctions, verified pending proceeds and uncollected auction returns. Equipment, ordinary mail, unpriced items, bound stacks and guild or account banks are excluded. Hover Gold for the change since login. Hover Inventory, Bank or Auctions for counts, unpriced units and up to five items contributing the most value. Hover the estimate status for missing prices and stale caches. Gold and net worth are recorded per character and market, keeping the first and latest changed observation in each 15-minute interval. History is pruned daily to about 90 days. Existing imported observations and recorded reasons are retained with the character data. There is no separate AHPrice file importer.

**Auction reconciliation.** Native sale, cancellation and expiration notices update cached listings by auction ID. A listing timer running out alone does not prove a return. Open the mailbox to verify seller invoices and returned attachments, including transactions that happened offline. The addon reads available inbox data without opening letters, taking attachments or requesting pages. Pending proceeds use the invoice amount after fees and deposit adjustments or the actual attached money. They count under Auctions until collected. Hover Auctions for returns, pending proceeds and cache times.

Invoices can lack an auction ID. NativeEconomy keeps uncertain listing records, withholds possible overlaps from estimates and marks them partial. An incomplete inbox can temporarily exclude previously recorded mail. Check your full inbox and Blizzard’s owned auctions to refresh the estimates. The addon stores current auction-related balances and item quantities, without mail bodies, sender names or a transaction log.

**Bank.** Visit the character bank after upgrading to populate bound stacks. The Items tab and Owned Quantity include them. Only unbound items contribute to Bank value. An incomplete scan leaves the previous verified snapshot intact. Outside the bank, item-count queries cannot distinguish binding or establish that all tabs are loaded, so they do not overwrite that snapshot.

**Watchlist.** Use Blizzard’s native AH star and Favorites search. NativeEconomy observes complete results and confirmed membership. It never submits a favorites query or advances pages. An unseen, unlisted favorite may be missing until Blizzard returns it. A missing listing alone never removes a favorite. The Available column uses the last complete Favorites search. Hover an item to see when its quantity was recorded.

**Items and Auctions.** Items shows unbound inventory and cached bank quantities. Auctions shows active and recently sold listings. The AH snapshot and mailbox check have separate timestamps. Incoming sales can still be in transit when the inbox is empty. The proceeds amount comes from verified auction mail. After you post auctions, NativeEconomy requests one owned-list update for the batch if the AH remains open, Blizzard has not supplied the listings and the client is ready. If a listing is missing, open Blizzard’s Auctions tab for a full update. Click any column heading to sort. Select a row to inspect the item and its price history.

**Crafting.** Visible recipes use required reagents with unambiguous prices, minimum output and AH commission. Variable results use ≥. Green means profit, red means a loss, gray means zero or an unavailable estimate (—). Estimates exclude deposits, optional materials and likelihood of sale.

## Optional Windows companion

Download [NativeEconomy-Companion.exe](NativeEconomy-Companion.exe) from this repository and double-click it. Leave one instance running to check the selected market about once an hour. The console reports download time and the age of Umbral’s snapshot separately. A download or reload never resets the 60-minute price lifetime. If prices expire before the next permitted request, the addon uses the last complete local scan or shows no current prices. Press Enter to restore cached prices or request an online refresh when the hourly cooldown and any longer provider wait allow. The installed projection or newest valid cached market is preferred. A new installation defaults to EU / normal / horde. See [market selection and build details](tools/companion/README.md).

[Umbral Market](https://umbralmarket.com/forever) provides daily history and listing prices from Blizzard’s Battle.net API. Hourly history accumulates as the companion runs. No Blizzard credentials or character uploads are needed. The companion keeps market-specific downloads, request timestamps and hourly observations in `%LOCALAPPDATA%\NativeEconomy`. It restores the generated `Data.lua` after addon updates. Click **Import online history** or use `/reload` to read the file. The game loads it on startup or reload.

## Storage and support

The default chart period uses account-wide `NativeEconomyDB`. Character history, scan archives, bank and auction caches, favorites, toggle settings and window positions use `NativeEconomyCharacterDB`. Both files belong to NativeEconomy. Renaming addon folders does not transfer WoW SavedVariables.

Report the addon version, Forever build, first Lua error and reproduction steps in the NativeEconomy repository's Issues tab when available. Keep character files private.

Extracted from [NativeUI Economy at f3bc143](https://github.com/buelbuel/NativeUI/tree/f3bc1438c698383b6d1fcb66a77dd6b745d56e62/NativeUI_PriceHistory). The original project provided no separate license for this code. No new license is granted here.

## Releases

Download the addon from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases). See [CHANGELOG.md](CHANGELOG.md) for user-facing changes. The addon ZIP contains only installable addon folders. The optional companion remains available separately in the repository. Release notes use the latest changelog entry and can be copied directly to CurseForge.
