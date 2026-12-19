// NativeEconomy companion. Standard library only.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"os"
	"os/signal"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"time"
)

const api = "https://umbralmarket.com/api/forever/v1"
const source = "https://umbralmarket.com/forever"
const limit = 64 << 20

type houseSet struct {
	Set     string
	Label   string
	Ruleset string
	Houses  map[string]int
}
type housesResponse struct {
	Region string
	Sets   []houseSet
}
type historyResponse struct {
	Region string
	House  int
	TS     int64
	Days   []int64
	Fields []string
	Items  map[string][][]json.RawMessage
}
type itemsResponse struct {
	Region string
	House  int
	TS     int64
	Fields []string
	Rows   [][]json.RawMessage
}
type snapshot struct {
	TS     int64
	Prices map[int]int64
}
type cache struct {
	Version   int
	Region    string
	House     int
	Snapshots []snapshot
}
type config struct {
	addon, region, ruleset, faction, cacheDir string
	watch                                     bool
}

var client = &http.Client{Timeout: 90 * time.Second}

func get(ctx context.Context, endpoint string, query url.Values, dst any) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, api+endpoint+"?"+query.Encode(), nil)
	if err != nil {
		return err
	}
	req.Header.Set("User-Agent", "NativeEconomy-Companion/0.1.0-alpha.4")
	req.Header.Set("Accept", "application/json")
	res, err := client.Do(req)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		err := fmt.Errorf("%s: HTTP %d", endpoint, res.StatusCode)
		if value := res.Header.Get("Retry-After"); value != "" {
			until, _ := http.ParseTime(value)
			if seconds, e := strconv.ParseUint(value, 10, 32); e == nil {
				until = time.Now().Add(time.Duration(seconds) * time.Second)
			}
			if !until.IsZero() {
				return &retryError{err, until}
			}
		}
		return err
	}
	r := &io.LimitedReader{R: res.Body, N: limit + 1}
	d := json.NewDecoder(r)
	if err := d.Decode(dst); err != nil {
		return fmt.Errorf("%s: %w", endpoint, err)
	}
	var extra any
	if err := d.Decode(&extra); err != io.EOF {
		return fmt.Errorf("%s: invalid trailing JSON", endpoint)
	}
	if r.N <= 0 {
		return fmt.Errorf("%s: response exceeds limit", endpoint)
	}
	return nil
}

func column(fields []string, name string) (int, error) {
	for i, f := range fields {
		if f == name {
			return i, nil
		}
	}
	return 0, fmt.Errorf("missing column %q", name)
}

func currentPrices(r itemsResponse) (map[int]int64, error) {
	idCol, err := column(r.Fields, "id")
	if err != nil {
		return nil, err
	}
	variantCol, err := column(r.Fields, "bkey")
	if err != nil {
		return nil, err
	}
	priceCol, err := column(r.Fields, "minp")
	if err != nil {
		return nil, err
	}
	prices := make(map[int]int64)
	for _, row := range r.Rows {
		if len(row) <= idCol || len(row) <= variantCol || len(row) <= priceCol {
			return nil, errors.New("short current-price row")
		}
		var id int
		var variant string
		var price int64
		if err := json.Unmarshal(row[idCol], &id); err != nil {
			return nil, err
		}
		if err := json.Unmarshal(row[variantCol], &variant); err != nil {
			return nil, err
		}
		if variant != "" {
			continue
		}
		if err := json.Unmarshal(row[priceCol], &price); err != nil {
			return nil, err
		}
		if id > 0 && price > 0 {
			if p, ok := prices[id]; !ok || price < p {
				prices[id] = price
			}
		}
	}
	return prices, nil
}

func validDays(days []int64) bool {
	if len(days) == 0 || len(days) > 90 {
		return false
	}
	for i, t := range days {
		if t <= 0 || t%86400 != 0 || (i > 0 && t <= days[i-1]) {
			return false
		}
	}
	return true
}

func dailyPrices(r historyResponse) (map[int][]int64, error) {
	if !validDays(r.Days) {
		return nil, errors.New("invalid daily timestamps")
	}
	priceCol, err := column(r.Fields, "minp")
	if err != nil {
		return nil, err
	}
	out := make(map[int][]int64, len(r.Items))
	for key, rows := range r.Items {
		id, err := strconv.Atoi(key)
		if err != nil || id <= 0 {
			return nil, fmt.Errorf("invalid item id %q", key)
		}
		if len(rows) != len(r.Days) {
			return nil, fmt.Errorf("item %d: daily length mismatch", id)
		}
		values := make([]int64, len(rows))
		for i, row := range rows {
			if row == nil {
				continue
			}
			if len(row) <= priceCol {
				return nil, fmt.Errorf("item %d: short daily row", id)
			}
			var price int64
			if err := json.Unmarshal(row[priceCol], &price); err != nil {
				return nil, fmt.Errorf("item %d: invalid daily price: %w", id, err)
			}
			if price > 0 {
				values[i] = price
			}
		}
		out[id] = values
	}
	return out, nil
}

