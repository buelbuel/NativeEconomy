# NativeEconomy companion

The addon works without a companion. Download the Windows x64 companion only from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases) when explicitly offered. Check the SHA-256 against the release checksum and scan with current Microsoft Defender definitions. Leave quarantined files removed.

The companion locates a nearby installed addon or checks known Forever installation paths. It runs independently and only writes the generated price file and its own cache. It never reads or modifies character SavedVariables.

Without arguments the companion stays open for hourly refreshes. The installed market takes precedence, followed by the newest valid cache. The default is EU / normal / horde. To select a market, append options such as `-region us -ruleset pvp -faction alliance -watch` to a Windows shortcut. Options are eu/us, normal/pvp/rp/rppvp and horde/alliance/neutral. Native in-game scans support faction markets only. Pass `-addon` with the installed addon folder to select a specific installation. Explicit flags without `-watch` run one sync.

The companion allows one download cycle per market per hour across launches and honors longer provider waits. Press Enter to restore the cache during the cooldown. The snapshot timestamp determines price freshness. On Windows only one companion can use the cache at a time. The lock prevents two launches from reserving the same download slot and Windows releases it on exit. After an addon update, the next scheduled refresh, restart or Enter restores the latest valid cached export. There is no folder watcher or polling.

## Price data and local files

The companion uses the Go standard library and HTTPS to fetch public data from [Umbral Market](https://umbralmarket.com/forever). It accepts bounded responses, validates region, house and time, and writes version-1 prices and history. It replaces files via temporary files in the destination directory. Avoid running multiple installations against the same addon directory.

Keep the addon folder writable by your Windows user. Cache files live under `%LOCALAPPDATA%\NativeEconomy`. If a read fails, check permissions and back up the directory before troubleshooting. A missing download during a cooldown requires waiting until the next permitted attempt. A stale snapshot remains historical even if restored just now.

## Build and verification

Run `go test ./...` and `go vet ./...` in this directory. See the [release checklist](../../RELEASE.md) for a reproducible Windows build. The companion executable is never included in the addon ZIP.
