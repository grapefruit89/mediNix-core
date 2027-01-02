package main

import (
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func credFile(t *testing.T, value string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), "cred")
	if err := os.WriteFile(path, []byte(value+"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

func probeServer(t *testing.T, body string, wantHeader, wantValue string) *httptest.Server {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if wantHeader != "" && r.Header.Get(wantHeader) != wantValue {
			t.Errorf("header %s = %q, want %q", wantHeader, r.Header.Get(wantHeader), wantValue)
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(body))
	}))
	t.Cleanup(srv.Close)
	return srv
}

func TestStreamProbesActiveAndIdle(t *testing.T) {
	cred := credFile(t, "secret-token")
	cases := []struct {
		name, kind, body, header, value string
		want                            streamState
	}{
		{"jellyfin active", "jellyfin", `[{"NowPlayingItem":{"Id":"1"}},{"NowPlayingItem":null}]`, "X-Emby-Token", "secret-token", stateActive},
		{"jellyfin idle", "jellyfin", `[{"NowPlayingItem":null}]`, "X-Emby-Token", "secret-token", stateIdle},
		{"abs active", "audiobookshelf", `{"sessions":[{"id":"s1"}]}`, "Authorization", "Bearer secret-token", stateActive},
		{"abs idle", "audiobookshelf", `{"sessions":[]}`, "Authorization", "Bearer secret-token", stateIdle},
		{"navidrome active", "navidrome", `{"subsonic-response":{"status":"ok","nowPlaying":{"entry":[{"id":"1"}]}}}`, "", "", stateActive},
		{"navidrome idle", "navidrome", `{"subsonic-response":{"status":"ok","nowPlaying":{}}}`, "", "", stateIdle},
		{"navidrome failed status is unknown", "navidrome", `{"subsonic-response":{"status":"failed"}}`, "", "", stateUnknown},
		{"jellyfin garbage is unknown", "jellyfin", `not json`, "X-Emby-Token", "secret-token", stateUnknown},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			srv := probeServer(t, tc.body, tc.header, tc.value)
			cfg := streamConfig{SchemaVersion: 1, Probes: []streamProbeConfig{
				{Name: "p", Kind: tc.kind, BaseURL: srv.URL, CredentialFile: cred, User: "u"},
			}}
			state, results := evaluateStream(cfg, srv.Client(), time.Now())
			if state != tc.want {
				t.Fatalf("state = %q, want %q (results %+v)", state, tc.want, results)
			}
			for _, r := range results {
				if r.err != nil && strings.Contains(r.err.Error(), "secret-token") {
					t.Fatalf("error leaks credential: %v", r.err)
				}
			}
		})
	}
}

func TestStreamLeaseLifecycle(t *testing.T) {
	dir := t.TempDir()
	leasePath := filepath.Join(dir, "lease.json")
	cfg := streamConfig{SchemaVersion: 1, LeaseFile: leasePath}
	if state, _ := evaluateStream(cfg, http.DefaultClient, time.Now()); state != stateIdle {
		t.Fatalf("no lease: state = %q, want idle", state)
	}
	if err := writeLease(leasePath, streamLease{Until: time.Now().Add(time.Hour), Reason: "test"}); err != nil {
		t.Fatal(err)
	}
	if state, _ := evaluateStream(cfg, http.DefaultClient, time.Now()); state != stateActive {
		t.Fatalf("active lease: state = %q, want active", state)
	}
	if err := writeLease(leasePath, streamLease{Until: time.Now().Add(-time.Hour)}); err != nil {
		t.Fatal(err)
	}
	if state, _ := evaluateStream(cfg, http.DefaultClient, time.Now()); state != stateIdle {
		t.Fatalf("expired lease: state = %q, want idle", state)
	}
	if err := os.WriteFile(leasePath, []byte("{broken"), 0o600); err != nil {
		t.Fatal(err)
	}
	if state, _ := evaluateStream(cfg, http.DefaultClient, time.Now()); state != stateUnknown {
		t.Fatalf("malformed lease: state = %q, want unknown (fail-closed)", state)
	}
}

func TestLoadStreamConfigFailClosed(t *testing.T) {
	cases := map[string]string{
		"unknown schema":  `{"schemaVersion":2,"leaseFile":"/run/x"}`,
		"unknown field":   `{"schemaVersion":1,"leaseFile":"/run/x","extra":true}`,
		"empty":           `{"schemaVersion":1}`,
		"unknown kind":    `{"schemaVersion":1,"probes":[{"name":"p","kind":"plex","baseUrl":"http://127.0.0.1:1","credentialFile":"/run/c"}]}`,
		"missing cred":    `{"schemaVersion":1,"probes":[{"name":"p","kind":"jellyfin","baseUrl":"http://127.0.0.1:1"}]}`,
		"navidrome nousr": `{"schemaVersion":1,"probes":[{"name":"p","kind":"navidrome","baseUrl":"http://127.0.0.1:1","credentialFile":"/run/c"}]}`,
	}
	for name, body := range cases {
		t.Run(name, func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "cfg.json")
			if err := os.WriteFile(path, []byte(body), 0o600); err != nil {
				t.Fatal(err)
			}
			if _, err := loadStreamConfig(path); err == nil {
				t.Fatal("config accepted, want fail-closed error")
			}
		})
	}
}
