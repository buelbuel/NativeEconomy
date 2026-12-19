# NativeEconomy companion

Run the portable Windows x64 executable beside an installed addon or let it find your Forever installation. It runs independently and only writes the generated price file and its own cache. It never reads or modifies character SavedVariables.

Double-click to keep it running. The installed market takes precedence, followed by the newest valid cache. The default is EU / normal / horde. To select a market, append options such as `-region us -ruleset pvp -faction alliance -watch` to a Windows shortcut. Options are eu/us, normal/pvp/rp/rppvp and horde/alliance/neutral. Native in-game scans support faction markets only. Pass `-addon` with the installed addon folder to select a specific installation. Explicit flags without `-watch` run one sync.

The companion allows one download cycle per market per hour across launches and honors longer provider waits. Press Enter to restore the cache during the cooldown. The snapshot timestamp determines price freshness. On Windows only one companion can use the cache at a time. Windows folder notifications trigger cache restoration after addon updates. Restart the companion if the entire folder is replaced.

## Build

From this directory with Go 1.22 or later, run the following command.

```sh
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o ../../NativeEconomy-Companion.exe .
```
