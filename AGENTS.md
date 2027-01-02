# NativeEconomy

Understand your economy.

A feature should solve a concrete gameplay, usability or information problem.

Visual consistency is desirable within our own interfaces, but it does not justify expanding into unrelated Blizzard systems.

Do not turn every visible inconsistency into another development task.

## Product identity and independence

NativeEconomy is the quiet, Blizzard-oriented personal economy layer for WoW Forever: a persistent price database, economic context for everyday decisions, and a readable view of personal finances. Function and reliability come before appearance and feature breadth.

- Standalone by design: no required or optional integrations with other economy addons as price providers. Do not integrate BootyBayBroker (BBB), BBB Data, their public API, internal tables, copied data, compatibility shims or TOC dependencies. Other addons are inspiration, not implementation dependencies.
- Own AH scans and searches are the core sources. Umbral Market is optional first-party-managed data enrichment through the existing companion; accumulated knowledge must remain usable without it. No bundled third-party market datasets, separate data addon, proprietary synchronization server or P2P synchronization. Standalone Data is off the roadmap.
- Ecosystem openness goes outward: a later documented, read-only NativeEconomy API may let independent addons consume permitted price estimates with provenance. Do not impersonate another addon, modify other addons, or redistribute provider data beyond its terms; verify permission before exposing externally sourced values.
- Keep observed asking prices, market-value estimates, daily references and confirmed transactions semantically distinct. Do not introduce invented observations or imply a historical estimate is an executable listing.
- Information belongs where the player needs it: concise tooltips and crafting feedback, optional depth in the inspector, a calm Overview with Gold and Net Worth together. Price age is neutral information, not a warning or a condition of availability. Preserve native interaction and avoid taint.
- Do not turn NativeEconomy into an all-in-one trading terminal, shopping/posting automation, deal sniper, farming tracker, profession-leveling guide or inventory manager. Screenshots of other addons are inspiration, not approved feature scope. Keep deferred Market/Profit research isolated.
- The owner verified normal play, restart, character switching, operation without the companion running and the Market Value presentation. Keep outstanding edge cases open. Use the mouseover keybinding for bags and leave Blizzard item clicks alone.

## Product areas

Primary navigation follows player intent. Keep related functionality together. New primary tabs require explicit owner approval.

- **Overview** explains wealth over time with Gold and Net Worth on one full-width chart.
- **Market** combines Blizzard Favorites and explicit local search in All Items.
- **Inventory** explains owned assets using bag and bank observations.
- **Activity** prioritizes full-width Listings, Transactions and Sales by Item tables.

Use shared typography, spacing, controls and currency formatting. Choose the layout that fits the task. Market and Inventory share one price inspector. Offer additional detail in context, including Inspect Item from Activity into Market. Keep placement independent of navigation.

## Roadmap

Only Alpha.15 is approved for implementation. Keep phases separate. Verify [financial evidence](docs/alpha-14-transaction-evidence.md), including incomplete and excluded records, with the owner before expanding Overview.

### Alpha.15 — Navigation & Information Architecture

Consolidate existing features under Overview, Market, Inventory and Activity.

### Alpha.16 — Financial Overview

Extend Overview with compact recorded auction activity and top sold items. Reuse verified Activity.lua aggregation. Avoid speculative metrics.

### Alpha.17 — Item Decisions

Improve Inventory and Activity / Listings with practical selling decisions and clearer auction states. Preserve manual selling and native controls.

### Beta.1 — Public NativeEconomy API

Document a small read-only Lua API for permitted price information. Remain independent of other economy addons. Expose provider data or derived values only with permission under applicable terms. Define a local-only scope if those terms restrict external data.

### RC.1 — Stabilization

Perform manual verification, focused bug fixes, documentation and packaging.

### 1.5.0 — Stable Release

Publish only after owner acceptance.

## Active branch

Use `stabilization/local-economy` as the sole active development branch. Before each change, fetch `origin`, inspect status, worktrees, local commits and divergence from `origin/stabilization/local-economy`. Preserve unpublished work. Integrate relevant newer fixes on the current stabilization base without resetting local work or replacing the product with an older checkout. Leave experimental and historical branches intact.

Before packaging, fetch again and compare the complete feature and module inventory with the latest remote and any newer local builds. Verify all TOC entries, Overview, item charts, transaction history, docking and the local Data.lua stub. Keep companion sources outside the addon ZIP. Build from the verified stabilization commit and inspect the complete archive.

## Development

- Keep this addon independently installable, versioned and releasable. Register its own Blizzard Settings category. Use local preferences, with Native by default. Follow the [visual reference](https://github.com/buelbuel/NativeSuite/blob/stabilization/independent-addons/docs/ui-style.md) for Modern where useful.
- No shared runtime, provider discovery, cross-addon settings, forced themes, global skins, compatibility layers or migration frameworks.
- Check Forever's FrameXML and API documentation. Prefer events and bounded updates. Preserve secure handlers and respect combat restrictions. A post-hook or delayed call cannot establish taint safety.
- Keep observed prices, valuation estimates and recorded transactions distinct. Preserve Activity inspection through Market, Favorites and docking. Keep the optional Umbral Market importer separate.
- Keep the Market and Profit experiments on their own branches. Split Ledger and acquisition costs remain research.
- Leave Blizzard's bags, Auction House and professions in control of their windows. Limit appearance to the economy window and its own tooltip.

## Permanent price policy

Collect continuously. Retain knowledge. Improve with use.

- Every valid scan, search and optional import feeds `NativeEconomyDB.prices[market]`. Keep Forever region, realm group and faction isolated. Use `E.PriceInfo` / `E.Price` for latest observations and `E.MarketValueInfo` / `E.MarketValue` for estimates.
- Market Value uses one low per observed UTC date, median of up to seven latest dates, rounded half up. Keep these bounded inputs independent of chart pruning. Exact variants use their own last ask. Label base fallback. Never write estimates into raw observations, listings or transactions.
- Never expire prices, replace a market on import, infer zero from missing listings or substitute download time for observation time. Resolve by timestamp, precision and local origin. Identify daily lows. Show source and age once.
- Bound chart data separately and retain predecessors. Only observed listing depth has a short lifetime. Keep wealth, transactions and reconciliation character-specific. Never reprice historical balances.
- Preserve the companion’s hourly gate, Retry-After handling and local reload. The game must remain useful without the companion or its export.

## Auction history invariants

- Use the active character and market’s transactions once. Filter by first observation. Keep notices, owned listings, mail snapshots and runtime references out of independent sums.
- Use Activity.lua for financial summaries. Keep payout refunds, unpaid sales, payable proceeds and inferred collection distinct. Net auction flow excludes pending payments and never establishes realized profit.
- Preserve unknowns. Count supported fields independently. Use matched net proceeds and quantities for unit averages, preserve fill multiplicity and require explicit evidence for lost deposits.

## Verification and delivery

- Use source review, Lua syntax checks and package inspection. No CI/CD, GitHub Actions, automated test suites, harnesses or benchmarks. Only the owner can verify live behavior in Forever. Keep critical reports open until then.
- Preserve historical releases and development branches. Never rewrite history or merge unverified changes. Package installable folders from the commit with git archive, matching the TOC version. Keep generated ZIPs, binaries and distribution artwork out of addon source packages.
