package main

// Doctor pilot (issue #99): read-only Soll/Ist comparison.
//
// The Soll state is a generated JSON view of the manifest (one derivation
// step SSO -> view, written by 50-foundation/510-doctor.nix). The doctor
// never writes, never reads secret values and knows no app by name: it
// only compares declared facts (state dir, mode, loopback port) against
// the running machine and reports findings as deterministic JSON.

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"os"
	"sort"
	"time"
)

type doctorService struct {
	Name       string `json:"name"`
	Num        int    `json:"num"`
	Unit       string `json:"unit"`
	StateDir   string `json:"stateDir"`
	StateMode  string `json:"stateMode"`
	Port       int    `json:"port"`
	WanAllowed bool   `json:"wanAllowed"`
}

type doctorSoll struct {
	SchemaVersion int             `json:"schemaVersion"`
	Services      []doctorService `json:"services"`
}

type doctorFinding struct {
	ID            string `json:"id"`
	Service       string `json:"service"`
	Severity      string `json:"severity"`
	Soll          string `json:"soll"`
	Ist           string `json:"ist"`
	NextStep      string `json:"nextStep"`
	EvidenceLevel string `json:"evidenceLevel"`
}

type doctorReport struct {
	SchemaVersion int             `json:"schemaVersion"`
	OK            bool            `json:"ok"`
	Checked       int             `json:"checked"`
	Findings      []doctorFinding `json:"findings"`
}

// Probes are injectable for tests; production probes are read-only.
type doctorProbes struct {
	stat     func(path string) (os.FileInfo, error)
	dialPort func(port int) error
}

func defaultProbes() doctorProbes {
	return doctorProbes{
		stat: os.Stat,
		dialPort: func(port int) error {
			conn, err := net.DialTimeout("tcp", fmt.Sprintf("127.0.0.1:%d", port), 2*time.Second)
			if err != nil {
				return err
			}
			return conn.Close()
		},
	}
}

func runDoctor(soll doctorSoll, probes doctorProbes) doctorReport {
	services := append([]doctorService(nil), soll.Services...)
	sort.Slice(services, func(i, j int) bool {
		if services[i].Num != services[j].Num {
			return services[i].Num < services[j].Num
		}
		return services[i].Name < services[j].Name
	})
	report := doctorReport{SchemaVersion: 1, OK: true, Checked: len(services), Findings: []doctorFinding{}}
	add := func(s doctorService, id, sollV, istV, next string) {
		report.OK = false
		report.Findings = append(report.Findings, doctorFinding{
			ID: id, Service: s.Name, Severity: "error",
			Soll: sollV, Ist: istV, NextStep: next, EvidenceLevel: "host",
		})
	}
	// Code-against-code validation (issue #107): the Soll view itself must
	// be consistent before it is compared against the machine.
	seenName := map[string]bool{}
	seenNum := map[int]bool{}
	for _, s := range services {
		if s.Name == "" || seenName[s.Name] {
			add(s, "duplicate-name", "unique non-empty name", s.Name,
				"Manifest: Dienstname eindeutig deklarieren, Soll-JSON neu generieren")
		}
		seenName[s.Name] = true
		if s.Num <= 0 || seenNum[s.Num] {
			add(s, "duplicate-num", "unique num > 0", fmt.Sprint(s.Num),
				"Manifest/Registry: Nummer eindeutig deklarieren, Soll-JSON neu generieren")
		}
		seenNum[s.Num] = true
		if s.WanAllowed && (s.Num < 551 || s.Num > 559) {
			add(s, "wan-outside-core", "wanAllowed only in 55-core (551-559)", fmt.Sprint(s.Num),
				"wanAllowed entfernen oder Dienst nach 55-core verlegen (WAN-Policy)")
		}
		if s.Port < 0 || s.Port > 65535 {
			add(s, "port-invalid", "0-65535", fmt.Sprint(s.Port),
				"Ableitung im Framework pruefen, Soll-JSON neu generieren")
		}
		if s.StateMode != "" && !validStateMode(s.StateMode) {
			add(s, "state-mode-invalid", "octal mode like 0700", s.StateMode,
				"StateMode im Manifest korrigieren, Soll-JSON neu generieren")
		}
	}
	for _, s := range services {
		if s.StateDir != "" {
			info, err := probes.stat(s.StateDir)
			switch {
			case err != nil:
				add(s, "state-dir-missing", s.StateDir, "missing",
					"Unit starten oder StateDirectory per tmpfiles anlegen, dann doctor erneut laufen lassen")
			case !info.IsDir():
				add(s, "state-dir-not-dir", s.StateDir, "not a directory",
					"Pfad pruefen, fremde Datei entfernen, dann doctor erneut laufen lassen")
			case s.StateMode != "" && fmt.Sprintf("%04o", info.Mode().Perm()) != s.StateMode:
				add(s, "state-dir-mode", s.StateMode, fmt.Sprintf("%04o", info.Mode().Perm()),
					"Rechte auf Soll-Modus setzen (chmod), Ursache in Unit/tmpfiles fixen")
			}
		}
		if s.Port > 0 {
			if err := probes.dialPort(s.Port); err != nil {
				add(s, "port-not-listening", fmt.Sprintf("127.0.0.1:%d", s.Port), "connection failed",
					"Unit-Status und Journal pruefen (systemctl status "+s.Unit+")")
			}
		}
	}
	return report
}

func validStateMode(mode string) bool {
	if len(mode) != 4 || mode[0] != '0' {
		return false
	}
	for _, c := range mode[1:] {
		if c < '0' || c > '7' {
			return false
		}
	}
	return true
}

func doctorCmd(args []string, stdout, stderr io.Writer) int {
	sollPath := ""
	jsonOut := false
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--json":
			jsonOut = true
		case "--soll":
			if i+1 >= len(args) {
				fmt.Fprintln(stderr, "doctor: --soll braucht einen Pfad")
				return exitError
			}
			i++
			sollPath = args[i]
		default:
			fmt.Fprintf(stderr, "doctor: unbekannte Option %q\n", args[i])
			return exitError
		}
	}
	if sollPath == "" {
		fmt.Fprintln(stderr, "doctor: --soll <datei> ist Pflicht (generierte Soll-JSON aus dem Manifest)")
		return exitError
	}
	data, err := os.ReadFile(sollPath)
	if err != nil {
		fmt.Fprintf(stderr, "doctor: Soll-Datei nicht lesbar: %v\n", err)
		return exitError
	}
	var soll doctorSoll
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&soll); err != nil || dec.More() {
		fmt.Fprintf(stderr, "doctor: Soll-JSON ungueltig: %v\n", err)
		return exitError
	}
	if soll.SchemaVersion != 1 {
		fmt.Fprintf(stderr, "doctor: schemaVersion %d nicht unterstuetzt (erwartet 1)\n", soll.SchemaVersion)
		return exitError
	}
	report := runDoctor(soll, defaultProbes())
	if jsonOut {
		enc := json.NewEncoder(stdout)
		enc.SetIndent("", "  ")
		if err := enc.Encode(report); err != nil {
			return exitError
		}
	} else if report.OK {
		fmt.Fprintf(stdout, "doctor: OK, %d Dienste geprueft, keine Befunde\n", report.Checked)
	} else {
		for _, f := range report.Findings {
			fmt.Fprintf(stdout, "doctor: %s %s soll=%s ist=%s -> %s\n", f.Service, f.ID, f.Soll, f.Ist, f.NextStep)
		}
	}
	if !report.OK {
		return exitError
	}
	return exitOK
}
