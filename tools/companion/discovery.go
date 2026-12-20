package main

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
)

func resolve(p string) string {
	const addon = "NativeEconomy"
	valid := func(p string) bool {
		info, err := os.Stat(filepath.Join(p, "NativeEconomy.toc"))
		return err == nil && !info.IsDir()
	}
	if p == "" {
		return ""
	}
	for _, candidate := range []string{p, filepath.Join(p, addon),
		filepath.Join(p, "Interface", "AddOns", addon),
		filepath.Join(p, "_forever_", "Interface", "AddOns", addon)} {
		if valid(candidate) {
			abs, err := filepath.Abs(candidate)
			if err == nil {
				return abs
			}
		}
	}
	return ""
}

// Probe only known installation paths.
func findAddon(ctx context.Context) string {
	if exe, err := os.Executable(); err == nil {
		if p := resolve(filepath.Dir(exe)); p != "" {
			return p
		}
	}
	if cwd, err := os.Getwd(); err == nil {
		if p := resolve(cwd); p != "" {
			return p
		}
	}
	var roots []string
	for _, key := range []string{"ProgramFiles(x86)", "ProgramFiles"} {
		if base := os.Getenv(key); base != "" {
			roots = append(roots, filepath.Join(base, "World of Warcraft"))
		}
	}
	for drive := 'C'; drive <= 'Z'; drive++ {
		for _, base := range []string{"World of Warcraft", "Games\\World of Warcraft", "Program Files (x86)\\World of Warcraft", "Program Files\\World of Warcraft"} {
			roots = append(roots, fmt.Sprintf("%c:\\%s", drive, base))
		}
	}
	for _, root := range roots {
		if ctx.Err() != nil {
			return ""
		}
		if p := resolve(root); p != "" {
			return p
		}
	}
	return ""
}