func readCache(path, region string, house int) (cache, error) {
	c := cache{Version: 1, Region: region, House: house}
	b, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return c, nil
	}
	if err != nil {
		return c, err
	}
	if err = json.Unmarshal(b, &c); err != nil {
		return c, err
	}
	if c.Version != 1 || c.Region != region || c.House != house {
		return c, errors.New("cache market/schema mismatch")
	}
	return c, nil
}

func addSnapshot(c *cache, s snapshot) {
	byTime := map[int64]snapshot{}
	for _, old := range c.Snapshots {
		if old.TS >= s.TS-86400 && old.TS <= s.TS {
			byTime[old.TS] = old
		}
	}
	byTime[s.TS] = s
	c.Snapshots = c.Snapshots[:0]
	for _, v := range byTime {
		c.Snapshots = append(c.Snapshots, v)
	}
	sort.Slice(c.Snapshots, func(i, j int) bool { return c.Snapshots[i].TS < c.Snapshots[j].TS })
	if len(c.Snapshots) > 25 {
		c.Snapshots = c.Snapshots[len(c.Snapshots)-25:]
	}
}

func hourlyPrices(c cache) ([]int64, map[int][]int64) {
	stamps := make([]int64, len(c.Snapshots))
	values := map[int][]int64{}
	for i, s := range c.Snapshots {
		stamps[i] = s.TS
		for id, p := range s.Prices {
			if p <= 0 {
				continue
			}
			series := values[id]
			if series == nil {
				series = make([]int64, len(stamps))
				values[id] = series
			}
			series[i] = p
		}
	}
	return stamps, values
}

func numbers(v []int64) string {
	var b strings.Builder
	for i, n := range v {
		if i > 0 {
			b.WriteByte(',')
		}
		b.WriteString(strconv.FormatInt(n, 10))
	}
	return b.String()
}

func keys[V any](m map[int]V) []int {
	ids := make([]int, 0, len(m))
	for id := range m {
		ids = append(ids, id)
	}
	sort.Ints(ids)
	return ids
}

func writeSeries(w io.Writer, name string, series map[int][]int64) {
	fmt.Fprintf(w, "%s={\n", name)
	for _, id := range keys(series) {
		fmt.Fprintf(w, "[%d]=%q,\n", id, numbers(series[id]))
	}
	fmt.Fprintln(w, "},")
}

// Only constant strings and validated integers are emitted as Lua source.
func luaData(market string, updated int64, days, hours []int64, daily, hourly map[int][]int64, current map[int]int64) []byte {
	var b strings.Builder
	fmt.Fprintln(&b, "-- Generated by NativeEconomy. Do not edit or commit.")
	fmt.Fprintln(&b, "-- Data by Umbral Market: "+source)
	fmt.Fprintln(&b, "local _, ns = ...")
	fmt.Fprintf(&b, "ns.data={version=1,market=%q,updated=%d,days={%s},hours={%s},\n", market, updated, numbers(days), numbers(hours))
	writeSeries(&b, "daily", daily)
	writeSeries(&b, "hourly", hourly)
	fmt.Fprintln(&b, "current={")
	for _, id := range keys(current) {
		fmt.Fprintf(&b, "[%d]=%d,\n", id, current[id])
	}
	fmt.Fprintln(&b, "},}")
	return []byte(b.String())
}

func atomicWrite(path string, data []byte) error {
	f, err := os.CreateTemp(filepath.Dir(path), ".ne-*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	if _, err = f.Write(data); err != nil {
		f.Close()
		return err
	}
	if err = f.Sync(); err != nil {
		f.Close()
		return err
	}
	if err = f.Close(); err != nil {
		return err
	}
	return os.Rename(f.Name(), path)
}

