# NativeEconomy companion

[Download the optional Windows x64 app](https://github.com/buelbuel/NativeEconomy/releases/latest/download/NativeEconomy-Companion.exe) to update prices and history from [Umbral Market](https://umbralmarket.com/forever). Open the executable and check the market and addon path. Use **Select WoW folder** to change installations. Run `/reload` in WoW after a refresh.

**Last attempt** records a network check. **Last download** records a successfully exported new snapshot. Times are local. Earlier builds may have no recorded times. **Next allowed** includes the hourly cooldown and any longer provider wait. Coverage counts priced base items and timestamps on the daily and intraday axes. Individual items can have fewer points. The snapshot age updates locally each minute.

**Refresh now** restores the validated local export even during cooldown, including after an addon update. After a successful refresh, run `/reload` or choose **Reload local data** on Dashboard. Only the companion contacts the provider.

## Publication and saved prices

[Data by Umbral Market](https://umbralmarket.com/forever) · [API rules](https://umbralmarket.com/forever/developers.txt)

While open the app checks `/houses` on the existing hourly schedule. The realm set's `updated` is Blizzard's publication time. The faction's `scanned` is Umbral's read time. For example, an EU normal Horde check at 20:09 UTC still returned 19:00, read at 19:15:07. The API describes approximate hourly publication without promising a fixed minute. A fixed offset could miss a later update.

An unchanged publication skips both bulk endpoints. When newer, the companion checks the selected house's `/items` timestamp before fetching `/history`. Equal timestamps add no observation. The hourly gate survives restarts and manual refreshes. The provider recommends one bulk request per house per hour and enforces 200 requests per minute per IP per endpoint. HTTP 429 responses with longer Retry-After times extend the wait.

The displayed snapshot time and age come from the provider’s `ts`. A cached export can be loaded during cooldown. If daily history fails, valid new prices and intraday observations are exported with the previous validated daily section when available. On a first download that section can be empty. Invalid markets and regressing snapshots are rejected. File replacements are atomic.

NativeEconomy 1.5.0-alpha.7 merges the export into account-wide SavedVariables for the matching faction market. It retains prices indefinitely, including items absent from later downloads. Once imported, estimates work with the companion closed or removed, even after an addon update replaces `Data.lua`. The app never needs to run during play. Use **Reload local data** after a download to import it before the file is replaced.

Closing exits by default. Enable the tray checkbox to hide the window on minimize or close. Double-click the icon to restore it or right-click for **Open**, **Refresh now** and **Exit**.

The installed market takes precedence, then the newest valid cache, then EU / normal / horde. To override it, add `-region us -ruleset pvp -faction alliance` to a shortcut. Options are eu/us, normal/pvp/rp/rppvp and horde/alliance/neutral. The addon uses matching faction markets only. Use `-addon` to specify the installed NativeEconomy folder.

Keep the addon folder writable. The app writes `Data.lua` and stores its cache and selected path under `%LOCALAPPDATA%\NativeEconomy`. It never reads character SavedVariables.

## Build

For a numeric release version, from a clean checkout, run `python3 tools/package.py` at the repository root with Go and Git installed. The addon ZIP, Windows executable and checksums go into `dist/`. Go embeds `icon_windows_amd64.syso` automatically.

Only when changing the logo or application manifest, regenerate the icon and resource from the repository root with ImageMagick and Go.

```sh
cd tools/companion
convert ../../curseforge/logo/NativeEconomy.png -define icon:auto-resize=256,128,64,48,32,24,16 assets/icon.ico
go run github.com/akavel/rsrc@v0.10.2 -arch amd64 -ico assets/icon.ico -manifest assets/app.manifest -o icon_windows_amd64.syso
```
