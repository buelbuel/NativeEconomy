package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"syscall"
	"time"
	"unsafe"
)

const (
	refreshID = 101 + iota
	folderID
	trayID
	exitID
	openID
	title     = "NativeEconomy"
	wmTray    = 0x8001
	wmUpdate  = 0x8002
	wmRefresh = 0x8003
	wmAge     = 0x8004
)

var (
	user      = syscall.NewLazyDLL("user32.dll")
	kernel    = syscall.NewLazyDLL("kernel32.dll")
	shell     = syscall.NewLazyDLL("shell32.dll")
	ole       = syscall.NewLazyDLL("ole32.dll")
	gdi       = syscall.NewLazyDLL("gdi32.dll")
	send      = user.NewProc("SendMessageW")
	post      = user.NewProc("PostMessageW")
	show      = user.NewProc("ShowWindow")
	enable    = user.NewProc("EnableWindow")
	create    = user.NewProc("CreateWindowExW")
	defWindow = user.NewProc("DefWindowProcW")
	notify    = shell.NewProc("Shell_NotifyIconW")
)

func wide(s string) *uint16 {
	p, _ := syscall.UTF16PtrFromString(strings.ReplaceAll(s, "\x00", ""))
	return p
}

type windowClass struct {
	style                              uint32
	proc                               uintptr
	classExtra, windowExtra            int32
	instance, icon, cursor, background uintptr
	menu, name                         *uint16
}
type message struct {
	hwnd uintptr
	id   uint32
	w, l uintptr
	time uint32
	x, y int32
}

// Only the UI thread touches controls, the timer and the tray icon.
// Discovery and synchronization run serially off the message loop.
type result struct {
	ready bool
	config
	syncReport
}

var app struct {
	hwnd, instance, icon, font, refresh, folder, check uintptr
	status, market, path, last, next, snapshot         uintptr
	attempt, age, coverage                             uintptr
	stamp                                              int64
	ageTimer                                           *time.Timer
	taskbarCreated                                     uintptr
	dpi                                                int
	picking, due, hidden, busy, closing                bool
	settings                                           config
	timer                                              *time.Timer
	cancel                                             context.CancelFunc
	done                                               chan result
}

func setText(h uintptr, s string) {
	user.NewProc("SetWindowTextW").Call(h, uintptr(unsafe.Pointer(wide(s))))
}

func start(folder string, remember bool) {
	if app.busy || app.closing {
		return
	}
	if app.timer != nil {
		app.timer.Stop()
	}
	app.busy = true
	enable.Call(app.refresh, 0)
	enable.Call(app.folder, 0)
	setText(app.status, "Locating NativeEconomy…")
	if folder != "" {
		setText(app.path, folder)
	} else {
		setText(app.path, "Searching…")
	}
	setText(app.next, "—")
	ctx, cancel := context.WithCancel(context.Background())
	app.cancel = cancel
	r := result{config: app.settings}
	go func() {
		saved := filepath.Join(r.cacheDir, "installation.txt")
		if folder == "" {
			if b, err := readLocal(saved); err == nil {
				folder = resolve(string(b))
			}
			if folder == "" {
				folder = findAddon(ctx)
			}
		}
		r.addon = resolve(folder)
		switch {
		case r.addon == "":
			r.err = errors.New("NativeEconomy.toc not found. Select the WoW folder containing the installed addon.")
		case !r.explicit:
			r.err = useCachedMarket(&r.config)
		}
		if r.err == nil && remember {
			r.err = atomicWrite(saved, []byte(r.addon))
		}
		if r.err == nil && ctx.Err() == nil {
			app.done <- result{ready: true, config: r.config}
			post.Call(app.hwnd, wmUpdate, 0, 0)
			r.next, r.err = refresh(ctx, r.config, &r.syncReport)
		}
		app.done <- r
		post.Call(app.hwnd, wmUpdate, 0, 0)
	}()
}

