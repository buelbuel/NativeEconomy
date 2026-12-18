# NativeEconomy companion

The portable Windows x64 builds require no installation. Use the offline migration executable once with WoW closed. Use the regular companion for optional online updates. Run only one instance. The companion checks for addon updates every five seconds and limits provider requests to one per hour per market, including across restarts.

For a different market, create a Windows shortcut to the companion. Append the desired options to the Target field after the closing quote, for example `-region us -ruleset pvp -faction alliance -watch`. Options are eu/us, normal/pvp/rp/rppvp and horde/alliance/neutral. Native in-game scans support faction markets only. An explicit `-addon` path selects the installation. Explicit flags without `-watch` run one sync. The offline `-migrate` mode skips the network and requires a closed game.

## Build

From this directory, using Go 1.22 or later:

```sh
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o ../../NativeEconomy-Companion.exe .
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -w -X main.mode=migrate" -o ../../NativeEconomy-Migrate.exe .
```

Commit the updated executable(s) alongside the source changes. No CI or release packaging is required.
