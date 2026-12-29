package main

// audit-cve (issue #255c): one stdlib net/http batch POST to the OSV.dev
// querybatch API for every program with a deterministic cveId, then one
// GET /v1/vulns/{id} per distinct advisory for its CVSS vector.
//
// Why the detail GETs: querybatch returns only id + modified per vuln
// (verified against the OSV API docs 2026-12-29), so the orange/red
// split at CVSS >= 7.0 for WAN programs is impossible from the batch
// response alone. Batch stays a single POST (chunked at the documented
// 1000-query limit, next_page_token followed); details are fetched only
// for advisories that actually matched.
//
// Traffic light: green 0 = no advisory, no expired exception.
// Orange 11 = advisory but LAN-only, CVSS below threshold or unknown,
// valid exception, or program not queryable (missing cveId/version).
// Red 2 = WAN program with CVSS >= wanCvssMinFailClosed without a valid
// exception, expired/invalid exception, or any transport/parse error
// (fail-closed: an unreachable OSV is never green).

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"math"
	"net/http"
	"net/url"
	"os"
	"sort"
	"strconv"
	"strings"
	"time"
)

const defaultOSVBase = "https://api.osv.dev"

type osvQuery struct {
	Version   string `json:"version,omitempty"`
	PageToken string `json:"page_token,omitempty"`
	Package   struct {
		Name      string `json:"name,omitempty"`
		Ecosystem string `json:"ecosystem,omitempty"`
		Purl      string `json:"purl,omitempty"`
	} `json:"package"`
}

type osvBatchRequest struct {
	Queries []osvQuery `json:"queries"`
}

type osvBatchResponse struct {
	Results []struct {
		Vulns []struct {
			ID       string `json:"id"`
			Modified string `json:"modified"`
		} `json:"vulns"`
		NextPageToken string `json:"next_page_token"`
	} `json:"results"`
}

type osvVuln struct {
	ID       string   `json:"id"`
	Aliases  []string `json:"aliases"`
	Severity []struct {
		Type  string `json:"type"`
		Score string `json:"score"`
	} `json:"severity"`
}

// osvQueryFor builds the query for one program; ok=false means the
// program cannot be queried deterministically (orange blind spot).
// The github form yields two queries (version and v-prefixed tag):
// upstream tag spelling is not in the register, and a single guessed
// spelling could false-green. Batch queries are cheap; IDs dedupe.
func osvQueriesFor(p auditProgram) ([]osvQuery, bool) {
	q, ok := osvQueryFor(p)
	if !ok {
		return nil, false
	}
	if p.CveID.GitHub != "" && !strings.HasPrefix(p.Version, "v") {
		alt := q
		alt.Version = "v" + p.Version
		return []osvQuery{q, alt}, true
	}
	return []osvQuery{q}, true
}

func osvQueryFor(p auditProgram) (osvQuery, bool) {
	var q osvQuery
	if p.CveID == nil || p.Version == "" {
		return q, false
	}
	switch {
	case p.CveID.Purl != "":
		purl := p.CveID.Purl
		// Versioned purl and top-level version together are a 400.
		if strings.Contains(purl[strings.LastIndex(purl, "/")+1:], "@") {
			q.Package.Purl = purl
		} else {
			q.Package.Purl = purl + "@" + p.Version
		}
	case p.CveID.Ecosystem != "" && p.CveID.Package != "":
		q.Package.Ecosystem = p.CveID.Ecosystem
		q.Package.Name = p.CveID.Package
		q.Version = p.Version
	case p.CveID.GitHub != "":
		// OSV GIT ecosystem: repository URL as name, tag as version.
		// The register version must match the upstream tag spelling;
		// a mismatch surfaces as no-match, so prefer ecosystem/package
		// or purl in the register where one exists.
		q.Package.Ecosystem = "GIT"
		q.Package.Name = "https://github.com/" + p.CveID.GitHub
		q.Version = p.Version
	default:
		return q, false
	}
	return q, true
}

type osvClient struct {
	base   string
	client *http.Client
}

