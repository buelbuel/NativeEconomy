package main

import (
	"context"
	"os"
	"path/filepath"
	"strconv"
	"testing"
	"time"
)

func TestNextAllowed(t *testing.T) {
	now := time.Unix(10000, 0)
	if got := nextAllowed(now, 0); !got.Equal(now) {
		t.Fatal(got)
	}
	if got := nextAllowed(now, now.Add(-15*time.Minute).Unix()); !got.Equal(now.Add(45 * time.Minute)) {
		t.Fatal(got)
	}
	if got := nextAllowed(now, now.Add(-time.Hour).Unix()); !got.Equal(now) {
		t.Fatal(got)
	}
}

func TestRefreshRestoresCacheWithoutNetwork(t *testing.T) {
	c := config{addon: t.TempDir(), region: "eu", ruleset: "normal", faction: "horde"}
	attempt, backup := syncFiles(c)
	now := time.Now()
	if err := os.WriteFile(attempt, []byte(strconv.FormatInt(now.Unix(), 10)), 0600); err != nil {
		t.Fatal(err)
	}
	data := luaData("EU / normal / horde", now.Unix(), nil, nil, nil, nil, map[int]int64{42: 123})
	if err := os.WriteFile(backup, data, 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(c.addon, "Data.lua"), []byte("empty stub"), 0600); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	next, err := refresh(ctx, c)
	if err != nil || next.Before(now.Add(59*time.Minute)) {
		t.Fatalf("%v %v", next, err)
	}
	got, err := os.ReadFile(filepath.Join(c.addon, "Data.lua"))
	if err != nil || string(got) != string(data) {
		t.Fatalf("%s %v", got, err)
	}
}
