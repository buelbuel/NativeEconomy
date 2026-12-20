package main

import (
	"bytes"
	"errors"
	"log"
	"os"
	"path/filepath"
	"regexp"
	"strings"
)

func expectedMarket(c config) string {
	return strings.ToUpper(c.region) + " / " + c.ruleset + " / " + c.faction
}

var marketName = regexp.MustCompile(`^(EU|US) / (normal|pvp|rp|rppvp) / (horde|alliance|neutral)$`)
var syncName = regexp.MustCompile(`^\.ne-sync-(eu|us)-(normal|pvp|rp|rppvp)-(horde|alliance|neutral)\.data$`)

func (c *config) selectMarket(market string) {
	m := marketName.FindStringSubmatch(market)
	c.region, c.ruleset, c.faction = strings.ToLower(m[1]), m[2], m[3]
}

func prepareCache(c *config) error {
	base, err := os.UserCacheDir()
	if err != nil {
		return err
	}
	if c.cacheDir == "" {
		c.cacheDir = filepath.Join(base, "NativeEconomy")
	}
	if err := os.MkdirAll(c.cacheDir, 0700); err != nil {
		return err
	}
	log.Print("Persistent cache: ", c.cacheDir)
	return nil
}

// Keep the newest verified copy for this market. Only a validated
// timestamp may block an incoming download or be reported as cached.
func ensureProjection(c config) (int64, error) {
	_, backup := syncFiles(c)
	target := filepath.Join(c.addon, "Data.lua")
	current, err := os.ReadFile(target)
	if err != nil && !os.IsNotExist(err) {
		return 0, err
	}
	cached, err := os.ReadFile(backup)
	if err != nil && !os.IsNotExist(err) {
		return 0, err
	}
	want := expectedMarket(c)
	market, stamp, clean, cacheErr := projection(cached)
	if cacheErr == nil && market == want && bytes.Equal(current, cached) {
		return stamp, nil
	}
	if m, ts, b, e := projection(current); e == nil && m == want && (market != m || ts > stamp) {
		return ts, atomicWrite(backup, b)
	}
	if len(cached) == 0 {
		return 0, nil
	}
	if cacheErr != nil || market != want {
		return 0, errors.New("invalid cached download")
	}
	if err := atomicWrite(target, clean); err != nil {
		return stamp, err
	}
	log.Print("Restored downloaded prices after addon update. /reload in WoW.")
	return stamp, nil
}

// A double-click retains the installed market. After an addon update the
// newest verified cache supplies the default if the projection is missing.
func useCachedMarket(c *config) error {
	data, err := os.ReadFile(filepath.Join(c.addon, "Data.lua"))
	if err != nil && !os.IsNotExist(err) {
		return err
	}
	if market, _, _, e := projection(data); e == nil {
		c.selectMarket(market)
		return nil
	}
	entries, err := os.ReadDir(c.cacheDir)
	if err != nil {
		return err
	}
	var latest int64
	for _, f := range entries {
		m := syncName.FindStringSubmatch(f.Name())
		if m == nil {
			continue
		}
		b, err := os.ReadFile(filepath.Join(c.cacheDir, f.Name()))
		if err != nil {
			return err
		}
		market, ts, _, err := projection(b)
		if err != nil || ts <= latest || market != strings.ToUpper(m[1])+" / "+m[2]+" / "+m[3] {
			continue
		}
		c.selectMarket(market)
		latest = ts
	}
	return nil
}
