package main

import (
	"log"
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

// Sleep in the Windows directory notification API between addon updates.
func watchAddon(dir string) <-chan struct{} {
	p, err := syscall.UTF16PtrFromString(dir)
	if err != nil {
		log.Print(err)
		return nil
	}
	h, err := syscall.CreateFile(p, syscall.FILE_LIST_DIRECTORY, syscall.FILE_SHARE_READ|syscall.FILE_SHARE_WRITE|syscall.FILE_SHARE_DELETE, nil, syscall.OPEN_EXISTING, syscall.FILE_FLAG_BACKUP_SEMANTICS, 0)
	if err != nil {
		log.Print(err)
		return nil
	}
	changes := make(chan struct{}, 1)
	go func() {
		defer syscall.CloseHandle(h)
		var buf [4096]byte
		var n uint32
		for {
			if err := syscall.ReadDirectoryChanges(h, &buf[0], uint32(len(buf)), false, syscall.FILE_NOTIFY_CHANGE_FILE_NAME|syscall.FILE_NOTIFY_CHANGE_LAST_WRITE, &n, nil, 0); err != nil {
				log.Printf("Addon folder changed. Press Enter to restore after updating: %v", err)
				return
			}
			select {
			case changes <- struct{}{}:
			default:
			}
		}
	}()
	return changes
}
