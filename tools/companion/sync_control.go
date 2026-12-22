package main

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Umbral Market asks clients to download a house's bulk data at most
// once per hour. Manual refresh and restarts share this cooldown.
const syncInterval = time.Hour

// Delayed provider snapshots remain indicative valuation references in Lua.
const valuationLifetime = 3 * time.Hour

func syncFiles(c config) (attempt, backup string) {
	prefix := filepath.Join(c.cacheDir, ".ne-sync-"+c.region+"-"+c.ruleset+"-"+c.faction)
	return prefix + ".attempt", prefix + ".data"
}

type retryError struct {
	error
	until time.Time
}

type syncReport struct {
	last, next time.Time
	snapshot   int64
	count      int
	err        error
}

func refresh(ctx context.Context, c config, report *syncReport) (time.Time, error) {
	attempt, _ := syncFiles(c)
	stamp, restoreErr := ensureProjection(c)
	if restoreErr == nil {
		report.snapshot = stamp
	}
	now := time.Now()
	var last int64
	if b, err := readLocal(attempt); err == nil {
		last, err = strconv.ParseInt(strings.TrimSpace(string(b)), 10, 64)
		if err != nil || last <= 0 {
			return now.Add(syncInterval), errors.New("invalid request cooldown")
		}
	} else if !os.IsNotExist(err) {
		return now.Add(syncInterval), err
	}
	next := time.Unix(last, 0).Add(syncInterval)
	if next.After(now) {
		if restoreErr != nil {
			return next, restoreErr
		}
		if stamp == 0 && !hasDailyExport(c) {
			return next, errors.New("no download cached yet")
		}
		return next, nil
	}
	if restoreErr != nil && !errors.Is(restoreErr, invalidDownload) {
		return now.Add(syncInterval), restoreErr
	}
	// Reserve the hour before any network I/O, even if the process exits.
	// Keep the existing Unix-seconds file and round up across restarts.
	reserve := func(start time.Time) error {
		return atomicWrite(attempt, []byte(strconv.FormatInt(start.Unix()+1, 10)))
	}
	if err := reserve(now); err != nil {
		return now.Add(syncInterval), err
	}
	err := syncPrices(ctx, c, stamp, report)
	// Count from completion so variable request times can't shorten the
	// interval between two calls to the same bulk endpoint.
	next = time.Now().Add(syncInterval)
	var retry *retryError
	if errors.As(err, &retry) && retry.until.After(next) {
		next = retry.until
	}
	if e := reserve(next.Add(-syncInterval)); e != nil {
		err = errors.Join(err, e)
	}
	return time.Unix(next.Unix()+1, 0), err
}

func hasDailyExport(c config) bool {
	_, backup := syncFiles(c)
	data, err := readLocal(backup)
	if err != nil {
		return false
	}
	market, _, _, err := projection(data)
	return err == nil && market == expectedMarket(c)
}
