package main

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestCacheMigrationAndRestore(t *testing.T) {
	c := config{addon: t.TempDir(), cacheDir: t.TempDir(), region: "eu", ruleset: "normal", faction: "horde"}
	data := luaData(expectedMarket(c), time.Now().Unix(), nil, nil, nil, nil, map[int]int64{42: 123})
	target := filepath.Join(c.addon, "Data.lua")
	if err := os.WriteFile(target, data, 0600); err != nil {
		t.Fatal(err)
	}
	if err := prepareCache(&c); err != nil {
		t.Fatal(err)
	}
	_, backup := syncFiles(c)
	if got, err := os.ReadFile(backup); err != nil || string(got) != string(data) {
		t.Fatal("migration failed", err)
	}
	if err := os.WriteFile(target, []byte("empty stub"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := ensureProjection(c); err != nil {
		t.Fatal(err)
	}
	if got, err := os.ReadFile(target); err != nil || string(got) != string(data) {
		t.Fatal("restore failed", err)
	}
	if err := os.Remove(target); err != nil {
		t.Fatal(err)
	}
	if err := ensureProjection(c); err != nil {
		t.Fatal(err)
	}
	if got, err := os.ReadFile(target); err != nil || string(got) != string(data) {
		t.Fatal("missing projection restore failed", err)
	}
}
func TestRejectForeignMarket(t *testing.T) {
	c := config{addon: t.TempDir(), cacheDir: t.TempDir(), region: "eu", ruleset: "normal", faction: "horde"}
	data := luaData("US / normal / alliance", time.Now().Unix(), nil, nil, nil, nil, map[int]int64{9: 10})
	if err := os.WriteFile(filepath.Join(c.addon, "Data.lua"), data, 0600); err != nil {
		t.Fatal(err)
	}
	if err := prepareCache(&c); err != nil {
		t.Fatal(err)
	}
	_, backup := syncFiles(c)
	if _, err := os.Stat(backup); !os.IsNotExist(err) {
		t.Fatal("foreign market imported", err)
	}
}
