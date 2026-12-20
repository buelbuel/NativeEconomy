# NativeEconomy companion

The optional Windows x64 companion imports and updates Umbral Market prices and history for NativeEconomy. Download `NativeEconomy-Companion.exe` from [GitHub Releases](https://github.com/buelbuel/NativeEconomy/releases).

The companion locates a nearby installed addon or checks known Forever installation paths. It runs independently and only writes the generated price file and its own cache. It never reads or modifies character SavedVariables.

Without arguments the companion stays open for hourly refreshes. The installed market takes precedence, followed by the newest valid cache. The default is EU / normal / horde. To select a market, append options such as `-region us -ruleset pvp -faction alliance -watch` to a Windows shortcut. Options are eu/us, normal/pvp/rp/rppvp and horde/alliance/neutral. Native in-game scans support faction markets only. Pass `-addon` with the installed addon folder to select a specific installation. Explicit flags without `-watch` run one sync.

The companion allows one download cycle per market per hour across launches and honors longer provider waits. Press Enter to restore the cache during the cooldown. The snapshot timestamp determines price freshness. On Windows only one companion can use the cache at a time. The lock prevents two launches from reserving the same download slot and Windows releases it on exit. After an addon update, the next scheduled refresh, restart or Enter restores the latest valid cached export. There is no folder watcher or polling.

## Price data and local files

The companion uses the Go standard library and HTTPS to fetch public data from [Umbral Market](https://umbralmarket.com/forever). It accepts bounded responses, validates region, house and time, and writes version-1 prices and history. It replaces files via temporary files in the destination directory. Avoid running multiple installations against the same addon directory.

Keep the addon folder writable by your Windows user. Cache files live under `%LOCALAPPDATA%\NativeEconomy`. If a read fails, check permissions and back up the directory before troubleshooting. A missing download during a cooldown requires waiting until the next permitted attempt. A stale snapshot remains historical even if restored just now.

## Build

From a clean checkout, run `python3 tools/package.py` at the repository root with Go and Git installed. The addon ZIP, Windows executable and checksums go into `dist/`. Go embeds `icon_windows_amd64.syso` automatically.

Only when changing the logo, regenerate the icon and resource from the repository root with ImageMagick and Go.

```sh
cd tools/companion
convert ../../curseforge/logo/NativeEconomy.png -define icon:auto-resize=256,128,64,48,32,24,16 assets/icon.ico
go run github.com/akavel/rsrc@v0.10.2 -arch amd64 -ico assets/icon.ico -o icon_windows_amd64.syso
```
