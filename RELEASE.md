# NativeEconomy 1.0.0 release candidate

**Hold stable publication pending live acceptance.** The TOC carries the intended release version. A build in `dist/` is a private test candidate until approved. Keep the candidate branch separate from main while verifying.

## Release findings

| Priority | Finding and disposition |
| --- | --- |
| P0 | Real client approval remains open. Run the checklist below with Lua errors enabled. Simulations cannot establish visual quality, combat safety or absence of taint. |
| P0 for the companion | A previous Windows build triggered Microsoft Defender. Verify the SHA-256 and scan this exact executable with current Defender definitions before execution or distribution. If blocked, leave it removed and withhold the executable. No code signing or Defender clearance is claimed. |
| P1 | Resolved in source and simulation. Incomplete transfers no longer count stale source stacks, partial AH responses preserve the last verified list, and a delayed expiry callback cannot keep an expired quote current. |
| P1 | Resolved in source and simulation. Hidden docking targets allow manual access, obsolete open requests are cancelled, and narrow layouts use a locked fallback. Confirm native event order in game. |
| P2 | Filter before row construction, reuse transaction data, skip sorting ordered history, bound local companion reads and keep distribution outputs out of Git. |
| P3 | Defer new options, automation and additional visual features. |

### Storage and review scope

No migration utility or history schema change is required. Login clears the retired account preference. Valid favorites, per-character choices, market identifiers and histories remain in place. Invalid disposable cache structures can be rebuilt. Invalid observation records are skipped while preserving valid neighbors. Existing 24-hour and 90-day retention rules still apply. Make a private backup of both SavedVariables files before live testing.

The audit compared the available Forever auction API documentation and Blizzard UI source for indexed owned results, replication fields, event payloads, mailbox attachments and combined bag search anchors. The addon observes protected actions through hooks. It never submits bids, collects mail or automates sales. Live risk areas include bag search layout, recipe row sizing, modified clicks and frame anchoring during combat. The companion uses Go's standard library, HTTPS and local cache files. It generates numeric Lua data, validates cached exports against a fixed grammar and preserves the per-market cooldown. It never interprets downloaded Lua or reads character files.

The repository has no separate license grant. Keep authorship, NativeUI provenance and Umbral Market attribution. Confirm the intended CurseForge license selection with the rights holder before publication.

## Repeatable checks

From the repository root with Lua 5.1, Go, Git and Python 3 installed on the developer machine, run

```sh
luac -p NativeEconomy/*.lua tools/test_*.lua
lua tools/test_holdings.lua
lua tools/test_prices.lua
lua tools/test_docking.lua
lua tools/test_lists.lua bench
(cd tools/companion && go test -count=1 ./... && go vet ./...)
python3 tools/package.py
(cd dist && sha256sum -c SHA256SUMS.txt)
```

The packaging command requires a clean checkout. Use Go 1.27.5, Python 3.12 and LF checkouts for reproducing this candidate. It reads the TOC, checks the price stub, writes a fixed-order, fixed-timestamp ZIP and cross-compiles the separate Windows x64 executable. Check the same commit with a fresh checkout and compare both outputs. Any rebuild with a different checksum needs a new scan.

### Local measurements

Lua 5.1.5 on Linux, baseline `3562df2` and the candidate. The same list test ran in both trees with 10,000 transactions for 1,000 items. Numbers are medians of three runs of nine measured refreshes. The harness stops garbage collection within a refresh and reports allocated Lua heap, not resident memory. It mocks frame drawing and measures list construction and ordering. These are not in-game frame times.

| History query | Baseline ms | Candidate ms | Baseline KiB | Candidate KiB |
| --- | ---: | ---: | ---: | ---: |
| ID, 10 matches | 12.44 | 2.01 | 4,101 | 4.7 |
| Name, 10 matches | 16.01 | 3.57 | 4,133 | 128 |
| All rows | 45.63 | 9.40 | 7,175 | 4,050 |

A separate simulated login loading Core, Reconcile and Wealth with 17,280 wealth observations and 10,000 transactions took about 11 ms before and 15 ms after. The additional validation checks stored observations once at login. A 17,280-observation chart simulation preserved extrema and reused drawing objects on the second draw.

## In-game acceptance

- [ ] Start with fresh data and without the companion. Check one backpack coin, compartment, slash commands, Settings and item shortcuts. Repeat with backed-up beta data and confirm the same favorites, settings, wealth and transactions across reloads and a character switch.
- [ ] Open manually before visiting the AH. Exercise both docks, manual close and reopen, repeated parent cycles, both parents open, separate bags, parent movement and resizing, and floating position after reload. Test a narrow screen, different UI scales and combat entry and exit.
- [ ] Inspect all six tabs, native selection artwork, row tooltips, list filters, sorting, cleared searches, item links, missing item data and empty lists. Check chart hover, median guides, gaps and 24h through 90d periods.
- [ ] Scan a faction capital, interrupt a second permitted scan and confirm the previous complete prices survive. On a verified companion installation, compare markets, local precedence and the 60-minute expiry across an open tooltip, Dashboard, list, Search and recipe. Confirm retained history.
- [ ] Move a stack between bags and bank, close the bank mid-update, revisit, post a stack, observe split sales, buy an item, cancel a listing and check expired returns. Compare with Blizzard’s Auctions tab. Collect mail in parts and reload. Confirm cash, attachments, ownership and transaction counts exactly once.
- [ ] Check a fixed and variable-output recipe and one with an unknown reagent. Confirm the 5% fee, unavailable estimates and restored label widths when disabled. Repeat with other UI addons and check blocked actions and Lua errors.
- [ ] On Windows, check the candidate checksum and Defender result first. If cleared, test startup, duplicate launch, cache restoration, provider failure, cooldown across restart and normal exit without elevation.

## Publishing after acceptance

Publish the approved commit through [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases). Attach `NativeEconomy-1.0.0.zip`, the separately approved `NativeEconomy-Companion.exe` and `SHA256SUMS.txt` covering only distributed assets. If the optional companion is withheld, omit its checksum as well. Use the first changelog entry for release notes. Upload only the addon ZIP to CurseForge with [the project description](CURSEFORGE.md). Never commit generated files or use raw repository links for distribution. Keep older releases and tags intact.
