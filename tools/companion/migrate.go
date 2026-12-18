package main

import (
	"bytes"
	"crypto/sha256"
	"errors"
	"fmt"
	"log"
	"math"
	"os"
	"path/filepath"
	"reflect"
	"strconv"
	"strings"
)

func number(v any) bool { n, ok := v.(float64); return ok && n >= 0 }
func index(v any) bool  { n, ok := v.(float64); return ok && n >= 0 && n == math.Trunc(n) }
func (t table) child(k string) (table, error) {
	if t[k] == nil {
		return nil, nil
	}
	v, ok := t[k].(table)
	if !ok {
		return nil, fmt.Errorf("%s must be a table", k)
	}
	return v, nil
}
func (t table) list(k string) (table, error) {
	v, err := t.child(k)
	if err != nil {
		return nil, err
	}
	if v == nil {
		v = table{}
		t[k] = v
	}
	for i := 1; i <= len(v); i++ {
		if _, ok := v[float64(i)].(table); !ok {
			return nil, fmt.Errorf("invalid %s row %d", k, i)
		}
	}
	return v, nil
}
func validItems(t table) bool {
	for id, v := range t {
		if !index(id) || !number(v) {
			return false
		}
	}
	return true
}
func validBlock(s string) bool {
	if len(s) < 5 || s[0] != ',' || s[len(s)-1] != ',' {
		return false
	}
	var seen [64]bool
	for _, entry := range strings.Split(s[1:len(s)-1], ",") {
		a, b, ok := strings.Cut(entry, ":")
		id, e := strconv.Atoi(a)
		p, err := strconv.ParseUint(b, 10, 64)
		if !ok || e != nil || err != nil || id < 0 || id >= 64 || seen[id] || p == 0 {
			return false
		}
		seen[id] = true
	}
	return true
}
func validateScans(scan table) error {
	for _, k := range []string{"hours", "days"} {
		rows, err := scan.list(k)
		if err != nil {
			return err
		}
		var last float64
		for i := 1; i <= len(rows); i++ {
			r := rows[float64(i)].(table)
			at, ok := r["at"].(float64)
			if !ok || at <= last {
				return fmt.Errorf("%s row %d has an invalid timestamp", k, i)
			}
			last = at
			prices, err := r.child("prices")
			if err != nil {
				return err
			}
			blocks, err := r.child("blocks")
			if err != nil {
				return err
			}
			if (prices == nil) == (blocks == nil) || !validItems(prices) {
				return fmt.Errorf("invalid %s snapshot %d", k, i)
			}
			if i == len(rows) && prices == nil {
				return fmt.Errorf("missing active %s price index", k)
			}
			for id, v := range blocks {
				s, ok := v.(string)
				if !index(id) || !ok || !validBlock(s) {
					return fmt.Errorf("invalid %s archive block %v", k, id)
				}
			}
		}
	}
	return nil
}

func validateCharacter(root table) error {
	for _, k := range []string{"ui", "options", "favorites", "markets", "localScans"} {
		if _, err := root.child(k); err != nil {
			return err
		}
	}
	for _, k := range []string{"lastScanAttempt", "watchPeriod"} {
		if v := root[k]; v != nil && !number(v) {
			return fmt.Errorf("invalid %s", k)
		}
	}
	scans, _ := root.child("localScans")
	for name, v := range scans {
		m, ok := v.(table)
		if !ok {
			return fmt.Errorf("invalid scan market %v", name)
		}
		if err := validateScans(m); err != nil {
			return fmt.Errorf("%v: %w", name, err)
		}
	}
	markets, _ := root.child("markets")
	for name, v := range markets {
		m, ok := v.(table)
		if !ok {
			return fmt.Errorf("invalid wealth market %v", name)
		}
		history, err := m.list("history")
		if err != nil {
			return err
		}
		var last float64
		for i := 1; i <= len(history); i++ {
			r := history[float64(i)].(table)
			at, ok := r["at"].(float64)
			if !ok || at < last || (r["gold"] != nil && !number(r["gold"])) || (r["net"] != nil && !number(r["net"])) {
				return fmt.Errorf("%v: invalid wealth row %d", name, i)
			}
			last = at
		}
		bank, err := m.child("bank")
		if err != nil {
			return err
		}
		if bank != nil {
			items, err := bank.child("items")
			if err != nil || !validItems(items) || !number(bank["at"]) {
				return fmt.Errorf("%v: invalid bank", name)
			}
		}
		ah, err := m.child("auctions")
		if err != nil {
			return err
		}
		if ah != nil {
			rows, err := ah.list("rows")
			if err != nil || !number(ah["at"]) {
				return fmt.Errorf("%v: invalid owned auctions", name)
			}
			for _, v := range rows {
				r := v.(table)
				if !index(r["id"]) || !number(r["quantity"]) || (r["expires"] != nil && !number(r["expires"])) {
					return errors.New("invalid auction row")
				}
			}
		}
	}
	favorites, _ := root.child("favorites")
	for token, v := range favorites {
		r, ok := v.(table)
		if !ok {
			return errors.New("invalid favorite")
		}
		key, err := r.child("key")
		if err != nil || !index(key["itemID"]) || r["token"] != token {
			return fmt.Errorf("invalid favorite %v", token)
		}
	}
	return nil
}

