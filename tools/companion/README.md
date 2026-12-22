# NativeEconomy companion

[Download the optional Windows x64 app](https://github.com/buelbuel/NativeEconomy/releases/latest/download/NativeEconomy-Companion.exe) to update prices and history from [Umbral Market](https://umbralmarket.com/forever). Open the executable and check the market and addon path. Use **Select WoW folder** to change installations. Run `/reload` in WoW after a refresh.

The window separates the last download this session from the market snapshot. Provider prices are fresh for 60 minutes after observation and remain clearly marked valuation references for up to three hours. Downloading never resets observation age. **Refresh now** restores cached data during the hourly cooldown, including after an addon update. If current prices are unavailable, valid daily history can still be saved with the previous verified quotes or on its own. The addon loads each component independently. Longer provider waits also apply across restarts.

Closing exits by default. Enable the tray checkbox to hide the window on minimize or close. Double-click the icon to restore it or right-click for **Open**, **Refresh now** and **Exit**.

The installed market takes precedence, then the newest valid cache, then EU / normal / horde. To override it, add `-region us -ruleset pvp -faction alliance` to a shortcut. Options are eu/us, normal/pvp/rp/rppvp and horde/alliance/neutral. The addon uses matching faction markets only. Use `-addon` to specify the installed NativeEconomy folder.

Keep the addon folder writable. The app writes `Data.lua` and stores its cache and selected path under `%LOCALAPPDATA%\NativeEconomy`. It never reads character SavedVariables.

## Build

From a clean checkout, run `python3 tools/package.py` at the repository root with Go and Git installed. The addon ZIP, Windows executable and checksums go into `dist/`. Go embeds `icon_windows_amd64.syso` automatically.

Only when changing the logo or application manifest, regenerate the icon and resource from the repository root with ImageMagick and Go.

```sh
cd tools/companion
convert ../../curseforge/logo/NativeEconomy.png -define icon:auto-resize=256,128,64,48,32,24,16 assets/icon.ico
go run github.com/akavel/rsrc@v0.10.2 -arch amd64 -ico assets/icon.ico -manifest assets/app.manifest -o icon_windows_amd64.syso
```
