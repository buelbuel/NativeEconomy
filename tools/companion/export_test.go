package main

import (
	"bytes"
	"os"
	"path/filepath"
	"testing"
)

func TestCachedExport(t *testing.T) {
	c := config{region: "eu", ruleset: "normal", faction: "horde", addon: t.TempDir(), cacheDir: t.TempDir()}
	_, backup := syncFiles(c)
	target := filepath.Join(c.addon, "Data.lua")
	daily := map[int][]int64{7: {50, 0}}
	hourly := map[int][]int64{7: {75}}
	data := luaData(expectedMarket(c), 200000, []int64{86400, 172800}, []int64{200000}, daily, hourly, map[int]int64{7: 75})
	write := func(path string, b []byte) {
		if err := os.WriteFile(path, b, 0600); err != nil {
			t.Fatal(err)
		}
	}
	write(backup, data)
	if ts, err := ensureProjection(c); err != nil || ts != 200000 {
		t.Fatal("snapshot age changed on restore", ts, err)
	}
	for _, change := range [][2]string{
		{"EU / normal", "US / normal"}, {"updated=200000", "updated=200001"},
		{"50,0", "50"}, {"[7]=75,", "[7]=75,\n[7]=76,"},
		{"[7]=75,", "[7]=7+5,"}, {"},}\n", "},}\nprint(7)\n"},
	} {
		write(target, []byte("ns.data = nil"))
		write(backup, bytes.Replace(data, []byte(change[0]), []byte(change[1]), 1))
		if _, err := ensureProjection(c); err == nil {
			t.Errorf("accepted altered cache %q", change)
		}
		if b, err := os.ReadFile(target); err != nil || string(b) != "ns.data = nil" {
			t.Fatal("overwrote installed file on rejected cache")
		}
	}
}