func update() {
	var r result
	select {
	case r = <-app.done:
	default:
		return
	}
	if r.addon != app.settings.addon || expectedMarket(r.config) != expectedMarket(app.settings) {
		setText(app.last, "—")
		setText(app.snapshot, "—")
		setText(app.attempt, "—")
		setText(app.coverage, "—")
		app.stamp = 0
		updateAge()
	}
	app.settings = r.config
	setText(app.market, expectedMarket(r.config))
	path := r.addon
	if path == "" {
		path = "Installation not found"
	}
	setText(app.path, path)
	if r.ready {
		setText(app.status, "Refreshing market data…")
		return
	}
	app.cancel()
	app.busy = false
	if app.closing {
		user.NewProc("DestroyWindow").Call(app.hwnd)
		return
	}
	enable.Call(app.folder, 1)
	enable.Call(app.refresh, 1)
	if !r.next.IsZero() {
		setText(app.next, r.next.Format(time.DateTime))
		app.timer = time.AfterFunc(time.Until(r.next), func() { post.Call(app.hwnd, wmRefresh, 0, 0) })
	}
	app.stamp = r.snapshot
	updateAge()
	setText(app.last, formatTime(r.Last))
	setText(app.attempt, formatTime(r.Attempt))
	setText(app.coverage, fmt.Sprintf("%d priced items  ·  %d daily points  ·  %d intraday", r.count, r.days, r.hours))
	setText(app.snapshot, "—")
	if r.snapshot > 0 {
		setText(app.snapshot, time.Unix(r.snapshot, 0).Format(time.DateTime))
	}
	message := ""
	switch {
	case r.err != nil:
		message = "Download failed"
		if r.days > 0 || r.snapshot > 0 {
			message += " — previous data retained"
		}
		if r.downloaded {
			message = "Download saved — status update failed"
		}
		if r.limited {
			message = "Could not restore local data"
		}
		message += ". " + r.err.Error()
		if app.hidden {
			tray(1, message)
		}
	case r.limited:
		message = "Waiting for the next scheduled check."
		if r.snapshot > 0 || r.days > 0 {
			message = "Cached data ready. Use /reload in WoW."
		}
	case r.historyErr != nil:
		message = "New prices ready. Daily history unavailable this check. Use /reload in WoW."
	case r.unchanged:
		message = "No newer snapshot available. Previous data retained."
	default:
		message = "New snapshot downloaded. Use /reload in WoW."
	}
	setText(app.status, message)
}

func formatTime(t time.Time) string {
	if t.IsZero() {
		return "—"
	}
	return t.Local().Format(time.DateTime)
}

// Update the displayed observation age without contacting the provider.
func updateAge() {
	if app.ageTimer != nil {
		app.ageTimer.Stop()
	}
	if app.stamp <= 0 {
		setText(app.age, "No current snapshot")
		return
	}
	age := time.Since(time.Unix(app.stamp, 0))
	minutes := int(age / time.Minute)
	setText(app.age, fmt.Sprintf("%dh %dm ago", minutes/60, minutes%60))
	app.ageTimer = time.AfterFunc(time.Minute-age%time.Minute, func() { post.Call(app.hwnd, wmAge, 0, 0) })
}

func selectFolder() {
	// The modal folder picker runs a nested message loop.
	if app.busy {
		return
	}
	app.picking = true
	var display, path [260]uint16
	b := struct {
		owner, root     uintptr
		display, title  *uint16
		flags           uint32
		callback, param uintptr
		image           int32
	}{owner: app.hwnd, display: &display[0], title: wide("Choose World of Warcraft, _forever_ or the installed NativeEconomy folder."), flags: 0x51}
	pidl, _, _ := shell.NewProc("SHBrowseForFolderW").Call(uintptr(unsafe.Pointer(&b)))
	app.picking = false
	if app.due {
		app.due = false
		post.Call(app.hwnd, wmRefresh, 0, 0)
	}
	if pidl == 0 {
		return
	}
	defer ole.NewProc("CoTaskMemFree").Call(pidl)
	ok, _, _ := shell.NewProc("SHGetPathFromIDListW").Call(pidl, uintptr(unsafe.Pointer(&path)))
	if ok == 0 {
		setText(app.status, "Choose a local folder containing World of Warcraft or NativeEconomy.")
		return
	}
	start(syscall.UTF16ToString(path[:]), true)
}

// NOTIFYICONDATAW through the balloon flags (version 2).
type notification struct {
	size                uint32
	window              uintptr
	id, flags, callback uint32
	icon                uintptr
	tip                 [128]uint16
	state, mask         uint32
	info                [256]uint16
	timeout             uint32
	title               [64]uint16
	style               uint32
}

func tray(action uintptr, detail string) bool {
	n := notification{window: app.hwnd, id: 1, flags: 7, callback: wmTray, icon: app.icon}
	n.size = uint32(unsafe.Sizeof(n))
	copy(n.tip[:], syscall.StringToUTF16(title))
	if detail != "" {
		n.flags = 16
		n.style = 2
		copy(n.title[:], syscall.StringToUTF16(title+" refresh failed"))
		u, _ := syscall.UTF16FromString(detail)
		copy(n.info[:255], u)
	}
	ok, _, _ := notify.Call(action, uintptr(unsafe.Pointer(&n)))
	return ok != 0
}

