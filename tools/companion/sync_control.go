package main

import (
	"context"
	"encoding/json"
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

// Keep in sync with Prices.lua. Observation age is independent of request timing.
const freshLifetime = 90 * time.Minute
const valuationLifetime = 3 * time.Hour

func syncFiles(c config) (attempt, backup string) {
	prefix := filepath.Join(c.cacheDir, ".ne-sync-"+c.region+"-"+c.ruleset+"-"+c.faction)
	return prefix + ".attempt", prefix + ".data"
}

type retryError struct {
	error
	until time.Time
}

// Diagnostic timestamps never control the request gate or price freshness.
type syncTimes struct{ Last, Attempt time.Time }
type syncReport struct {
	syncTimes
	next                           time.Time
	snapshot, lastDay              int64
	count, days, hours             int
	downloaded, unchanged, limited bool
	err                            error
}

// Read only a validated, same-market projection, including after a restart.
func (r *syncReport) coverage(c config) {
	_, backup := syncFiles(c)
	b, err := readLocal(backup)
	if err != nil {
		return
	}
	market, ts, clean, err := projection(b)
	if err != nil || market != expectedMarket(c) || ts != r.snapshot {
		return
	}
	header, body, _ := strings.Cut(string(clean[len(preamble):]), "\n")
	m := exportHeader.FindStringSubmatch(header)
	days := axis(m[3], 90, time.Now().Unix())
	if len(days) == 0 {
		return
	}
	r.days = len(days)
	r.lastDay = days[r.days-1]
	if m[4] != "" {
		r.hours = strings.Count(m[4], ",") + 1
	}
	_, current, _ := strings.Cut(body, "\ncurrent={\n")
	r.count = strings.Count(current, "[")
}

func refresh(ctx context.Context, c config, report *syncReport) (time.Time, error) {
	attempt, _ := syncFiles(c)
	status := attempt + ".json"
	if b, e := readLocal(status); e == nil {
		var times syncTimes
		if json.Unmarshal(b, &times) == nil {
			report.syncTimes = times
		}
	}
	stamp, restoreErr := ensureProjection(c)
	if restoreErr == nil {
		report.snapshot = stamp
		report.coverage(c)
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
		report.limited = true
		if restoreErr != nil {
			return next, restoreErr
		}
		if stamp == 0 && report.days == 0 {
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
	report.Attempt = now
	err := syncPrices(ctx, c, stamp, report)
	if b, e := json.Marshal(report.syncTimes); e == nil {
		if e = atomicWrite(status, b); e != nil {
			err = errors.Join(err, e)
		}
	}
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
