package main

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"strconv"
	"strings"
	"testing"
	"time"
)

func put(t *testing.T, path string, b []byte) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, b, 0600); err != nil {
		t.Fatal(err)
	}
}
func read(t *testing.T, path string) []byte {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return data
}
func TestCharactersAndAccount(t *testing.T) {
	base := t.TempDir()
	addon := filepath.Join(base, "Interface", "AddOns", "NativeEconomy")
	account := filepath.Join(base, "WTF", "Account", "123#1")
	prefs := filepath.Join(account, "SavedVariables", "NativeUI.lua")
	put(t, prefs, []byte(`NativeUIDB={["modules"]={["PriceHistory"]={["period"]=4},["Minimap"]={["private"]=true}}}`))
	const old = `NativeUIPriceEconomyDB = {
 ["ui"]={ ["x"]=-1.25,["dashboard"]={["y"]=23,["x"]=12}},
 ["options"]={["wealth"]=true,["crafting"]=false,["tooltip"]=false},
 ["lastScanAttempt"]=975, ["watchPeriod"]=30, ["watchSelection"]="9:0:0:0",
 ["favorites"]={["9:0:0:0"]={["key"]={["itemID"]=9},["token"]="9:0:0:0"}},
 ["localScans"]={["EU"]={["hours"]={
 {["at"]=1,["blocks"]={[1]=",0:15,1:21,"}}, -- [1]
 {["at"]=2,["prices"]={[64]=16}}, -- [2]
 },["days"]={{["at"]=86400,["prices"]={[64]=15}}}}},
 ["markets"]={["EU"]={["history"]={
 {["at"]=1,["gold"]=0,["partial"]=true,["reason"]="a\n\"b\""},
 {["at"]=2,["gold"]=501,["net"]=700,["source"]="AHPrice"}},
 ["bank"]={["items"]={[64]=9},["at"]=100},
 ["auctions"]={["at"]=100,["rows"]={{["id"]=10,["quantity"]=1}}}},
 ["US"]={["history"]={}}},
 ["futureField"]={["AHPrice"]={1,2,3}},
}`
	for _, name := range []string{"Anna", "Bob"} {
		put(t, filepath.Join(account, "Realm", name, "SavedVariables", "NativeUI_PriceHistory.lua"), []byte(strings.Replace(old, "501", map[string]string{"Anna": "501", "Bob": "600"}[name], 1)))
	}
	for run := 0; run < 2; run++ {
		if err := migrateAccounts(addon); err != nil {
			t.Fatal(err)
		}
		for _, name := range []string{"Anna", "Bob"} {
			dir := filepath.Join(account, "Realm", name, "SavedVariables")
			original := read(t, filepath.Join(dir, "NativeUI_PriceHistory.lua"))
			if name == "Anna" && string(original) != old {
				t.Fatal("source changed")
			}
			got, err := parse(read(t, filepath.Join(dir, "NativeEconomy.lua")), "NativeEconomyCharacterDB")
			if err != nil {
				t.Fatal(err)
			}
			want, _ := parse(original, "NativeUIPriceEconomyDB")
			delete(got, "_sourceSHA256")
			if !reflect.DeepEqual(got, want) {
				t.Fatalf("lost or duplicated data: %v", got)
			}
		}
	}
	dest := filepath.Join(filepath.Dir(prefs), "NativeEconomy.lua")
	b := read(t, dest)
	if !bytes.Contains(b, []byte(`["period"]=4`)) || bytes.Contains(b, []byte("Minimap")) {
		t.Fatal("scope")
	}
	put(t, prefs, []byte("NativeUIDB={modules={PriceHistory={period=2}}}"))
	if migrateAccounts(addon) == nil || !bytes.Equal(b, read(t, dest)) {
		t.Fatal("overwriting target")
	}
}
func TestRejectedImports(t *testing.T) {
	for _, s := range []string{`{};print("bad")`, `{x=loadstring("bad")}`, `{x=1,x=2}`, `{markets={m={history={{at="bad"}}}}}`, `{localScans={a={hours={{at=1,blocks={[1]=",64:3,"}},{at=2,prices={}}}}}}`, `{x={`} {
		dir := t.TempDir()
		src := filepath.Join(dir, "legacy.lua")
		put(t, src, []byte("NativeUIPriceEconomyDB="+s))
		if migrateSaved(src, false) == nil {
			t.Fatal(s)
		}
		if _, err := os.Stat(filepath.Join(dir, "NativeEconomy.lua")); !os.IsNotExist(err) {
			t.Fatal(err)
		}
	}
}
func TestCachePrecedenceAndCooldown(t *testing.T) {
	c := config{addon: t.TempDir(), cacheDir: t.TempDir(), region: "eu", ruleset: "normal", faction: "horde"}
	old := t.TempDir()
	attempt, backup := syncFiles(c)
	src := filepath.Join(old, ".nph-sync-eu-normal-horde")
	now := time.Now().Unix()
	export := func(ts int64) []byte {
		return luaData(expectedMarket(c), ts, []int64{86400}, []int64{ts}, map[int][]int64{42: {0}}, map[int][]int64{42: {15}}, map[int]int64{42: 15})
	}
	oldExport := bytes.Replace(export(now), []byte("NativeEconomy"), []byte("NativeUI Price History"), 1)
	put(t, src+".data", oldExport)
	put(t, backup, export(now-10))
	put(t, attempt, []byte("42"))
	put(t, src+".attempt", []byte(strconv.FormatInt(now, 10)))
	for i, dir := range []string{old, c.cacheDir} {
		b, _ := json.Marshal(cache{Version: 1, Region: "eu", House: 1, Snapshots: []snapshot{{TS: now - int64(i), Prices: map[int]int64{1: 5}}}})
		put(t, filepath.Join(dir, ".hourly-eu-1.json"), b)
	}
	for i := 0; i < 2; i++ {
		if err := importCaches(c, old); err != nil {
			t.Fatal(err)
		}
	}
	if !bytes.Equal(read(t, backup), export(now)) || !bytes.Equal(read(t, src+".data"), oldExport) || !bytes.Equal(read(t, attempt), read(t, src+".attempt")) {
		t.Fatal("newer source or cooldown lost")
	}
	hourly, err := readCache(filepath.Join(c.cacheDir, ".hourly-eu-1.json"), "eu", 1)
	if err != nil || len(hourly.Snapshots) != 2 {
		t.Fatal(hourly, err)
	}
	put(t, src+".attempt", []byte("123"))
	put(t, src+".data", export(now-15))
	if err := importCaches(c, old); err != nil || !bytes.Equal(read(t, backup), export(now)) || string(read(t, attempt)) == "123" {
		t.Fatal("newer target lost", err)
	}
	put(t, src+".data", append(oldExport, []byte("print(1)")...))
	if importCaches(c, old) == nil || !bytes.Equal(read(t, backup), export(now)) {
		t.Fatal("executable cache installed")
	}
}
