# NativeEconomy companion

The portable Windows x64 builds require no installation. Use the offline migration executable once with WoW closed. Use the regular companion for optional online updates. Run only one instance. The companion checks for addon updates every five seconds and limits provider requests to one per hour per market, including across restarts.

For a different market, create a Windows shortcut to the companion. Append the desired options to the Target field after the closing quote, for example `-region us -ruleset pvp -faction alliance -watch`. Options are eu/us, normal/pvp/rp/rppvp and horde/alliance/neutral. Native in-game scans support faction markets only. An explicit `-addon` path selects the installation. Explicit flags without `-watch` run one sync. The offline `-migrate` mode skips the network and requires a closed game.

## Developer checks and builds

Use Go 1.22 or later, the standard library and Lua 5.1. From this directory run the following in a POSIX shell.

```sh
lua prices_test.lua
go test ./...
go vet ./...
export GOOS=windows GOARCH=amd64 CGO_ENABLED=0
go build -trimpath -ldflags="-s -w" -o NativeEconomy-Companion.exe .
go build -trimpath -ldflags="-s -w -X main.mode=migrate" -o NativeEconomy-Migrate.exe .
```

The migration tests use temporary directories and data literals. The Lua checks exercise the actual price functions without loading Blizzard's UI. Data by [Umbral Market](https://umbralmarket.com/forever).
