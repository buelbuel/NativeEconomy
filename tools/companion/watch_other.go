//go:build !windows

package main

// Non-Windows builds support manual and scheduled restores.
func watchAddon(string) <-chan struct{} { return nil }
func lockCache(string) (func(), error)  { return func() {}, nil }
