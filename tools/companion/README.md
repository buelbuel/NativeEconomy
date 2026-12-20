# NativeEconomy companion

This optional Windows tool imports [Umbral Market](https://umbralmarket.com/forever) prices into NativeEconomy’s generated price file. It leaves character SavedVariables untouched.

**Distribution is paused.** Microsoft Defender quarantined the beta.1 executable. Keep it removed. Any replacement requires verification with current Defender definitions before distribution.

Run `go test ./...` in this directory to check the source. Use `-addon` to select an installation and `-region`, `-ruleset` and `-faction` to select a market. Explicit options run one sync unless you add `-watch` for hourly refreshes.
