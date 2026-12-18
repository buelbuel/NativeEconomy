package main

import (
	"bufio"
	"context"
	"fmt"
	"log"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Umbral Market asks clients to download a house's bulk data at most
// once per hour. Manual refresh and restarts share this cooldown.
const syncInterval = time.Hour

func syncFiles(c config) (attempt, backup string) {
	prefix := filepath.Join(cacheRoot(c), ".ne-sync-"+c.region+"-"+c.ruleset+"-"+c.faction)
	return prefix + ".attempt", prefix + ".data"
}

func nextAllowed(now time.Time, last int64) time.Time {
	if last <= 0 {
		return now
	}
	next := time.Unix(last, 0).Add(syncInterval)
	if next.After(now.Add(syncInterval)) {
		return now.Add(syncInterval)
	}
	return next
}

func restoreDownload(c config, backup string) error {
	data, err := os.ReadFile(backup)
	if err != nil {
		return err
	}
	market, _, data, err := projection(data)
	if err != nil || market != expectedMarket(c) {
		return fmt.Errorf("invalid cached download")
	}
	return atomicWrite(filepath.Join(c.addon, "Data.lua"), data)
}

func refresh(ctx context.Context, c config) (time.Time, error) {
	attempt, backup := syncFiles(c)
	now := time.Now()
	var last int64
	if b, err := os.ReadFile(attempt); err == nil {
		last, _ = strconv.ParseInt(strings.TrimSpace(string(b)), 10, 64)
	} else if !os.IsNotExist(err) {
		return now.Add(syncInterval), err
	}
	next := nextAllowed(now, last)
	if next.After(now) {
		err := restoreDownload(c, backup)
		if err == nil {
			log.Printf("Latest cached prices ready. /reload in WoW. Next online update: %s.", next.Format("15:04:05"))
		} else {
			log.Printf("Online update available at %s; existing data kept.", next.Format("15:04:05"))
		}
		return next, err
	}
	if err := atomicWrite(attempt, []byte(strconv.FormatInt(now.Unix(), 10))); err != nil {
		return now.Add(syncInterval), err
	}
	next = now.Add(syncInterval)
	log.Print("Downloading latest available prices...")
	if err := syncPrices(ctx, c); err != nil {
		return next, err
	}
	return next, nil
}

func watchPrices(ctx context.Context, c config) error {
	if !c.watch {
		_, err := refresh(ctx, c)
		return err
	}
	requests := make(chan struct{}, 1)
	go func() {
		scanner := bufio.NewScanner(os.Stdin)
		for scanner.Scan() {
			select {
			case requests <- struct{}{}:
			default:
			}
		}
	}()
	fmt.Println("NativeEconomy — Enter: refresh / restore downloaded prices. Ctrl+C: quit.")
	check := time.NewTicker(5 * time.Second)
	defer check.Stop()
	for {
		next, err := refresh(ctx, c)
		if err != nil {
			log.Printf("Refresh: %v (previous prices kept if available)", err)
		}
		if ctx.Err() != nil {
			return nil
		}
		wait := time.Until(next)
		if wait < 0 {
			wait = 0
		}
		log.Printf("Next online update: %s. Press Enter to request an update.", next.Format("15:04:05"))
		timer := time.NewTimer(wait)
	waiting:
		for {
			select {
			case <-ctx.Done():
				timer.Stop()
				return nil
			case <-requests:
				timer.Stop()
				break waiting
			case <-timer.C:
				break waiting
			case <-check.C:
				if err := ensureProjection(c); err != nil {
					log.Printf("Cache restore: %v", err)
				}
			}
		}
	}
}
