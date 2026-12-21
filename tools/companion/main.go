// NativeEconomy companion. Standard library only.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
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
	explicit                                  bool
}

var client = &http.Client{Timeout: 90 * time.Second}

func get(ctx context.Context, endpoint string, query url.Values, dst any) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, api+endpoint+"?"+query.Encode(), nil)
	if err != nil {
		return err
	}
	req.Header.Set("User-Agent", "NativeEconomy-Companion/1.3.0")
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
	if len(days) == 0 || len(days) > 90 || days[len(days)-1] > time.Now().Unix() {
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
	var c cache
	b, err := readLocal(path)
	if errors.Is(err, os.ErrNotExist) {
		return cache{Version: 1, Region: region, House: house}, nil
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
	if len(c.Snapshots) > 25 {
		return c, errors.New("oversized hourly cache")
	}
	for i, sample := range c.Snapshots {
		if sample.TS <= 0 || sample.TS > time.Now().Unix() || (i > 0 && sample.TS <= c.Snapshots[i-1].TS) || len(sample.Prices) == 0 {
			return c, errors.New("invalid hourly snapshot")
		}
		for id, price := range sample.Prices {
			if id <= 0 || price <= 0 {
				return c, errors.New("invalid cached price")
			}
		}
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
	b.WriteString(preamble)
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

func syncPrices(ctx context.Context, c config, latest int64, report *syncReport) error {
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
	var hours []int64
	var hourly map[int][]int64
	var prices map[int]int64
	var stamp int64
	// Daily history remains usable if the independent items request fails.
	quoteErr := func() error {
		var items itemsResponse
		var err error
		if err = get(ctx, "/items", url.Values{"region": {c.region}, "set": {selected.Set}, "faction": {c.faction}}, &items); err != nil {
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
		cachePath := filepath.Join(c.cacheDir, fmt.Sprintf(".hourly-%s-%d.json", c.region, house))
		cached, cacheErr := readCache(cachePath, c.region, house)
		if cacheErr != nil {
			cached = cache{Version: 1, Region: c.region, House: house}
		}
		if n := len(cached.Snapshots); n > 0 && cached.Snapshots[n-1].TS > items.TS {
			return errors.New("provider snapshot moved backwards; preserving previous data")
		}
		if latest > items.TS {
			return errors.New("provider snapshot older than cached export")
		}
		addSnapshot(&cached, snapshot{TS: items.TS, Prices: current})
		hours, hourly = hourlyPrices(cached)
		stamp = items.TS
		prices = current
		blob, err := json.Marshal(cached)
		if err != nil || len(blob) > limit {
			return errors.New("hourly cache unavailable")
		}
		if err = atomicWrite(cachePath, blob); err != nil {
			return err
		}
		if cacheErr != nil {
			return errors.New("invalid hourly cache rebuilt from latest snapshot")
		}
		return nil
	}()
	_, backup := syncFiles(c)
	market := expectedMarket(c)
	data := luaData(market, stamp, history.Days, hours, daily, hourly, prices)
	if quoteErr != nil && stamp == 0 && latest > 0 {
		// Keep only a fully validated, same-market intraday section.
		prior, e := readLocal(backup)
		if e != nil {
			return e
		}
		m, ts, clean, e := projection(prior)
		if e != nil || m != market || ts != latest {
			return invalidDownload
		}
		stamp = ts
		header, body, _ := strings.Cut(string(clean[len(preamble):]), "\n")
		_, tail, _ := strings.Cut(body, "\nhourly={")
		var merged strings.Builder
		merged.WriteString(preamble)
		fmt.Fprintf(&merged, "ns.data={version=1,market=%q,updated=%d,days={%s},hours={%s},\n", market, stamp, numbers(history.Days), exportHeader.FindStringSubmatch(header)[4])
		writeSeries(&merged, "daily", daily)
		merged.WriteString("hourly={")
		merged.WriteString(tail)
		data = []byte(merged.String())
	}
	if len(data) > limit {
		return errors.New("generated data exceeds cache size limit")
	}
	if err = atomicWrite(backup, data); err != nil {
		return err
	}
	if err = atomicWrite(filepath.Join(c.addon, "Data.lua"), data); err != nil {
		return err
	}
	report.last = time.Now()
	report.snapshot = stamp
	report.count = len(daily)
	if quoteErr != nil {
		return fmt.Errorf("Daily history saved. %w", quoteErr)
	}
	return nil
}

func configure(c *config) error {
	flags := flag.NewFlagSet("NativeEconomy", flag.ContinueOnError)
	flags.SetOutput(io.Discard)
	flags.StringVar(&c.addon, "addon", "", "installed NativeEconomy folder")
	flags.StringVar(&c.region, "region", "eu", "eu or us")
	flags.StringVar(&c.ruleset, "ruleset", "normal", "normal, pvp, rp, rppvp")
	flags.StringVar(&c.faction, "faction", "horde", "horde, alliance, neutral")
	if err := flags.Parse(os.Args[1:]); err != nil {
		return err
	}
	flags.Visit(func(f *flag.Flag) {
		if f.Name != "addon" {
			c.explicit = true
		}
	})
	if !marketName.MatchString(expectedMarket(*c)) {
		return errors.New("invalid region, ruleset or faction")
	}
	c.region = strings.ToLower(c.region)
	return prepareCache(c)
}