// Install with no-replace semantics. Detect even a concurrent file creation.
// WoW and the old companion must be closed before running this tool.
func createOnly(path string, b []byte) error {
	f, err := os.CreateTemp(filepath.Dir(path), ".ne-import-*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	if _, err = f.Write(b); err == nil {
		err = f.Sync()
	}
	if e := f.Close(); err == nil {
		err = e
	}
	if err != nil {
		return err
	}
	check, err := os.ReadFile(f.Name())
	if err != nil || !bytes.Equal(b, check) {
		return errors.New("staged data verification failed")
	}
	return os.Link(f.Name(), path)
}
func migrateSaved(path string, account bool) error {
	old, name := "NativeUIPriceEconomyDB", "NativeEconomyCharacterDB"
	if account {
		old, name = "NativeUIDB", "NativeEconomyDB"
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	root, err := parse(data, old)
	if err != nil {
		return err
	}
	if account {
		modules, err := root.child("modules")
		if err != nil {
			return err
		}
		root, err = modules.child("PriceHistory")
		if err != nil {
			return err
		}
		if root == nil {
			log.Print("No account Economy preferences in ", path)
			return nil
		}
		if p := root["period"]; p != nil && (!index(p) || p.(float64) < 1 || p.(float64) > 4) {
			return errors.New("invalid default period")
		}
	} else if err := validateCharacter(root); err != nil {
		return err
	}
	dest := filepath.Join(filepath.Dir(path), "NativeEconomy.lua")
	fingerprint := fmt.Sprintf("%x", sha256.Sum256(data))
	if got, err := os.ReadFile(dest); err == nil {
		existing, err := parse(got, name)
		if err != nil {
			return fmt.Errorf("cannot validate existing %s: %w", dest, err)
		}
		if existing["_sourceSHA256"] == fingerprint || reflect.DeepEqual(root, existing) {
			log.Print("Already imported: ", dest)
			return nil
		}
		return fmt.Errorf("conflict: %s already exists. Both files kept. Back up both before resolving", dest)
	} else if !os.IsNotExist(err) {
		return err
	}
	if root["_sourceSHA256"] != nil {
		return errors.New("reserved import key already present")
	}
	root["_sourceSHA256"] = fingerprint
	var out bytes.Buffer
	out.WriteString(name + " = ")
	writeValue(&out, root)
	out.WriteByte('\n')
	copy, err := parse(out.Bytes(), name)
	if err != nil || !reflect.DeepEqual(copy, root) {
		return errors.New("round-trip validation failed")
	}
	if err := createOnly(dest, out.Bytes()); err != nil {
		return err
	}
	log.Print("Verified and imported: ", dest)
	return nil
}

func migrateAccounts(addon string) error {
	base := filepath.Join(addon, "..", "..", "..", "WTF", "Account")
	if _, err := os.Stat(base); os.IsNotExist(err) {
		log.Print("No WTF/Account directory in this installation. Check the selected game folder.")
		return nil
	} else if err != nil {
		return err
	}
	count := 0
	var failures []error
	err := filepath.WalkDir(base, func(path string, d os.DirEntry, e error) error {
		if e != nil {
			return e
		}
		if d.IsDir() || d.Type()&os.ModeSymlink != 0 {
			return nil
		}
		rel, err := filepath.Rel(base, path)
		if err != nil {
			return err
		}
		parts := strings.Split(rel, string(filepath.Separator))
		if (len(parts) != 3 && len(parts) != 5) || parts[len(parts)-2] != "SavedVariables" {
			return nil
		}
		account := len(parts) == 3
		file := "NativeUI_PriceHistory.lua"
		if account {
			file = "NativeUI.lua"
		}
		if d.Name() == file+".bak" {
			if _, err := os.Stat(strings.TrimSuffix(path, ".bak")); os.IsNotExist(err) {
				failures = append(failures, fmt.Errorf("only backup present: %s. Restore a verified copy of the original file and retry", path))
			}
		}
		if d.Name() != file {
			return nil
		}
		count++
		if err := migrateSaved(path, account); err != nil {
			failures = append(failures, fmt.Errorf("%s: %w", path, err))
		}
		return nil
	})
	if err != nil {
		failures = append(failures, err)
	}
	log.Printf("Checked %d source files. Original SavedVariables remain untouched.", count)
	return errors.Join(failures...)
}
