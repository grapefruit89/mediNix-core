package main

// Stream probes, gate and lease (issue #167, wave 1 of
// docs/RUNTIME-TOOLBOX.md). Configuration comes from a generated JSON file
// (one derivation step manifest -> view); no app name, port or secret is
// hardcoded here. Secrets are read from credential files only (systemd
// LoadCredential), never from argv, and never appear in output or errors:
// probe errors are deliberately generic because HTTP errors would embed
// the request URL (the Navidrome token hash travels in the query).
//
// Exit contract (contract.go): 0 idle/allowed, 10 active stream,
// 2 unknown/error (fail-closed).

import (
	"bytes"
	"context"
	"crypto/md5"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"time"
)

type streamProbeConfig struct {
	Name           string `json:"name"`
	Kind           string `json:"kind"` // jellyfin | navidrome | audiobookshelf
	BaseURL        string `json:"baseUrl"`
	CredentialFile string `json:"credentialFile"`
	User           string `json:"user,omitempty"` // navidrome only
}

type streamConfig struct {
	SchemaVersion  int                 `json:"schemaVersion"`
	TimeoutSeconds int                 `json:"timeoutSeconds,omitempty"`
	LeaseFile      string              `json:"leaseFile,omitempty"`
	Probes         []streamProbeConfig `json:"probes"`
}

type streamLease struct {
	Until  time.Time `json:"until"`
	Reason string    `json:"reason,omitempty"`
}

func loadStreamConfig(path string) (streamConfig, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return streamConfig{}, errors.New("config not readable")
	}
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.DisallowUnknownFields()
	var cfg streamConfig
	if err := dec.Decode(&cfg); err != nil {
		return streamConfig{}, errors.New("config JSON invalid")
	}
	if dec.More() {
		return streamConfig{}, errors.New("config JSON invalid: trailing data")
	}
	if cfg.SchemaVersion != 1 {
		return streamConfig{}, fmt.Errorf("schemaVersion %d not supported (want 1)", cfg.SchemaVersion)
	}
	if len(cfg.Probes) == 0 && cfg.LeaseFile == "" {
		return streamConfig{}, errors.New("config has neither probes nor leaseFile (fail-closed)")
	}
	seen := map[string]bool{}
	for _, p := range cfg.Probes {
		if p.Name == "" || seen[p.Name] {
			return streamConfig{}, errors.New("probe names must be non-empty and unique")
		}
		seen[p.Name] = true
		switch p.Kind {
		case "jellyfin", "audiobookshelf":
		case "navidrome":
			if p.User == "" {
				return streamConfig{}, errors.New("navidrome probe needs user")
			}
		default:
			return streamConfig{}, fmt.Errorf("probe %q: unknown kind %q", p.Name, p.Kind)
		}
		u, err := url.Parse(p.BaseURL)
		if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
			return streamConfig{}, fmt.Errorf("probe %q: baseUrl invalid", p.Name)
		}
		if p.CredentialFile == "" {
			return streamConfig{}, fmt.Errorf("probe %q: credentialFile is required", p.Name)
		}
	}
	return cfg, nil
}

func readCredential(path string) (string, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return "", errors.New("credential file not readable")
	}
	cred := strings.TrimSpace(string(data))
	if cred == "" {
		return "", errors.New("credential file empty")
	}
	return cred, nil
}

// readLease returns (lease, active, error). A missing file is no lease; a
// malformed file is an error (unknown state, fail-closed); an expired
// lease is inactive.
func readLease(path string, now time.Time) (streamLease, bool, error) {
	if path == "" {
		return streamLease{}, false, nil
	}
	data, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return streamLease{}, false, nil
	}
	if err != nil {
		return streamLease{}, false, errors.New("lease file not readable")
	}
	var lease streamLease
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&lease); err != nil || lease.Until.IsZero() {
		return streamLease{}, false, errors.New("lease file malformed")
	}
	return lease, now.Before(lease.Until), nil
}

func writeLease(path string, lease streamLease) error {
	if path == "" {
		return errors.New("lease file path is required (--file)")
	}
	data, err := json.Marshal(lease)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return errors.New("lease directory not creatable")
	}
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, append(data, '\n'), 0o600); err != nil {
		return errors.New("lease file not writable")
	}
	if err := os.Rename(tmp, path); err != nil {
		return errors.New("lease file not writable")
	}
	return nil
}

func httpGet(ctx context.Context, client *http.Client, url string, header, value string) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, errors.New("request invalid")
	}
	if header != "" {
		req.Header.Set(header, value)
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, errors.New("probe request failed")
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("probe answered HTTP %d", resp.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return nil, errors.New("probe response not readable")
	}
	return body, nil
}

