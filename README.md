# NativeEconomy

By **masHugac**. Extracted from [NativeUI Economy at f3bc143](https://github.com/buelbuel/NativeUI/tree/f3bc1438c698383b6d1fcb66a77dd6b745d56e62/NativeUI_PriceHistory).

## Economy · Preview 17

Enable **NativeUI** and **NativeUI_PriceHistory**. The module is listed as **Economy** in AddOns and **Price History** in NativeUI settings. Existing prices, wealth history and preferences carry over. The Windows companion is optional.

| Open | How |
| --- | --- |
| Economy | Click the coin in the Combined Backpack, choose Economy in the AddOn compartment or type `/nph`. |
| Watchlist | Click the star beside the coin in the Combined Backpack. |
| Item Inspector | **Alt + right-click** a native AH browse result, bag item, profession reagent or output. You can also use `/nph <item ID or link>`. |

The backpack buttons toggle their windows independently. They share the utility row with the search field and leave Blizzard’s sorting and inventory actions intact. Bag clicks are observed only for native modified clicks outside combat, with no loot, merchant, socketing, stack split or cursor item involved. Blizzard’s context menu may still appear. No new keybindings are required.

### Watchlist and Item Inspector

Manage favorites using Blizzard’s auction house. The native AH normally searches for favorites when it opens. To refresh explicitly, click the **Favorites star in the auction house**. NativeUI never starts a favorites search or advances a results page. It observes native star changes and accepts complete favorites results only after checking the search context and each item’s membership.

The per-character cache keeps full item keys, including level, suffix and pet species. A missing listing never removes a favorite. Blizzard does not expose a list of all favorite keys, so a previously unseen, unlisted favorite may be missing until Blizzard returns it or you mark it in the AH. The last synchronized list is available away from the AH. Select a row to inspect it in place. The Watchlist remembers the last selection and period. All three windows save their positions independently.

The Inspector and Watchlist show the latest unit price, seven-day median of observed daily lows, bag quantity and estimated inventory value. Hover the chart for exact coin amounts. **24h** shows local observation times. **7d**, **30d** and **90d** show UTC daily lows. Missing listings leave gaps. **Copy Market Link** selects the Umbral Market URL for Ctrl+C or Cmd+C. Press Escape or leave the field to dismiss it.

### Prices and wealth

- **Scan AH** requests a manual scan at a recognized faction capital auction house. Requests have a 15-minute cooldown. A successful scan updates open windows without a reload. Local observations cover 24 hours and daily lows cover 90 days. Neutral and unrecognized AH locations are unsupported.
- **Import online history** reloads WoW to read the companion download and reopens Economy. [Umbral Market](https://umbralmarket.com/forever) provides minimum listed buyouts from Blizzard’s Battle.net API. Daily history is available on the first sync. Hourly history builds while the companion runs.
- All views use the latest complete snapshot for the current market. An absent price stays unknown. Prices and quantities use the base item ID, so different variants can share values. Prices are listings, not completed sales.
- **Net Worth** is blue. **Gold**, **Inventory**, **Bank** and **Auctions** use gold, turquoise, violet and green labels matching the allocation bar. Hover the valuation status to see excluded holdings and cache ages. Visit the bank and the AH’s own-auctions tab to populate those caches. Valuations include gold, unbound bag and bank items and active owned auctions. Equipped items, mail, unpriced items, sold auctions and guild or account banks are excluded.
- History is local to the character and market, with at most two observations per 15-minute bucket. Long charts retain the first, last, highest and lowest observations in each time column. Hover to inspect the nearest original observation and any valuation notes.

Settings let you toggle wealth tracking, item tooltip prices and crafting estimates independently. Tooltips show unit and hovered stack prices and stale data warnings. An uncached seven-day median appears on the next frame if the item is still under the cursor. Recipe rows show profit in green, losses in red and missing estimates in gray. Estimates use required materials, minimum output (≥ for variable yield) and AH commission. They exclude optional allocations, deposits and sale probability.

Use `/nph status` for chart, data, tooltip and last-click diagnostics. There are no automatic scans, trading actions or character-data uploads.

### Performance and saved data

A scan builds a new price index in small batches. Keep the auction house open until it finishes. Entering combat, closing the auction house or receiving incomplete results leaves the previous snapshot available. The first successful scan also packs older local price tables into sparse blocks. This costs extra work during the scan and on first history access. Existing tables are readable immediately, with no conversion at login. Back up SavedVariables before reverting to an older preview that cannot read the packed blocks.

The latest complete snapshot supplies unit prices to every view. The optional companion still exports a Lua file that WoW reads on login or reload. Encoded series are decoded on demand. Economy caches up to 16 prepared item charts and 128 item quotes. The chart hover handler runs only while the pointer is over a visible chart.

Wealth updates changed bags and reuses holdings values for gold-only changes. Tracking records up to two observations per 15-minute interval and prunes old history daily. Disabling tracking stops its recording timer. Recipe requirements are cached for the current profession and reused when prices change.

### Companion (Windows)

Players do not need Go, Git, a terminal or a build environment.

1. Install `NativeUI` and `NativeUI_PriceHistory` in your WoW Forever AddOns folder.
2. Start the prebuilt **NativeUI-PriceHistory.exe** (distributed separately) by double-clicking it. It searches standard WoW installation paths; if necessary, paste the installed addon folder path.
3. Leave the window open or minimized. After the first successful download, reload WoW. The default market is EU / Normal / Horde. Press **Enter** in the companion to request an update; it downloads new bulk data at most once per hour, including across restarts. During the cooldown it restores the latest cached download and shows when the next online update is allowed.
4. Alt + right-click an auction browse result or supported inventory item. The dashboard's **Import online history** button imports the companion download by reloading WoW and reopens the dashboard. If no data is available, the window displays a missing-data message.

No Blizzard credentials or other third-party software are needed. The executable is portable. Run only one companion instance at a time. WoW loads the newly downloaded Data.lua on login or /reload, not while Lua files are already loaded. The persistent hourly cache, request state and last successful download are stored in the OS user cache directory (Windows: %LOCALAPPDATA%\\NativeUI\\PriceHistory). The companion copies existing legacy caches on first start; start it before replacing the old addon directory so existing files can be migrated. Data.lua in the addon directory is only an export. While the companion is running, it checks the export every five seconds and restores missing/replaced data from the external cache without making additional API requests. Reload WoW after the restore. If all old cache files were already deleted, the next successful sync recreates them. Do not start a second copy of the companion. Provider data is an hourly snapshot, not a direct real-time in-game AH query. The preview executable is not digitally signed and has not been tested on a live Windows/WoW installation.

Developer-only source and build instructions: [tools/pricehistory](tools/pricehistory/README.md).

## Live validation

Use the same character, layout and market data for comparisons. Check login and reload, action paging, forms, vehicles, Quick Keybind, Edit Mode and combat transitions. Record the first blocked action and what triggered it. Check scan interruption and completion, tooltip stacks, recipe scrolling, bag shortcuts, favorite changes, saved window positions and price and wealth history after reload.

For client measurements, compare idle, combat, scanning and repeated window opens using [Forever’s addon profiler](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AddOnProfilerDocumentation.lua) and [addon memory counters](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/PerformanceDocumentation.lua). Standalone Lua timings exclude the client’s UI, secure execution, network latency and SavedVariables writer.
