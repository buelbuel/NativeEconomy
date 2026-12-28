# NativeEconomy

Understand your economy.

A feature should solve a concrete gameplay, usability or information problem.

Visual consistency is desirable within our own interfaces, but it does not justify expanding into unrelated Blizzard systems.

Do not turn every visible inconsistency into another development task.

## Development

- Keep this addon independently installable, versioned and releasable. Register its own Blizzard Settings category. Use local preferences, with Native by default. Follow the [visual reference](https://github.com/buelbuel/NativeSuite/blob/stabilization/independent-addons/docs/ui-style.md) for Modern where useful.
- No shared runtime, provider discovery, cross-addon settings, forced themes, global skins, compatibility layers or migration frameworks.
- Check Forever's FrameXML and API documentation. Prefer events and bounded updates. Preserve secure handlers and respect combat restrictions. A post-hook or delayed call cannot establish taint safety.
- Keep observed prices, valuation estimates and recorded transactions distinct. Preserve price freshness, direct History charts, item inspection, Favorites and docking. Keep the optional Umbral Market importer separate.
- Keep the Market and Profit experiments on their own branches. Sales and Split Ledger remain research.
- Leave Blizzard's bags, Auction House and professions in control of their windows. Limit appearance to the economy window and its own tooltip.

## Verification and delivery

- Use source review, Lua syntax checks and package inspection. No CI/CD, GitHub Actions, automated test suites, harnesses or benchmarks. Only the owner can verify live behavior in Forever. Keep critical reports open until then.
- Preserve historical releases and development branches. Never rewrite history or merge unverified changes. Package installable folders from the commit with git archive, matching the TOC version. Keep generated ZIPs, binaries and distribution artwork out of addon source packages.