func (c osvClient) postBatch(ctx context.Context, queries []osvQuery) (osvBatchResponse, error) {
	var out osvBatchResponse
	body, err := json.Marshal(osvBatchRequest{Queries: queries})
	if err != nil {
		return out, err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost,
		strings.TrimSuffix(c.base, "/")+"/v1/querybatch", bytes.NewReader(body))
	if err != nil {
		return out, err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.client.Do(req)
	if err != nil {
		return out, fmt.Errorf("OSV querybatch unreachable: %w", err)
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, 32<<20))
	if err != nil {
		return out, err
	}
	if resp.StatusCode != http.StatusOK {
		return out, fmt.Errorf("OSV querybatch: HTTP %d", resp.StatusCode)
	}
	if err := json.Unmarshal(data, &out); err != nil {
		return out, fmt.Errorf("OSV querybatch response invalid: %w", err)
	}
	if len(out.Results) != len(queries) {
		return out, fmt.Errorf("OSV querybatch: %d results for %d queries", len(out.Results), len(queries))
	}
	return out, nil
}

func (c osvClient) getVuln(ctx context.Context, id string) (osvVuln, error) {
	var v osvVuln
	req, err := http.NewRequestWithContext(ctx, http.MethodGet,
		strings.TrimSuffix(c.base, "/")+"/v1/vulns/"+url.PathEscape(id), nil)
	if err != nil {
		return v, err
	}
	resp, err := c.client.Do(req)
	if err != nil {
		return v, fmt.Errorf("OSV vuln %s unreachable: %w", id, err)
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, 8<<20))
	if err != nil {
		return v, err
	}
	if resp.StatusCode != http.StatusOK {
		return v, fmt.Errorf("OSV vuln %s: HTTP %d", id, resp.StatusCode)
	}
	if err := json.Unmarshal(data, &v); err != nil {
		return v, fmt.Errorf("OSV vuln %s response invalid: %w", id, err)
	}
	return v, nil
}

// queryAll returns advisory IDs per program index, following pagination.
func (c osvClient) queryAll(ctx context.Context, queries []osvQuery) ([][]string, error) {
	ids := make([][]string, len(queries))
	// Chunk at the documented 1000-query batch limit.
	for start := 0; start < len(queries); start += 1000 {
		end := start + 1000
		if end > len(queries) {
			end = len(queries)
		}
		pending := append([]osvQuery(nil), queries[start:end]...)
		pendingIdx := make([]int, len(pending))
		for i := range pending {
			pendingIdx[i] = start + i
		}
		for page := 0; len(pending) > 0; page++ {
			if page > 10 {
				return nil, fmt.Errorf("OSV querybatch: pagination did not terminate")
			}
			resp, err := c.postBatch(ctx, pending)
			if err != nil {
				return nil, err
			}
			var next []osvQuery
			var nextIdx []int
			for i, res := range resp.Results {
				for _, v := range res.Vulns {
					ids[pendingIdx[i]] = append(ids[pendingIdx[i]], v.ID)
				}
				if res.NextPageToken != "" {
					q := pending[i]
					q.PageToken = res.NextPageToken
					next = append(next, q)
					nextIdx = append(nextIdx, pendingIdx[i])
				}
			}
			pending, pendingIdx = next, nextIdx
		}
	}
	return ids, nil
}