func restore() {
	if app.hidden {
		tray(2, "")
		app.hidden = false
	}
	show.Call(app.hwnd, 9)
	user.NewProc("SetForegroundWindow").Call(app.hwnd)
}

func menu() {
	m, _, _ := user.NewProc("CreatePopupMenu").Call()
	defer user.NewProc("DestroyMenu").Call(m)
	add := user.NewProc("AppendMenuW")
	add.Call(m, 0, openID, uintptr(unsafe.Pointer(wide("Open"))))
	var disabled uintptr
	if app.busy {
		disabled = 1
	}
	add.Call(m, disabled, refreshID, uintptr(unsafe.Pointer(wide("Refresh now"))))
	add.Call(m, 0, exitID, uintptr(unsafe.Pointer(wide("Exit"))))
	var pt [2]int32
	user.NewProc("GetCursorPos").Call(uintptr(unsafe.Pointer(&pt)))
	user.NewProc("SetForegroundWindow").Call(app.hwnd)
	user.NewProc("TrackPopupMenu").Call(m, 2, uintptr(pt[0]), uintptr(pt[1]), 0, app.hwnd, 0)
	post.Call(app.hwnd, 0, 0, 0)
}

func exit() {
	app.closing = true
	if app.ageTimer != nil {
		app.ageTimer.Stop()
	}
	if app.timer != nil {
		app.timer.Stop()
	}
	if app.hidden {
		tray(2, "")
		app.hidden = false
	}
	if app.busy {
		show.Call(app.hwnd, 0)
		app.cancel()
	} else {
		user.NewProc("DestroyWindow").Call(app.hwnd)
	}
}

func windowProc(hwnd, msg, w, l uintptr) uintptr {
	switch msg {
	case 2: // WM_DESTROY
		user.NewProc("PostQuitMessage").Call(0)
	case 0x10, 0x112: // WM_CLOSE or SC_MINIMIZE
		closeWindow := msg == 0x10
		if closeWindow || w&0xfff0 == 0xf020 {
			checked, _, _ := send.Call(app.check, 0xf0, 0, 0)
			if checked == 1 && tray(0, "") {
				app.hidden = true
				show.Call(hwnd, 0)
				return 0
			}
			if closeWindow {
				exit()
				return 0
			}
		}
		return defaultProc(hwnd, msg, w, l)
	case 0x111: // WM_COMMAND
		switch w & 0xffff {
		case refreshID:
			start(app.settings.addon, false)
		case folderID:
			selectFolder()
		case openID:
			restore()
		case exitID:
			exit()
		}
	case wmTray:
		switch l {
		case 0x203:
			restore()
		case 0x205:
			menu()
		}
	case wmAge:
		updateAge()
	case wmUpdate:
		update()
	case wmRefresh:
		if app.picking {
			app.due = true
		} else {
			start(app.settings.addon, false)
		}
	default:
		if app.taskbarCreated != 0 && msg == app.taskbarCreated && app.hidden {
			if !tray(0, "") {
				restore()
			}
		} else {
			return defaultProc(hwnd, msg, w, l)
		}
	}
	return 0
}

func defaultProc(hwnd, msg, w, l uintptr) uintptr {
	ret, _, _ := defWindow.Call(hwnd, msg, w, l)
	return ret
}

func px(v int) uintptr { return uintptr((v*app.dpi + 48) / 96) }

func control(class, text string, id, style uintptr, x, y, width, height int) uintptr {
	h, _, _ := create.Call(0, uintptr(unsafe.Pointer(wide(class))), uintptr(unsafe.Pointer(wide(text))),
		0x50000000|style, px(x), px(y), px(width), px(height), app.hwnd, id, app.instance, 0)
	send.Call(h, 0x30, app.font, 1)
	return h
}

