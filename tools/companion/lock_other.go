//go:build !windows

package main

// Only Windows ships a companion executable.
func lockCache(string) (func(), error) { return func() {}, nil }