func runAuditCVE(ctx context.Context, in auditInput, osv osvClient, today time.Time) auditReport {
	report := auditReport{SchemaVersion: 1, Command: "audit-cve", Level: "green", Checked: len(in.Programs)}
	excFindings, valid := validateExceptions(in.Exceptions, today)
	for _, f := range excFindings {
		report.add(f)
	}
	if len(in.Programs) == 0 {
		report.add(auditFinding{Level: "red", Detail: "ratchet view contains no programs (generation broken, fail-closed)"})
		report.finish()
		return report
	}

	var queries []osvQuery
	var queryPrograms []auditProgram
	for _, p := range in.Programs {
		qs, ok := osvQueriesFor(p)
		if !ok {
			report.add(auditFinding{Level: "orange", Program: p.Name,
				Detail: fmt.Sprintf("%s %s not CVE-queryable: register has no cveId (purl/ecosystem+package/github) or no version", p.Name, p.Version)})
			continue
		}
		for _, q := range qs {
			queries = append(queries, q)
			queryPrograms = append(queryPrograms, p)
		}
	}

	if len(queries) > 0 {
		ids, err := osv.queryAll(ctx, queries)
		if err != nil {
			report.add(auditFinding{Level: "red", Detail: err.Error() + " (fail-closed, not green)"})
			report.finish()
			return report
		}
		// One detail GET per distinct advisory ID.
		details := map[string]osvVuln{}
		detailErr := map[string]error{}
		seen := map[string]bool{}
		var distinct []string
		for _, list := range ids {
			for _, id := range list {
				if !seen[id] {
					seen[id] = true
					distinct = append(distinct, id)
				}
			}
		}
		sort.Strings(distinct)
		for _, id := range distinct {
			v, err := osv.getVuln(ctx, id)
			if err != nil {
				detailErr[id] = err
			} else {
				details[id] = v
			}
		}
		reported := map[string]bool{}
		for i, p := range queryPrograms {
			for _, id := range ids[i] {
				if reported[p.Name+"\x00"+id] {
					continue // github form queried two tag spellings
				}
				reported[p.Name+"\x00"+id] = true
				if err := detailErr[id]; err != nil {
					report.add(auditFinding{Level: "red", Program: p.Name, Advisory: id,
						Detail: fmt.Sprintf("%s %s: advisory %s matched but severity lookup failed: %v (fail-closed)", p.Name, p.Version, id, err)})
					continue
				}
				v := details[id]
				cvss, hasCvss := vulnCVSS(v)
				f := auditFinding{Program: p.Name, Advisory: id, Aliases: v.Aliases}
				if hasCvss {
					f.Cvss = &cvss
				}
				cvssText := "CVSS unknown"
				if hasCvss {
					cvssText = fmt.Sprintf("CVSS %.1f", cvss)
				}
				switch {
				case p.Wan && hasCvss && cvss >= in.WanCvssMinFailClosed:
					if e := exceptionFor(valid, p.Name, id, v.Aliases); e != nil {
						f.Level = "orange"
						f.Detail = fmt.Sprintf("%s %s (WAN): %s %s, covered by exception until %s (owner %s)", p.Name, p.Version, id, cvssText, e.Ablauf, e.Owner)
					} else {
						f.Level = "red"
						f.Detail = fmt.Sprintf("%s %s (WAN): %s %s >= %.1f without valid exception", p.Name, p.Version, id, cvssText, in.WanCvssMinFailClosed)
					}
				case p.Wan:
					f.Level = "orange"
					f.Detail = fmt.Sprintf("%s %s (WAN): %s %s below %.1f or unknown, visible warning", p.Name, p.Version, id, cvssText, in.WanCvssMinFailClosed)
				default:
					f.Level = "orange"
					f.Detail = fmt.Sprintf("%s %s (LAN-only): %s %s, visible warning, service keeps running", p.Name, p.Version, id, cvssText)
				}
				report.add(f)
			}
		}
	}
	report.finish()
	return report
}

func auditCVECmd(args []string, stdout, stderr io.Writer) int {
	flags, err := parseAuditFlags("audit-cve", args, "--osv-url")
	if err != nil {
		fmt.Fprintln(stderr, err)
		return exitError
	}
	in, err := loadAuditInput(flags.ratchet)
	if err != nil {
		fmt.Fprintf(stderr, "audit-cve: %v\n", err)
		return exitError
	}
	base := flags.rest["--osv-url"]
	if base == "" {
		base = defaultOSVBase
	}
	client := &http.Client{Timeout: 60 * time.Second}
	ctx, cancel := context.WithTimeout(context.Background(), 120*time.Second)
	defer cancel()
	report := runAuditCVE(ctx, in, osvClient{base: base, client: client}, time.Now())
	code := emitReport(report, flags.jsonOut, stdout)
	if flags.notify {
		if err := notifyReport(report, client, os.Getenv("MEDINIX_AUDIT_NOTIFY_URL")); err != nil {
			fmt.Fprintf(stderr, "audit-cve: %v\n", err)
			return exitError
		}
	}
	return code
}

// vulnCVSS extracts the highest CVSS base score from an OSV record.
// OSV severity entries carry vectors, not numeric scores, for
// CVSS_V2/CVSS_V3; CVSS_V4 vectors are not scored here (unknown ->
// orange, never silently green) until a tested v4 scorer exists.
func vulnCVSS(v osvVuln) (float64, bool) {
	best, ok := 0.0, false
	for _, s := range v.Severity {
		var score float64
		var err error
		switch s.Type {
		case "CVSS_V3":
			score, err = cvss3BaseScore(s.Score)
		case "CVSS_V2":
			score, err = cvss2BaseScore(s.Score)
		default:
			continue
		}
		if err == nil && (!ok || score > best) {
			best, ok = score, true
		}
	}
	return best, ok
}