func controls() {
	app.font, _, _ = gdi.NewProc("CreateFontW").Call(-px(13), 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 0, 0, uintptr(unsafe.Pointer(wide("Segoe UI"))))
	field := func(label string, y int) uintptr {
		control("STATIC", label, 0, 0, 18, y, 108, 21)
		return control("STATIC", "—", 0, 0x8080, 130, y, 338, 21)
	}
	app.market = field("Market", 18)
	app.path = field("WoW addon", 46)
	app.last = field("Last download", 74)
	app.attempt = field("Last attempt", 102)
	app.next = field("Next allowed", 130)
	app.snapshot = field("Snapshot", 158)
	app.age = field("Snapshot age", 186)
	app.coverage = field("Coverage", 214)
	app.status = control("STATIC", "", 0, 0x80, 18, 246, 450, 54)
	app.check = control("BUTTON", "Use the system tray when minimizing or closing", trayID, 0x10003, 18, 305, 442, 22)
	app.refresh = control("BUTTON", "Refresh now", refreshID, 0x10000, 18, 344, 116, 29)
	app.folder = control("BUTTON", "Select WoW folder…", folderID, 0x10000, 144, 344, 156, 29)
	control("BUTTON", "Exit", exitID, 0x10000, 377, 344, 88, 29)
}

func run() error {
	if err := configure(&app.settings); err != nil {
		return err
	}
	unlock, err := lockCache(app.settings.cacheDir)
	if err != nil {
		return fmt.Errorf("Cannot open the cache. Is NativeEconomy already running?\n%w", err)
	}
	defer unlock()
	ole.NewProc("OleInitialize").Call(0)
	defer ole.NewProc("OleUninitialize").Call()
	syscall.NewLazyDLL("comctl32.dll").NewProc("InitCommonControls").Call()
	app.done = make(chan result, 2)
	app.instance, _, _ = kernel.NewProc("GetModuleHandleW").Call(0)
	app.icon, _, _ = user.NewProc("LoadIconW").Call(app.instance, 2)
	cursor, _, _ := user.NewProc("LoadCursorW").Call(0, 32512)
	name := wide("NativeEconomyWindow")
	wc := windowClass{proc: syscall.NewCallback(windowProc), instance: app.instance, icon: app.icon, cursor: cursor, background: 16, name: name}
	if atom, _, e := user.NewProc("RegisterClassW").Call(uintptr(unsafe.Pointer(&wc))); atom == 0 {
		return e
	}
	app.taskbarCreated, _, _ = user.NewProc("RegisterWindowMessageW").Call(uintptr(unsafe.Pointer(wide("TaskbarCreated"))))
	app.dpi = 96
	if fn := user.NewProc("GetDpiForSystem"); fn.Find() == nil {
		dpi, _, _ := fn.Call()
		app.dpi = int(dpi)
	}
	const style = 0xca0000 // caption, system menu, minimize
	rect := [4]int32{0, 0, int32(px(484)), int32(px(391))}
	user.NewProc("AdjustWindowRect").Call(uintptr(unsafe.Pointer(&rect)), style, 0)
	app.hwnd, _, err = create.Call(0, uintptr(unsafe.Pointer(name)), uintptr(unsafe.Pointer(wide(title))), style, 0x80000000, 0x80000000, uintptr(rect[2]-rect[0]), uintptr(rect[3]-rect[1]), 0, 0, app.instance, 0)
	if app.hwnd == 0 {
		return err
	}
	dark := int32(1)
	syscall.NewLazyDLL(filepath.Join(os.Getenv("SystemRoot"), "System32", "dwmapi.dll")).NewProc("DwmSetWindowAttribute").Call(app.hwnd, 20, uintptr(unsafe.Pointer(&dark)), 4)
	controls()
	defer gdi.NewProc("DeleteObject").Call(app.font)
	show.Call(app.hwnd, 1)
	start(app.settings.addon, false)
	var msg message
	translate := user.NewProc("TranslateMessage")
	dispatch := user.NewProc("DispatchMessageW")
	get := user.NewProc("GetMessageW")
	dialog := user.NewProc("IsDialogMessageW")
	for {
		ok, _, e := get.Call(uintptr(unsafe.Pointer(&msg)), 0, 0, 0)
		if int32(ok) == -1 {
			return e
		}
		if ok == 0 {
			return nil
		}
		if handled, _, _ := dialog.Call(app.hwnd, uintptr(unsafe.Pointer(&msg))); handled == 0 {
			translate.Call(uintptr(unsafe.Pointer(&msg)))
			dispatch.Call(uintptr(unsafe.Pointer(&msg)))
		}
	}
}

func main() {
	runtime.LockOSThread()
	if err := run(); err != nil {
		user.NewProc("MessageBoxW").Call(0, uintptr(unsafe.Pointer(wide(err.Error()))), uintptr(unsafe.Pointer(wide(title))), 0x10)
	}
}
