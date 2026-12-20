package main

import (
	"path/filepath"
	"syscall"
)

// Windows releases the exclusive handle even on a crash. A second launch
// cannot race another provider request or overwrite a different market.
func lockCache(dir string) (func(), error) {
	p, err := syscall.UTF16PtrFromString(filepath.Join(dir, ".companion.lock"))
	if err != nil {
		return nil, err
	}
	h, err := syscall.CreateFile(p, syscall.GENERIC_WRITE, 0, nil, syscall.OPEN_ALWAYS, syscall.FILE_ATTRIBUTE_NORMAL, 0)
	if err != nil {
		return nil, err
	}
	return func() { syscall.CloseHandle(h) }, nil
}
