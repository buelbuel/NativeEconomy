# NativeEconomy

**0.1.0-alpha.2 · WoW Forever 1.60.1 · masHugac**

NativeEconomy tracks gold, inventory value and auction prices. It adds a watchlist, item charts, tooltip prices and recipe estimates to Blizzard’s interface. It runs on its own with no other addon or external library required.

## Install

1. Close WoW. If you have used NativeUI Economy, follow the upgrade steps below **before logging in**.
2. Download the addon ZIP from [Releases](https://github.com/buelbuel/NativeEconomy/releases), then copy the `NativeEconomy` folder into the Forever installation's `Interface/AddOns` folder. The resulting path must be `Interface/AddOns/NativeEconomy/NativeEconomy.toc`.
3. Enable **NativeEconomy** at character select. Use **Settings → AddOns → NativeEconomy** to select a default chart period and toggle wealth tracking, tooltip prices and crafting estimates.
4. Type **/ne** to open the dashboard. At a supported faction auction house, click **Scan AH** to get local prices. The optional companion can supply prices outside the AH.

## Upgrade from NativeUI Economy

1. Close WoW and both companions. Back up the entire `WTF` folder, the old addon folders and `%LOCALAPPDATA%\NativeUI\PriceHistory`. Keep them until you have checked every character. Install NativeEconomy alongside the old files without starting WoW.
2. On Windows x64, download [NativeEconomy-Migrate.exe](NativeEconomy-Migrate.exe) from this repository and double-click it. Check the detected folder. If asked, drag the installed NativeEconomy folder into the console and press Enter. Type **IMPORT** and press Enter. This runs offline. No development tools or Lua editing are needed.
3. Check every reported path and result. The importer looks under the selected installation's `WTF/Account` for the account's `NativeUI.lua` and each character's `NativeUI_PriceHistory.lua`. It copies only the account's **PriceHistory** preferences and the complete character Economy data. It reads data literals, validates the records and checks a round trip before creating each new `NativeEconomy.lua`. Originals stay in place. Rerunning skips imported files without appending observations.
4. If a file is malformed, a backup is the only copy, or an existing destination conflicts, stop before logging in. Keep both versions. Restore a verified source backup if necessary. To import the old history separately, move the conflicting destination to a safe backup folder with WoW closed, then rerun the importer. It cannot combine two independently played histories. An error for one character does not roll back other verified files.
5. After successful import, move the old **NativeUI_PriceHistory addon folder** out of AddOns. Do not remove any SavedVariables. NativeUI itself is optional. Enable NativeEconomy, visit each character and run **/ne status**. Check the market, gold, valuation notes, prior scans, favorites, window positions, settings and a second login. An absent account import is normal when no old account preferences existed.

The migration executable is separate from the optional online companion. Do not run both at once. The Windows builds are unsigned. For rollback, close the game, keep a backup of the new files, remove the new addon and restore the old folders and their matching backups. Subsequent activity in the two addons is independent.

## In the game

| Entry point | Action |
| --- | --- |
| Coin in the Combined Backpack, AddOn compartment or `/ne` | Toggle the dashboard. |
| Star beside the coin | Open the Watchlist. |
| Alt + right-click a bag item, AH browse result, profession reagent or output | Open the item inspector outside combat. Blizzard retains its normal click behavior. |
| `/ne <item ID or link>` | Inspect an item directly. |
| `/ne status` | Show loaded prices, import status, observation counts and last-click diagnostics. |

The old `/nph` alias is available when free. All three windows remember their positions per character.

**Pricing.** Scans are manual and limited to recognized faction capitals with an identifiable market. There is a 15-minute request cooldown. Keep the AH open until the scan finishes. Combat, closing the AH or incomplete results leave the last complete snapshot available. Every view uses the newest complete snapshot for the active market. A local scan wins a timestamp tie. A missing listing stays unknown. Prices are minimum listed buyouts per unit, not completed sales. Different variants can share a base item price.

**Charts.** The Inspector and Watchlist show the latest unit price, seven-day median of observed daily lows, bag quantity and estimated value. **24h** shows observations over the last day. **7d**, **30d** and **90d** show daily lows in UTC. Hover for exact values. Gaps indicate missing observations or listings. Copy Market Link selects the Umbral Market URL. Tooltips use the hovered stack and may add the median on the next frame.

**Wealth.** Net worth includes gold, unbound bag and bank items and active owned auctions. Equipment, mail, unpriced items, sold auctions and guild or account banks are excluded. Visit the bank and the AH owned-auctions tab to refresh those values. Hover the estimate status for missing prices and stale caches. Gold and net worth are recorded per character and market, keeping the first and latest changed observation in each 15-minute interval. History is pruned daily to about 90 days. Existing imported observations and recorded reasons are retained with the character data. There is no separate AHPrice file importer.

**Watchlist.** Use Blizzard’s native AH star and Favorites search. NativeEconomy observes complete results and confirmed membership. It never submits a favorites query or advances pages. An unseen, unlisted favorite may be missing until Blizzard returns it. A missing listing alone never removes a favorite.

**Crafting.** Visible recipes use required reagents with unambiguous prices, minimum output and AH commission. Variable results use ≥. Green means profit, red means a loss, gray means zero or an unavailable estimate (—). Estimates exclude deposits, optional materials and likelihood of sale.

## Optional Windows companion

Download [NativeEconomy-Companion.exe](NativeEconomy-Companion.exe) from this repository and double-click it. Leave it running to refresh the selected market hourly. Press Enter to request a refresh within the same cooldown. The installed projection or newest valid cached market is preferred. A new installation defaults to EU / normal / horde. See [market selection and build details](tools/companion/README.md).

[Umbral Market](https://umbralmarket.com/forever) provides daily history and listing prices from Blizzard’s Battle.net API. Hourly history accumulates as the companion runs. No Blizzard credentials or character uploads are needed. The companion keeps market-specific downloads, request timestamps and hourly observations in `%LOCALAPPDATA%\NativeEconomy`. It imports existing NativeUI caches, keeps the later valid provider cooldown and prefers newer valid market data. It restores the generated `Data.lua` after addon updates. Click **Import online history** or use `/reload` to read the file. The game loads it on startup or reload.

## Storage and support

The default chart period uses account-wide `NativeEconomyDB`. Character history, scan archives, bank and auction caches, favorites, toggle settings and window positions use `NativeEconomyCharacterDB`. Both files belong to NativeEconomy. Renaming addon folders does not transfer WoW SavedVariables.

Report the addon version, Forever build, first Lua error and reproduction steps in the NativeEconomy repository's Issues tab when available. Keep character files private.

Extracted from [NativeUI Economy at f3bc143](https://github.com/buelbuel/NativeUI/tree/f3bc1438c698383b6d1fcb66a77dd6b745d56e62/NativeUI_PriceHistory). The original project provided no separate license for this code. No new license is granted here.

## Releases

Download the addon from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases). See [CHANGELOG.md](CHANGELOG.md) for user-facing changes. The addon ZIP contains only installable addon folders. The optional companion remains available separately in the repository. Release notes use the latest changelog entry and can be copied directly to CurseForge.
