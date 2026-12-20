# NativeEconomy

**WoW Forever 1.60.1 · Interface 16001 · by masHugac**

Track a character’s wealth, auction prices and transactions in one native WoW window. No desktop app, account or extra addon is required.

## Installation

1. Download the NativeEconomy addon ZIP from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases) or CurseForge. Choose the packaged addon ZIP. GitHub’s automatic source archives are for developers.
2. Extract into the Forever installation’s `Interface/AddOns` folder. Check for `Interface/AddOns/NativeEconomy/NativeEconomy.toc`.
3. Enable NativeEconomy at character select. Type `/ne`. At a faction capital auction house, choose **Scan AH** and leave the AH open until the scan finishes.
4. Visit the character bank, Blizzard’s Auctions tab and the mailbox to refresh holdings. Hover the estimate status to see what’s missing.

## Using the window

| Section | What it shows |
| --- | --- |
| Dashboard | Net worth, gold, inventory, bank, auctions and wealth history. Hover a balance for its breakdown. |
| Watchlist | Your native auction favorites. Star items in the AH and run Blizzard’s Favorites search to refresh availability. |
| Items | Unbound bag quantities and the last verified character bank contents, including bound bank items. |
| Auctions | Active listings and incoming sales. Hover a sold row for the reported proceeds and delivery time. |
| History | Up to 90 days of confirmed purchases, sales, cancellations and expirations. The date is when the transaction was first confirmed. |
| Search | Look up an item by ID, link or name. Press Enter to search up to 100 locally known matches. Name searches depend on the game’s item cache. |

Click a heading to sort. The four list tabs keep separate name, ID or item link filters for the session. Select an item to see current price, seven-day median, owned quantity and estimated value. A dash means information is unavailable. Some invoices identify an item only by name and have no chart.

- `/ne` and the addon compartment toggle Dashboard. The coin in the Combined Backpack toggles the last tab.
- `/ne search` opens Search. Use `/ne 2447`, an item link or a name to search directly.
- Alt + right-click a supported bag item, AH row or profession reagent or output outside combat to open Search. Blizzard retains its normal click behavior. Use the slash command if another action reserves the click.
- Under **Settings → AddOns → NativeEconomy**, choose the item chart period and docking. Per-character switches control wealth tracking, tooltip prices and recipe profit estimates.

**Docking** defaults to the Auction House. The window opens to its right or to the left of the Combined Backpack when selected, matching height where space permits. It tries the other side and then a locked fallback if necessary. It follows the selected window, closes with it and remembers your last tab. You can still open NativeEconomy manually with the parent closed, even before visiting the AH. **Floating** allows independent movement and remembers the position per character.

## Reading prices and estimates

**Market prices** come from the newest complete snapshot for your region, ruleset and faction. A local scan wins a tie. Manual scans have a 15-minute cooldown. Closing the AH, entering combat or receiving incomplete data keeps previous prices. A local snapshot remains available with its age shown. Prices use the minimum listed buyout per unit. Variants can share a base item price. Unknown markets and missing listings supply no quote.

**Charts** show 24 hours of observations or 7, 30 or 90 days of daily lows in UTC. Dashed guides mark medians. Faint connections bridge gaps without inventing samples. Hover for original observations. The seven-day item median uses observed daily lows. **Owned Value** uses the current unit price and known copies, including bound items, active listings, returns and verified uncollected purchases. Sold items are excluded.

**Net worth** includes cash, unbound bag and character-bank items, active auctions, confirmed proceeds and eligible auction mail. It excludes equipment, bound items, guild and account banks, ordinary mail and unpriced units. A partial estimate reflects known values only. Gold and net worth history keep the first and latest changed observation per 15-minute interval for about 90 days.

**Transfers** can leave incomplete estimates. An incomplete bank read preserves the previous snapshot for inspection and excludes it from totals until verified. A listing timer alone cannot prove a return. A listing price cannot establish proceeds. Split lots can share an auction ID. Uncertain overlaps are held out of totals when identified. The addon reads available invoices and attachments without opening letters, taking items or fetching more pages. Open the full inbox to verify offline transactions. Missing or already deleted invoices may prevent recovery. Purchases never deduct gold a second time.

**Crafting** shows estimated profit for visible recipes with unambiguous required reagents and known prices. It uses minimum output and a 5% AH commission. Variable results use ≥. Deposits, optional materials and likelihood of sale are excluded.

## Optional Windows companion

[GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases) is the only distribution location for the optional Windows x64 companion. Use it only when a release explicitly includes a verified executable and checksum. Leave previously quarantined files removed. The addon ZIP contains no executable.

The companion downloads public prices and history from [Umbral Market](https://umbralmarket.com/forever), which sources auction data from Blizzard’s Battle.net API. It writes the addon’s local `Data.lua` and keeps market-specific data under `%LOCALAPPDATA%\NativeEconomy`. No Blizzard credentials or character uploads are needed. See [market selection and operation](tools/companion/README.md).

The provider snapshot expires as a current quote at **60 minutes**, even if just downloaded. At expiry the addon uses the last available local scan or shows no current quote. Historical observations remain available. **Import online history** reloads WoW’s UI to read the file. After updating the addon, press Enter in the companion or restart it to restore cached prices before reloading.

## Upgrading and troubleshooting

Keep both SavedVariables files. No conversion utility is required. `NativeEconomyDB` stores account-wide period and docking preferences. `NativeEconomyCharacterDB` stores character settings, window position, favorites, scan archives, holdings, wealth and transactions. Market histories remain separate. Back up the WTF folder with the game closed before testing an upgrade.

Use `/ne status` for the detected market, current source, snapshot time, owned auction status and mailbox state. If prices are missing, confirm the faction capital and companion market. Check Blizzard’s Auctions tab and full inbox for stale listings. If a click is unavailable, exit combat and try the slash command. Report the game build, addon version, first Lua error and reproduction steps. Keep character files private.

## Project

[Changelog](CHANGELOG.md) · [Validation and packaging](RELEASE.md) · [CurseForge description](CURSEFORGE.md)

Extracted from [NativeUI Economy at f3bc143](https://github.com/buelbuel/NativeUI/tree/f3bc1438c698383b6d1fcb66a77dd6b745d56e62/NativeUI_PriceHistory). The original project provided no separate license for this code. No new license is granted here.