func parseVector(vector string) map[string]string {
	m := map[string]string{}
	for _, part := range strings.Split(vector, "/") {
		if k, v, found := strings.Cut(part, ":"); found {
			m[k] = v
		}
	}
	return m
}

// cvss3BaseScore implements the CVSS 3.1 base-score formula (FIRST spec).
func cvss3BaseScore(vector string) (float64, error) {
	m := parseVector(vector)
	get := func(k string, table map[string]float64) (float64, error) {
		v, ok := table[m[k]]
		if !ok {
			return 0, fmt.Errorf("CVSS vector %q: bad %s", vector, k)
		}
		return v, nil
	}
	av, err := get("AV", map[string]float64{"N": 0.85, "A": 0.62, "L": 0.55, "P": 0.2})
	if err != nil {
		return 0, err
	}
	ac, err := get("AC", map[string]float64{"L": 0.77, "H": 0.44})
	if err != nil {
		return 0, err
	}
	scope := m["S"]
	if scope != "U" && scope != "C" {
		return 0, fmt.Errorf("CVSS vector %q: bad S", vector)
	}
	prTable := map[string]float64{"N": 0.85, "L": 0.62, "H": 0.27}
	if scope == "C" {
		prTable = map[string]float64{"N": 0.85, "L": 0.68, "H": 0.5}
	}
	pr, err := get("PR", prTable)
	if err != nil {
		return 0, err
	}
	ui, err := get("UI", map[string]float64{"N": 0.85, "R": 0.62})
	if err != nil {
		return 0, err
	}
	impactVal := map[string]float64{"N": 0, "L": 0.22, "H": 0.56}
	c, err := get("C", impactVal)
	if err != nil {
		return 0, err
	}
	i, err := get("I", impactVal)
	if err != nil {
		return 0, err
	}
	a, err := get("A", impactVal)
	if err != nil {
		return 0, err
	}
	iscBase := 1 - (1-c)*(1-i)*(1-a)
	var impact float64
	if scope == "U" {
		impact = 6.42 * iscBase
	} else {
		// CVSS 3.1 changed-scope ISC (FIRST spec section 7.1).
		impact = 7.52*(iscBase-0.029) - 3.25*math.Pow(iscBase*0.9731-0.02, 13)
	}
	exploitability := 8.22 * av * ac * pr * ui
	if impact <= 0 {
		return 0, nil
	}
	var raw float64
	if scope == "U" {
		raw = math.Min(impact+exploitability, 10)
	} else {
		raw = math.Min(1.08*(impact+exploitability), 10)
	}
	// CVSS 3.1 round-up to one decimal (Appendix A integer arithmetic).
	return math.Ceil(raw*10-1e-9) / 10, nil
}

// cvss2BaseScore implements the CVSS 2.0 base-score formula.
func cvss2BaseScore(vector string) (float64, error) {
	m := parseVector(vector)
	get := func(k string, table map[string]float64) (float64, error) {
		v, ok := table[m[k]]
		if !ok {
			return 0, fmt.Errorf("CVSS vector %q: bad %s", vector, k)
		}
		return v, nil
	}
	av, err := get("AV", map[string]float64{"L": 0.395, "A": 0.646, "N": 1.0})
	if err != nil {
		return 0, err
	}
	ac, err := get("AC", map[string]float64{"H": 0.35, "M": 0.61, "L": 0.71})
	if err != nil {
		return 0, err
	}
	au, err := get("Au", map[string]float64{"M": 0.45, "S": 0.56, "N": 0.704})
	if err != nil {
		return 0, err
	}
	impactVal := map[string]float64{"N": 0, "P": 0.275, "C": 0.66}
	c, err := get("C", impactVal)
	if err != nil {
		return 0, err
	}
	i, err := get("I", impactVal)
	if err != nil {
		return 0, err
	}
	a, err := get("A", impactVal)
	if err != nil {
		return 0, err
	}
	impact := 10.41 * (1 - (1-c)*(1-i)*(1-a))
	exploitability := 20 * av * ac * au
	f := 0.0
	if impact != 0 {
		f = 1.176
	}
	raw := ((0.6 * impact) + (0.4 * exploitability) - 1.5) * f
	if raw < 0 {
		raw = 0
	}
	// One decimal, half-up via strconv to avoid float noise.
	s := strconv.FormatFloat(raw, 'f', 1, 64)
	return strconv.ParseFloat(s, 64)
}
