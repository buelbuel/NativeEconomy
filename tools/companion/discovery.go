package main

import (
	"bufio"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"
)

// Probe only known installation paths. No recursive disk search.
func findAddon() (string, error) {
	const addon = "NativeEconomy"
	valid := func(p string) bool {
		info, err := os.Stat(filepath.Join(p, "NativeEconomy.toc"))
		return err == nil && !info.IsDir()
	}
	resolve := func(p string) string {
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
	if exe, err := os.Executable(); err == nil {
		if p := resolve(filepath.Dir(exe)); p != "" {
			return p, nil
		}
	}
	if cwd, err := os.Getwd(); err == nil {
		if p := resolve(cwd); p != "" {
			return p, nil
		}
	}
	roots := []string{"/Applications/World of Warcraft"}
	if runtime.GOOS == "windows" {
		roots = nil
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
	}
	for _, root := range roots {
		if p := resolve(root); p != "" {
			return p, nil
		}
	}
	fmt.Println("NativeEconomy was not found automatically.")
	fmt.Println("Install the addon first, then paste its folder path (or drag the folder here).")
	reader := bufio.NewReader(os.Stdin)
	for {
		fmt.Print("Addon folder: ")
		input, err := reader.ReadString('\n')
		if err != nil && input == "" {
			return "", errors.New("no addon folder selected")
		}
		input = strings.Trim(strings.TrimSpace(input), "\"'")
		if input == "" {
			return "", errors.New("no addon folder selected")
		}
		if p := resolve(input); p != "" {
			return p, nil
		}
		fmt.Println("NativeEconomy.toc not found. Try again.")
	}
}
