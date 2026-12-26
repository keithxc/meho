package main

import (
	"regexp"
	"strings"
	"sync"
	"time"

	"github.com/metacubex/mihomo/common/observable"
	"github.com/metacubex/mihomo/log"
)

const maxLogEntries = 400

type LogEntry struct {
	ID        int64  `json:"id"`
	Timestamp string `json:"timestamp"`
	Level     string `json:"level"`
	Message   string `json:"message"`
}

type LogRing struct {
	mu            sync.RWMutex
	entries       []LogEntry
	nextID        int64
	tailscaleAuth string
	tailscaleNote string
	sub           observable.Subscription[log.Event]
	stopCh        chan struct{}
	started       bool
}

var (
	authURLPattern = regexp.MustCompile(`https?://[^\s"'<>]+`)
	globalLogs     = &LogRing{
		entries: make([]LogEntry, 0, maxLogEntries),
	}
)

func (r *LogRing) Start() {
	r.mu.Lock()
	if r.started {
		r.mu.Unlock()
		return
	}
	r.started = true
	r.stopCh = make(chan struct{})
	r.sub = log.Subscribe()
	sub := r.sub
	stopCh := r.stopCh
	r.mu.Unlock()

	go func() {
		for {
			select {
			case <-stopCh:
				return
			case ev, ok := <-sub:
				if !ok {
					return
				}
				r.Append(ev.LogLevel.String(), ev.Payload)
			}
		}
	}()
}

func (r *LogRing) Stop() {
	r.mu.Lock()
	if !r.started {
		r.mu.Unlock()
		return
	}
	r.started = false
	close(r.stopCh)
	sub := r.sub
	r.sub = nil
	r.mu.Unlock()

	if sub != nil {
		log.UnSubscribe(sub)
	}
}

func (r *LogRing) Append(level, message string) {
	msg := strings.TrimSpace(message)
	if msg == "" {
		return
	}
	r.mu.Lock()
	defer r.mu.Unlock()

	r.nextID++
	entry := LogEntry{
		ID:        r.nextID,
		Timestamp: time.Now().Format("15:04:05"),
		Level:     strings.ToLower(level),
		Message:   msg,
	}
	if len(r.entries) >= maxLogEntries {
		copy(r.entries, r.entries[1:])
		r.entries[maxLogEntries-1] = entry
	} else {
		r.entries = append(r.entries, entry)
	}

	r.inspectTailscaleLineLocked(msg)
}

func (r *LogRing) inspectTailscaleLineLocked(msg string) {
	lower := strings.ToLower(msg)
	if !strings.Contains(lower, "tailscale") && !strings.Contains(lower, "tsnet") && !strings.Contains(lower, "auth") {
		return
	}
	if strings.Contains(lower, "to authenticate") ||
		strings.Contains(lower, "login.tailscale.com") ||
		strings.Contains(lower, "/register/") ||
		strings.Contains(lower, "/a/") {
		if u := authURLPattern.FindString(msg); u != "" {
			r.tailscaleAuth = strings.TrimRight(u, ".,;)")
			r.tailscaleNote = "Authentication required"
			return
		}
	}
	if strings.Contains(lower, "authkey") && strings.Contains(lower, "invalid") {
		r.tailscaleNote = "Auth key invalid or expired"
		return
	}
	if strings.Contains(lower, "[tailscale]") {
		if strings.Contains(lower, "running") || strings.Contains(lower, "started") || strings.Contains(lower, "connected") {
			r.tailscaleAuth = ""
			r.tailscaleNote = "Connected"
		} else if strings.Contains(lower, "failed") || strings.Contains(lower, "error") {
			r.tailscaleNote = msg
		}
	}
}

func (r *LogRing) Snapshot(sinceID int64, limit int) ([]LogEntry, string, string) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	if limit <= 0 || limit > maxLogEntries {
		limit = 200
	}
	out := make([]LogEntry, 0, min(len(r.entries), limit))
	for _, e := range r.entries {
		if e.ID > sinceID {
			out = append(out, e)
		}
	}
	if len(out) > limit {
		out = out[len(out)-limit:]
	}
	return out, r.tailscaleAuth, r.tailscaleNote
}

func (r *LogRing) Clear() {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.entries = r.entries[:0]
	r.tailscaleAuth = ""
	r.tailscaleNote = ""
}