func probeJellyfin(ctx context.Context, client *http.Client, p streamProbeConfig, cred string) (bool, error) {
	body, err := httpGet(ctx, client, strings.TrimSuffix(p.BaseURL, "/")+"/Sessions", "X-Emby-Token", cred)
	if err != nil {
		return false, err
	}
	var sessions []struct {
		NowPlayingItem json.RawMessage `json:"NowPlayingItem"`
	}
	if err := json.Unmarshal(body, &sessions); err != nil {
		return false, errors.New("jellyfin response invalid")
	}
	for _, s := range sessions {
		if len(s.NowPlayingItem) > 0 && string(s.NowPlayingItem) != "null" {
			return true, nil
		}
	}
	return false, nil
}

func probeAudiobookshelf(ctx context.Context, client *http.Client, p streamProbeConfig, cred string) (bool, error) {
	body, err := httpGet(ctx, client, strings.TrimSuffix(p.BaseURL, "/")+"/api/sessions", "Authorization", "Bearer "+cred)
	if err != nil {
		return false, err
	}
	var resp struct {
		Sessions []json.RawMessage `json:"sessions"`
	}
	if err := json.Unmarshal(body, &resp); err != nil {
		return false, errors.New("audiobookshelf response invalid")
	}
	return len(resp.Sessions) > 0, nil
}

func probeNavidrome(ctx context.Context, client *http.Client, p streamProbeConfig, cred string) (bool, error) {
	saltBytes := make([]byte, 8)
	if _, err := rand.Read(saltBytes); err != nil {
		return false, errors.New("salt generation failed")
	}
	salt := hex.EncodeToString(saltBytes)
	token := fmt.Sprintf("%x", md5.Sum([]byte(cred+salt)))
	q := url.Values{
		"u": {p.User}, "t": {token}, "s": {salt},
		"v": {"1.16.1"}, "c": {"medinix-ops"}, "f": {"json"},
	}
	body, err := httpGet(ctx, client, strings.TrimSuffix(p.BaseURL, "/")+"/rest/getNowPlaying.view?"+q.Encode(), "", "")
	if err != nil {
		return false, err
	}
	var resp struct {
		Subsonic struct {
			Status     string `json:"status"`
			NowPlaying struct {
				Entry json.RawMessage `json:"entry"`
			} `json:"nowPlaying"`
		} `json:"subsonic-response"`
	}
	if err := json.Unmarshal(body, &resp); err != nil || resp.Subsonic.Status != "ok" {
		return false, errors.New("navidrome response invalid or not ok")
	}
	entry := bytes.TrimSpace(resp.Subsonic.NowPlaying.Entry)
	if len(entry) == 0 || string(entry) == "null" {
		return false, nil
	}
	if entry[0] == '[' {
		var entries []json.RawMessage
		if err := json.Unmarshal(entry, &entries); err != nil {
			return false, errors.New("navidrome entry invalid")
		}
		return len(entries) > 0, nil
	}
	return true, nil // single entry object
}

func buildProbes(cfg streamConfig, client *http.Client) []probe {
	probes := make([]probe, 0, len(cfg.Probes))
	for _, p := range cfg.Probes {
		p := p
		probes = append(probes, probe{name: p.Name, check: func(ctx context.Context) (bool, error) {
			cred, err := readCredential(p.CredentialFile)
			if err != nil {
				return false, err
			}
			switch p.Kind {
			case "jellyfin":
				return probeJellyfin(ctx, client, p, cred)
			case "audiobookshelf":
				return probeAudiobookshelf(ctx, client, p, cred)
			default:
				return probeNavidrome(ctx, client, p, cred)
			}
		}})
	}
	return probes
}

// evaluateStream folds lease + probes into one state, fail-closed.
func evaluateStream(cfg streamConfig, client *http.Client, now time.Time) (streamState, []probeResult) {
	lease, leaseActive, err := readLease(cfg.LeaseFile, now)
	_ = lease
	if err != nil {
		return stateUnknown, []probeResult{{name: "lease", err: err}}
	}
	if leaseActive {
		return stateActive, []probeResult{{name: "lease", active: true}}
	}
	if len(cfg.Probes) == 0 {
		// Lease-only config: no lease means idle, that is the declared state.
		return stateIdle, nil
	}
	timeout := time.Duration(cfg.TimeoutSeconds) * time.Second
	if timeout <= 0 {
		timeout = 5 * time.Second
	}
	ctx, cancel := withTimeout(context.Background(), timeout)
	defer cancel()
	results := checkAll(ctx, buildProbes(cfg, client))
	return aggregate(results), results
}

func parseStreamFlags(args []string, allowForce bool) (configPath string, force, jsonOut bool, err error) {
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--config":
			if i+1 >= len(args) {
				return "", false, false, errors.New("--config needs a path")
			}
			i++
			configPath = args[i]
		case "--force":
			if !allowForce {
				return "", false, false, errors.New("--force is only valid for gate")
			}
			force = true
		case "--json":
			jsonOut = true
		default:
			return "", false, false, fmt.Errorf("unknown option %q", args[i])
		}
	}
	if configPath == "" {
		return "", false, false, errors.New("--config <file> is required (generated JSON)")
	}
	return configPath, force, jsonOut, nil
}