func syncPrices(ctx context.Context, c config) error {
	var houses housesResponse
	if err := get(ctx, "/houses", url.Values{"region": {c.region}}, &houses); err != nil {
		return err
	}
	if houses.Region != c.region {
		return errors.New("wrong region in house list")
	}
	var selected houseSet
	for _, s := range houses.Sets {
		if s.Ruleset == c.ruleset {
			selected = s
			break
		}
	}
	house := selected.Houses[c.faction]
	if selected.Set == "" || house <= 0 {
		return errors.New("no auction house for selected region/ruleset/faction")
	}
	var history historyResponse
	if err := get(ctx, "/history", url.Values{"region": {c.region}, "house": {strconv.Itoa(house)}}, &history); err != nil {
		return err
	}
	if history.Region != c.region || history.House != house {
		return errors.New("wrong history market")
	}
	if len(history.Items) == 0 {
		return errors.New("empty daily history; preserving previous data")
	}
	daily, err := dailyPrices(history)
	if err != nil {
		return err
	}
	var items itemsResponse
	if err := get(ctx, "/items", url.Values{"region": {c.region}, "set": {selected.Set}, "faction": {c.faction}}, &items); err != nil {
		return err
	}
	if items.Region != c.region || items.House != house || items.TS <= 0 || items.TS > time.Now().Unix() {
		return errors.New("invalid current-price market or timestamp")
	}
	current, err := currentPrices(items)
	if err != nil {
		return err
	}
	if len(current) == 0 {
		return errors.New("empty current prices; preserving previous data")
	}
	cachePath := filepath.Join(cacheRoot(c), fmt.Sprintf(".hourly-%s-%d.json", c.region, house))
	cached, err := readCache(cachePath, c.region, house)
	if err != nil {
		return err
	}
	if n := len(cached.Snapshots); n > 0 && cached.Snapshots[n-1].TS > items.TS {
		return errors.New("provider snapshot moved backwards; preserving previous data")
	}
	addSnapshot(&cached, snapshot{TS: items.TS, Prices: current})
	hours, hourly := hourlyPrices(cached)
	// Use our validated config values, not remote labels, in generated Lua.
	market := expectedMarket(c)
	blob, err := json.Marshal(cached)
	if err != nil {
		return err
	}
	if err = atomicWrite(cachePath, blob); err != nil {
		return err
	}
	data := luaData(market, items.TS, history.Days, hours, daily, hourly, current)
	_, backup := syncFiles(c)
	if err = atomicWrite(backup, data); err != nil {
		return err
	}
	if err = atomicWrite(filepath.Join(c.addon, "Data.lua"), data); err != nil {
		return err
	}
	log.Printf("%s downloaded at %s. %d daily items, %d hourly snapshots.", market, time.Now().Format(time.DateTime), len(daily), len(hours))
	logSnapshot(items.TS)
	return nil
}

// Set to "migrate" only for the separately shipped offline executable.
var mode string

func run() error {
	var c config
	migrate := flag.Bool("migrate", mode == "migrate", "offline import with WoW closed")
	flag.StringVar(&c.addon, "addon", "", "path to installed NativeEconomy folder")
	flag.StringVar(&c.region, "region", "eu", "eu or us")
	flag.StringVar(&c.ruleset, "ruleset", "normal", "normal, pvp, rp, rppvp")
	flag.StringVar(&c.faction, "faction", "horde", "horde, alliance, neutral")
	flag.BoolVar(&c.watch, "watch", len(os.Args) == 1, "sync once an hour until stopped")
	flag.Parse()
	if c.addon == "" {
		var err error
		c.addon, err = findAddon()
		if err != nil {
			return err
		}
	}
	log.Printf("Addon: %s", c.addon)
	if c.region != "eu" && c.region != "us" {
		return errors.New("invalid region")
	}
	switch c.ruleset {
	case "normal", "pvp", "rp", "rppvp":
	default:
		return errors.New("invalid ruleset")
	}
	switch c.faction {
	case "horde", "alliance", "neutral":
	default:
		return errors.New("invalid faction")
	}
	if _, err := os.Stat(filepath.Join(c.addon, "NativeEconomy.toc")); err != nil {
		return fmt.Errorf("not the installed NativeEconomy folder: %w", err)
	}
	if *migrate && len(os.Args) == 1 {
		fmt.Println("NativeEconomy offline import. Close WoW and both companions. Back up WTF first.")
		fmt.Print("Type IMPORT and press Enter to continue: ")
		var answer string
		if _, err := fmt.Scanln(&answer); err != nil || answer != "IMPORT" {
			return errors.New("import cancelled")
		}
	}
	if *migrate {
		if err := migrateAccounts(c.addon); err != nil {
			return err
		}
	}
	if err := prepareCache(&c); err != nil {
		return err
	}
	explicit := false
	flag.Visit(func(f *flag.Flag) {
		switch f.Name {
		case "region", "ruleset", "faction":
			explicit = true
		}
	})
	if !explicit {
		if err := useCachedMarket(&c); err != nil {
			return err
		}
	}
	log.Print("Market: ", expectedMarket(c))
	if err := ensureProjection(c); err != nil {
		return err
	}
	if *migrate {
		log.Print("Offline import complete. No downloads requested. Check /ne status on each character.")
		return nil
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	return watchPrices(ctx, c)
}
func main() {
	if err := run(); err != nil {
		log.Print(err)
		if len(os.Args) == 1 {
			fmt.Print("Press Enter to close. ")
			fmt.Scanln()
		}
		os.Exit(1)
	}
	if mode == "migrate" && len(os.Args) == 1 {
		fmt.Print("Press Enter to close. ")
		fmt.Scanln()
	}
}
