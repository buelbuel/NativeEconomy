package main

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
	"time"
)

type roundTrip func(*http.Request) (*http.Response, error)

func (f roundTrip) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func TestCooldownAndRestore(t *testing.T) {
	c := config{addon: t.TempDir(), cacheDir: t.TempDir(), region: "eu", ruleset: "normal", faction: "horde"}
	ts := time.Now().Unix() - 3700
	calls := 0
	old := client.Transport
	defer func() { client.Transport = old }()
	client.Transport = roundTrip(func(r *http.Request) (*http.Response, error) {
		calls++
		w := httptest.NewRecorder()
		switch filepath.Base(r.URL.Path) {
		case "houses":
			fmt.Fprint(w, `{"region":"eu","sets":[{"set":"A","ruleset":"normal","houses":{"horde":1}}]}`)
		case "history":
			fmt.Fprintf(w, `{"region":"eu","house":1,"days":[%d],"fields":["minp"],"items":{"7":[[50]]}}`, ts/86400*86400)
		case "items":
			fmt.Fprintf(w, `{"region":"eu","house":1,"ts":%d,"fields":["id","bkey","minp"],"rows":[[7,"",75]]}`, ts)
		}
		return w.Result(), nil
	})
	ctx := context.Background()
	next, err := refresh(ctx, c)
	if err != nil || time.Until(next) < time.Hour-time.Second || calls != 3 {
		t.Fatal(next, err, calls)
	}
	path := filepath.Join(c.addon, "Data.lua")
	if err = os.Remove(path); err != nil {
		t.Fatal(err)
	}
	again, err := refresh(ctx, c)
	if err != nil || !again.Equal(next) || calls != 3 {
		t.Fatal(again, err, calls)
	}
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	_, stamp, _, err := projection(b)
	if err != nil || stamp != ts {
		t.Fatal(stamp, err)
	}
	attempt, _ := syncFiles(c)
	for _, delay := range []string{"7200", time.Now().Add(2 * time.Hour).UTC().Format(http.TimeFormat), "5"} {
		if err = os.Remove(attempt); err != nil {
			t.Fatal(err)
		}
		calls = 0
		client.Transport = roundTrip(func(r *http.Request) (*http.Response, error) {
			calls++
			w := httptest.NewRecorder()
			w.Header().Set("Retry-After", delay)
			w.WriteHeader(429)
			return w.Result(), nil
		})
		next, err = refresh(ctx, c)
		want := 2 * time.Hour
		if delay == "5" {
			want = time.Hour
		}
		if err == nil || time.Until(next) < want-time.Second {
			t.Fatal(next, err)
		}
		again, err = refresh(ctx, c)
		if err != nil || !again.Equal(next) || calls != 1 {
			t.Fatal(again, err, calls)
		}
	}
}
func TestLocalReadFailurePreservesData(t *testing.T) {
	c := config{addon: t.TempDir(), cacheDir: t.TempDir(), region: "eu", ruleset: "normal", faction: "horde"}
	target := filepath.Join(c.addon, "Data.lua")
	if err := os.WriteFile(target, []byte("original"), 0600); err != nil {
		t.Fatal(err)
	}
	attempt, backup := syncFiles(c)
	if err := os.Mkdir(backup, 0700); err != nil {
		t.Fatal(err)
	}
	old := client.Transport
	defer func() { client.Transport = old }()
	client.Transport = roundTrip(func(*http.Request) (*http.Response, error) {
		t.Fatal("unexpected download after disk error")
		return nil, nil
	})
	if _, err := refresh(context.Background(), c); err == nil {
		t.Fatal("expected read failure")
	}
	if _, err := os.Stat(attempt); !os.IsNotExist(err) {
		t.Fatal("cooldown reserved without a download")
	}
	if err := atomicWrite(backup, []byte("replacement")); err == nil {
		t.Fatal("unexpected overwrite of directory")
	}
	if data, err := os.ReadFile(target); err != nil || string(data) != "original" {
		t.Fatal("lost original")
	}
	if files, err := os.ReadDir(c.cacheDir); err != nil || len(files) != 1 {
		t.Fatal("stray temporary file")
	}
}
