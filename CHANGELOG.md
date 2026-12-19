# Changelog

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

[Optional companion on GitHub](https://github.com/buelbuel/NativeEconomy)
