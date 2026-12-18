
# Price History companion — development

Go 1.22 or later is required only to build from source. From this directory:

```sh
go test ./...
go build -o pricehistory .
```

Windows x64 portable build from Linux/macOS:

```sh
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags='-s -w' -o NativeUI-PriceHistory.exe .
```

No arguments: discover installed addon folder, use EU / Normal / Horde and refresh every hour. Press Enter to request an update or restore cached data during the persistent one-hour provider cooldown. Optional flags: `-addon`, `-region`, `-ruleset`, `-faction`, `-watch`. Explicit flags without `-watch` perform a single sync. Use `-help` for details. Keep generated data out of git. Data by [Umbral Market](https://umbralmarket.com/forever).

For the addon's price-data regression check, run `lua5.1 prices_test.lua` from this directory. It exercises snapshot precedence, archived blocks, missing listings, daily lows and median invalidation directly in Lua. It does not load the game UI.
