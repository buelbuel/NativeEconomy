# NativeEconomy

Understand your economy.

A feature should solve a concrete gameplay, usability or information problem.

Visual consistency is desirable within our own interfaces, but it does not justify expanding into unrelated Blizzard systems.

Do not turn every visible inconsistency into another development task.

## Active branch

Use `stabilization/local-economy` as the sole active development branch. Before each change, fetch `origin`, inspect status, worktrees, local commits and divergence from `origin/stabilization/local-economy`. Preserve unpublished work. Integrate relevant newer fixes on the current stabilization base without resetting local work or replacing the product with an older checkout. Leave experimental and historical branches intact.

Before packaging, fetch again and compare the complete feature and module inventory with the latest remote and any newer local builds. Verify all TOC entries, Dashboard, item charts, transaction history, docking and the local Data.lua stub. Keep companion sources outside the addon ZIP. Build from the verified stabilization commit and inspect the complete archive.

## Development

- Keep this addon independently installable, versioned and releasable. Register its own Blizzard Settings category. Use local preferences, with Native by default. Follow the [visual reference](https://github.com/buelbuel/NativeSuite/blob/stabilization/independent-addons/docs/ui-style.md) for Modern where useful.
- No shared runtime, provider discovery, cross-addon settings, forced themes, global skins, compatibility layers or migration frameworks.
- Check Forever's FrameXML and API documentation. Prefer events and bounded updates. Preserve secure handlers and respect combat restrictions. A post-hook or delayed call cannot establish taint safety.
- Keep observed prices, valuation estimates and recorded transactions distinct. Preserve direct History charts, item inspection, Favorites and docking. Keep the optional Umbral Market importer separate.
- Keep the Market and Profit experiments on their own branches. Sales and Split Ledger remain research.
- Leave Blizzard's bags, Auction House and professions in control of their windows. Limit appearance to the economy window and its own tooltip.

## Permanent price policy

Collect continuously. Retain knowledge. Improve with use.

- Every valid scan, search and optional import feeds `NativeEconomyDB.prices[market]`. Keep Forever region, realm group and faction isolated. All estimates use `E.PriceInfo` or its amount accessor `E.Price`.
- Never expire prices, replace a market on import, infer zero from missing listings or substitute download time for observation time. Resolve by timestamp, precision and local origin. Identify daily lows. Show source and age once.
- Bound chart data separately and retain predecessors. Only observed listing depth has a short lifetime. Keep wealth, transactions and reconciliation character-specific. Never reprice historical balances.
- Preserve the companion’s hourly gate, Retry-After handling and local reload. The game must remain useful without the companion or its export.

## Verification and delivery

- Use source review, Lua syntax checks and package inspection. No CI/CD, GitHub Actions, automated test suites, harnesses or benchmarks. Only the owner can verify live behavior in Forever. Keep critical reports open until then.
- Preserve historical releases and development branches. Never rewrite history or merge unverified changes. Package installable folders from the commit with git archive, matching the TOC version. Keep generated ZIPs, binaries and distribution artwork out of addon source packages.
