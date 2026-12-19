package main

import (
	"bufio"
	"context"
	"errors"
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

type retryError struct {
	error
	until time.Time
}

func logSnapshot(ts int64) {
	stamp := time.Unix(ts, 0)
	age := time.Since(stamp)
	status := "history only"
	if age >= 0 && age < time.Hour {
		status = "expires at " + stamp.Add(time.Hour).Format("15:04:05")
	}
	log.Printf("Umbral snapshot %s (%s old, %s). /reload in WoW.", stamp.Format(time.DateTime), age.Truncate(time.Second), status)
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
		last, err = strconv.ParseInt(strings.TrimSpace(string(b)), 10, 64)
		if err != nil || last <= 0 {
			return now.Add(syncInterval), errors.New("invalid request cooldown")
		}
	} else if !os.IsNotExist(err) {
		return now.Add(syncInterval), err
	}
	next := time.Unix(last, 0).Add(syncInterval)
	if next.After(now) {
		log.Printf("Online refresh available at %s.", next.Format(time.DateTime))
		if err := ensureProjection(c); err != nil {
			return next, err
		}
		// Only read the timestamp for display. Installation always validates the full export.
		b, err := header(backup)
		if err != nil {
			return next, err
		}
		_, tail, _ := strings.Cut(string(b), ",updated=")
		field, _, _ := strings.Cut(tail, ",")
		ts, err := strconv.ParseInt(field, 10, 64)
		if err != nil {
			return next, err
		}
		logSnapshot(ts)
		return next, nil
	}
	// Reserve the hour before any network I/O, even if the process exits.
	// Keep the existing Unix-seconds file and round up across restarts.
	reserve := func(start time.Time) error {
		return atomicWrite(attempt, []byte(strconv.FormatInt(start.Unix()+1, 10)))
	}
	if err := reserve(now); err != nil {
		return now.Add(syncInterval), err
	}
	log.Print("Downloading latest available prices...")
	err := syncPrices(ctx, c)
	// Count from completion so variable request times can't shorten the
	// interval between two calls to the same bulk endpoint.
	next = time.Now().Add(syncInterval)
	var retry *retryError
	if errors.As(err, &retry) && retry.until.After(next) {
		next = retry.until
		log.Printf("Provider requested a wait until %s.", next.Format(time.DateTime))
	}
	if e := reserve(next.Add(-syncInterval)); e != nil {
		err = errors.Join(err, e)
	}
	return time.Unix(next.Unix()+1, 0), err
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
		log.Printf("Next online attempt: %s. Press Enter to restore cached data.", next.Format("15:04:05"))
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
