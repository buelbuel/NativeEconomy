# NativeEconomy 0.1.0-alpha.1

Independent release for WoW Forever, Interface 16001. The game addon, optional companion and one-time offline importer share the same prerelease version. Keep generated market data, personal files and executables out of Git.

From a clean source checkout, use Lua 5.1 for syntax and data checks, then run the [companion checks and Windows builds](tools/companion/README.md). Package only tracked addon files with the stub Data.lua.

```sh
git archive --format=zip -o NativeEconomy-0.1.0-alpha.1.zip HEAD NativeEconomy/
```

Distribute the addon, the two Windows x64 executables and their checksums separately. Use the independent repository's issue tracker and prerelease process. Record the exact commit and build environment for each candidate.

## Acceptance checks

Check standalone and combined installs on Forever. Compare an upgraded character with backup figures before and after a reload. Check the default period on a second character, local scan interruptions, favorites changes, search and sort in the Combined Backpack, both item tooltips, recycled profession rows, multiple markets and reopening each chart. Check combat transitions and the first Lua error or blocked action. Ensure the companion respects cooldowns after restarts and restores Data.lua after updates.

Standalone Lua and Go checks cannot verify native rendering, secure behavior, Windows security prompts or live auction throttling. Compare login, idle, scan and long-session metrics on the same client with C_AddOnProfiler.GetAddOnMetric and the addon memory counters.
