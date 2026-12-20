# NativeEconomy companion

**Unreleased source.** Windows Defender quarantined the beta.1 executable. Keep it removed. Distribution requires verification of the exact candidate with current Defender definitions.

The companion locates a nearby installed addon or checks known Forever installation paths. It runs independently and only writes the generated price file and its own cache. It never reads or modifies character SavedVariables.

Without arguments the companion stays open for hourly refreshes. The installed market takes precedence, followed by the newest valid cache. The default is EU / normal / horde. To select a market, append options such as `-region us -ruleset pvp -faction alliance -watch` to a Windows shortcut. Options are eu/us, normal/pvp/rp/rppvp and horde/alliance/neutral. Native in-game scans support faction markets only. Pass `-addon` with the installed addon folder to select a specific installation. Explicit flags without `-watch` run one sync.

The companion allows one download cycle per market per hour across launches and honors longer provider waits. Press Enter to restore the cache during the cooldown. The snapshot timestamp determines price freshness. On Windows only one companion can use the cache at a time. The lock prevents two launches from reserving the same download slot and Windows releases it on exit. After an addon update, the next scheduled refresh, restart or Enter restores the latest valid cached export. There is no folder watcher or polling.

## Build

For local validation with Go 1.22 or later, run these commands from this directory. Keep test builds separate from the published executable.

```sh
go test ./...
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o NativeEconomy-Companion.exe .
```
