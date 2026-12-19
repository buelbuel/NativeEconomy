//go:build ignore

// Standalone cleanup only. Build with: go build -o NativeEconomy-Alpha9.exe alpha9_offline.go literals.go
package main

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"strings"
)

func clean(path string) error {
	if !strings.EqualFold(filepath.Base(path), "NativeEconomy.lua") {
		return errors.New("select an account or character NativeEconomy.lua file")
	}
	info, err := os.Lstat(path)
	if err != nil {
		return err
	}
	if !info.Mode().IsRegular() {
		return errors.New("expected a regular file")
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	name := "NativeEconomyCharacterDB"
	root, err := parse(raw, name)
	if err != nil {
		name = "NativeEconomyDB"
		root, err = parse(raw, name)
		if err != nil {
			return errors.New("unrecognized SavedVariables, file left unchanged")
		}
	}
	changed := false
	drop := func(t table, keys ...string) {
		for _, k := range keys {
			if _, ok := t[k]; ok {
				delete(t, k)
				changed = true
			}
		}
	}
	drop(root, "_sourceSHA256")
	if name == "NativeEconomyCharacterDB" {
		if ui, ok := root["ui"].(table); ok {
			drop(ui, "x", "y")
		}
		if markets, ok := root["markets"].(table); ok {
			for _, v := range markets {
				m, ok := v.(table)
				if !ok {
					return errors.New("invalid market data")
				}
				// Leave history, transactions, local scans and current holdings intact.
				drop(m, "auctions", "bank", "mail", "returning", "awaitingSale", "bankIncomplete", "ahIncomplete", "mailIncomplete")
			}
		}
	}
	if !changed {
		fmt.Println("No obsolete fields found. Original unchanged.")
		return nil
	}
	var out bytes.Buffer
	out.WriteString(name + " = ")
	writeValue(&out, root)
	out.WriteByte('\n')
	check, err := parse(out.Bytes(), name)
	if err != nil || !reflect.DeepEqual(root, check) {
		return errors.New("output verification failed")
	}

	backup := path + ".pre-alpha9.bak"
	b, err := os.OpenFile(backup, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if err != nil {
		return fmt.Errorf("cannot create backup: %w", err)
	}
	if _, err = b.Write(raw); err == nil {
		err = b.Sync()
	}
	if closeErr := b.Close(); err == nil {
		err = closeErr
	}
	if err != nil {
		return err
	}
	saved, err := os.ReadFile(backup)
	if err != nil || !bytes.Equal(saved, raw) {
		return errors.New("backup verification failed")
	}
	fmt.Println("Verified backup", backup)
	f, err := os.CreateTemp(filepath.Dir(path), ".ne-alpha9-*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	if _, err = f.Write(out.Bytes()); err == nil {
		err = f.Sync()
	}
	if closeErr := f.Close(); err == nil {
		err = closeErr
	}
	if err != nil {
		return err
	}
	current, err := os.ReadFile(path)
	if err != nil || !bytes.Equal(current, raw) {
		return errors.New("source changed, refusing to replace it")
	}
	if err = os.Rename(f.Name(), path); err != nil {
		return err
	}
	fmt.Println("Cleaned", path)
	return nil
}

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "Close WoW and drag your SavedVariables/NativeEconomy.lua files onto this utility.")
		os.Exit(2)
	}
	for _, path := range os.Args[1:] {
		if err := clean(path); err != nil {
			fmt.Fprintln(os.Stderr, path, err)
			os.Exit(1)
		}
	}
}
