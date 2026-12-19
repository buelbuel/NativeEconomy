package main

import (
	"bytes"
	"errors"
	"log"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
)

func expectedMarket(c config) string {
	return strings.ToUpper(c.region) + " / " + c.ruleset + " / " + c.faction
}

var marketName = regexp.MustCompile(`^(EU|US) / (normal|pvp|rp|rppvp) / (horde|alliance|neutral)$`)
var syncName = regexp.MustCompile(`^\.ne-sync-(eu|us)-(normal|pvp|rp|rppvp)-(horde|alliance|neutral)\.(attempt|data)$`)

func (c *config) selectMarket(market string) bool {
	m := marketName.FindStringSubmatch(market)
	if m == nil {
		return false
	}
	c.region, c.ruleset, c.faction = strings.ToLower(m[1]), m[2], m[3]
	return true
}
func timestamp(v any) bool {
	return index(v) && v.(float64) > 0 && v.(float64) <= float64(time.Now().Unix())
}

// Parse the literal, then require a byte-for-byte match to the trusted
// exporter. A plausible header alone is never permission to install Lua.
func projection(b []byte) (string, int64, []byte, error) {
	if len(b) > limit {
		return "", 0, nil, errors.New("oversized price export")
	}
	b = bytes.ReplaceAll(b, []byte("\r\n"), []byte("\n"))
	_, body, ok := bytes.Cut(b, []byte("local _, ns = ...\n"))
	invalid := errors.New("invalid or incomplete generated price export")
	if !ok {
		return "", 0, nil, invalid
	}
	t, err := parse(body, "ns.data")
	if err != nil {
		return "", 0, nil, err
	}
	market, _ := t["market"].(string)
	if !marketName.MatchString(market) || t["version"] != float64(1) || !timestamp(t["updated"]) {
		return "", 0, nil, invalid
	}
	ts := int64(t["updated"].(float64))
	currents, err := t.child("current")
	if err != nil || len(currents) == 0 {
		return "", 0, nil, invalid
	}
	current := make(map[int]int64, len(currents))
	for id, v := range currents {
		if !index(id) || !index(v) || v == float64(0) || id == float64(0) {
			return "", 0, nil, invalid
		}
		current[int(id.(float64))] = int64(v.(float64))
	}
	series := func(axis, field string, max int) ([]int64, map[int][]int64, error) {
		times, err := t.child(axis)
		if err != nil || times == nil || len(times) > max {
			return nil, nil, invalid
		}
		stamps := make([]int64, len(times))
		for i := range stamps {
			v := times[float64(i+1)]
			if !timestamp(v) {
				return nil, nil, invalid
			}
			stamps[i] = int64(v.(float64))
			if i > 0 && stamps[i] <= stamps[i-1] {
				return nil, nil, invalid
			}
		}
		values, err := t.child(field)
		if err != nil || values == nil {
			return nil, nil, invalid
		}
		rows := make(map[int][]int64, len(values))
		for k, v := range values {
			encoded, ok := v.(string)
			if !ok || !index(k) || k == float64(0) {
				return nil, nil, invalid
			}
			fields := strings.Split(encoded, ",")
			if len(fields) != len(times) {
				return nil, nil, invalid
			}
			row := make([]int64, len(times))
			for i, s := range fields {
				n, err := strconv.ParseInt(s, 10, 64)
				if err != nil || n < 0 {
					return nil, nil, invalid
				}
				row[i] = n
			}
			rows[int(k.(float64))] = row
		}
		return stamps, rows, nil
	}
	days, daily, err := series("days", "daily", 90)
	if err != nil {
		return "", 0, nil, err
	}
	hours, hourly, err := series("hours", "hourly", 25)
	if err != nil {
		return "", 0, nil, err
	}
	if !validDays(days) || len(hours) == 0 || hours[len(hours)-1] != ts || len(daily) == 0 || len(hourly) == 0 {
		return "", 0, nil, invalid
	}
	clean := luaData(market, ts, days, hours, daily, hourly, current)
	if !bytes.Equal(b, clean) {
		return "", 0, nil, invalid
	}
	return market, ts, clean, nil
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

// Validate every export before installing it. A matching header and file
// size do not prove the addon updater left the full file intact.
func ensureProjection(c config) error {
	_, backup := syncFiles(c)
	target := filepath.Join(c.addon, "Data.lua")
	current, err := os.ReadFile(target)
	if err != nil && !os.IsNotExist(err) {
		return err
	}
	cached, err := os.ReadFile(backup)
	if err != nil && !os.IsNotExist(err) {
		return err
	}
	if bytes.Equal(current, cached) {
		return nil
	}
	market, stamp, clean, cacheErr := projection(cached)
	if m, ts, b, e := projection(current); e == nil && m == expectedMarket(c) && (market != m || ts > stamp) {
		return atomicWrite(backup, b)
	}
	if len(cached) == 0 {
		return nil
	}
	if cacheErr != nil || market != expectedMarket(c) {
		return errors.New("invalid cached download")
	}
	if err := atomicWrite(target, clean); err != nil {
		return err
	}
	log.Print("Restored downloaded prices after addon update. /reload in WoW.")
	return nil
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
		if m == nil || m[4] != "data" {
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