func printStreamResult(stdout io.Writer, state streamState, results []probeResult, jsonOut bool) {
	if jsonOut {
		type probeJSON struct {
			Name   string `json:"name"`
			Active bool   `json:"active"`
			Error  string `json:"error,omitempty"`
		}
		out := struct {
			State  streamState `json:"state"`
			Probes []probeJSON `json:"probes"`
		}{State: state, Probes: []probeJSON{}}
		for _, r := range results {
			pj := probeJSON{Name: r.name, Active: r.active}
			if r.err != nil {
				pj.Error = r.err.Error()
			}
			out.Probes = append(out.Probes, pj)
		}
		enc := json.NewEncoder(stdout)
		enc.SetIndent("", "  ")
		_ = enc.Encode(out)
		return
	}
	for _, r := range results {
		switch {
		case r.err != nil:
			fmt.Fprintf(stdout, "stream-check: %s unknown (%v)\n", r.name, r.err)
		case r.active:
			fmt.Fprintf(stdout, "stream-check: %s active\n", r.name)
		default:
			fmt.Fprintf(stdout, "stream-check: %s idle\n", r.name)
		}
	}
	fmt.Fprintf(stdout, "stream-check: state=%s\n", state)
}

func streamCheckCmd(args []string, stdout, stderr io.Writer) int {
	configPath, _, jsonOut, err := parseStreamFlags(args, false)
	if err != nil {
		fmt.Fprintf(stderr, "stream-check: %v\n", err)
		return exitError
	}
	cfg, err := loadStreamConfig(configPath)
	if err != nil {
		fmt.Fprintf(stderr, "stream-check: %v\n", err)
		return exitError
	}
	state, results := evaluateStream(cfg, &http.Client{}, time.Now())
	printStreamResult(stdout, state, results, jsonOut)
	switch state {
	case stateIdle:
		return exitOK
	case stateActive:
		return exitStreamActive
	default:
		return exitError
	}
}

func gateCmd(args []string, stdout, stderr io.Writer) int {
	configPath, force, jsonOut, err := parseStreamFlags(args, true)
	if err != nil {
		fmt.Fprintf(stderr, "gate: %v\n", err)
		return exitError
	}
	cfg, err := loadStreamConfig(configPath)
	if err != nil {
		// Even a broken config must not block a forced admin run, but an
		// unforced gate stays fail-closed.
		if force {
			fmt.Fprintln(stdout, "gate: forced by operator (config unreadable)")
			return exitOK
		}
		fmt.Fprintf(stderr, "gate: %v\n", err)
		return exitError
	}
	state, results := evaluateStream(cfg, &http.Client{}, time.Now())
	decision := evaluateGate(state, force)
	if jsonOut {
		printStreamResult(stdout, state, results, true)
	}
	fmt.Fprintf(stdout, "gate: %s\n", decision.reason)
	return decision.exitCode
}

func streamCmd(args []string, stdout, stderr io.Writer) int {
	if len(args) == 0 {
		fmt.Fprintln(stderr, "stream: subcommand status|lease|release required")
		return exitError
	}
	switch args[0] {
	case "status":
		return streamCheckCmd(args[1:], stdout, stderr)
	case "lease", "release":
		file, reason := "", ""
		duration := 30 * time.Minute
		rest := args[1:]
		for i := 0; i < len(rest); i++ {
			switch rest[i] {
			case "--file":
				if i+1 >= len(rest) {
					fmt.Fprintln(stderr, "stream: --file needs a path")
					return exitError
				}
				i++
				file = rest[i]
			case "--reason":
				if i+1 >= len(rest) {
					fmt.Fprintln(stderr, "stream: --reason needs a value")
					return exitError
				}
				i++
				reason = rest[i]
			case "--duration":
				if i+1 >= len(rest) {
					fmt.Fprintln(stderr, "stream: --duration needs a value")
					return exitError
				}
				i++
				d, err := time.ParseDuration(rest[i])
				if err != nil || d <= 0 || d > 24*time.Hour {
					fmt.Fprintln(stderr, "stream: --duration must be >0 and <=24h")
					return exitError
				}
				duration = d
			default:
				fmt.Fprintf(stderr, "stream: unknown option %q\n", rest[i])
				return exitError
			}
		}
		if file == "" {
			fmt.Fprintln(stderr, "stream: --file <path> is required")
			return exitError
		}
		if args[0] == "release" {
			if err := os.Remove(file); err != nil && !errors.Is(err, os.ErrNotExist) {
				fmt.Fprintln(stderr, "stream: lease not removable")
				return exitError
			}
			fmt.Fprintln(stdout, "stream: lease released")
			return exitOK
		}
		lease := streamLease{Until: time.Now().Add(duration).UTC(), Reason: reason}
		if err := writeLease(file, lease); err != nil {
			fmt.Fprintf(stderr, "stream: %v\n", err)
			return exitError
		}
		fmt.Fprintf(stdout, "stream: lease until %s\n", lease.Until.Format(time.RFC3339))
		return exitOK
	default:
		fmt.Fprintf(stderr, "stream: unknown subcommand %q (status|lease|release)\n", args[0])
		return exitError
	}
}
