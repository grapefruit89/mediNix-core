#!/usr/bin/env bash
# origin: 5-medinix-core/51-access/516-crowdsec.nix:148-184 (Inventur S026, main e0f8948; extrahiert #248 Phase 2)
# purpose: CrowdSec-Bouncer-Registrierung (API-Key 0400)
# invocation: systemd ExecStart
# contract: Env: MEDINIX_CSCLI, MEDINIX_CSCLI_LOCAL_CONFIG, MEDINIX_JQ; CREDENTIALS_DIRECTORY wie bisher
# used-by: 5-medinix-core/51-access/516-crowdsec.nix:453 (ExecStart); 5-medinix-core/51-access/516-crowdsec.nix:554
# issue: #248
# status: active
set -eu
key_file=/var/lib/crowdsec-firewall-bouncer-register/api-key.cred
log=/var/lib/crowdsec-firewall-bouncer-register/register.log
rm -f "$log"
cscli_local="${MEDINIX_CSCLI} -c ${MEDINIX_CSCLI_LOCAL_CONFIG}"

if ! bouncers_json="$($cscli_local bouncers list --output json 2>&1)"; then
  {
    echo "CrowdSec LAPI not reachable for bouncer registration:"
    echo "$bouncers_json"
  } >"$log" 2>&1 || true
  chmod 0644 "$log" || true
  exit 1
fi

if printf '%s' "$bouncers_json" | "$MEDINIX_JQ"/bin/jq -e -- \
  'any(.[]; .name == "mediNix-firewall-bouncer")' >/dev/null; then
  if [ -f "$key_file" ]; then
    exit 0
  fi
  $cscli_local bouncers delete mediNix-firewall-bouncer || true
else
  rm -f "$key_file"
fi

if ! $cscli_local bouncers add --output raw -- mediNix-firewall-bouncer >"$key_file" 2>&1; then
  {
    echo "Failed to register bouncer:"
    cat "$key_file"
  } >"$log" 2>&1 || true
  chmod 0644 "$log" || true
  rm -f "$key_file"
  exit 1
fi
chmod 0440 "$key_file" || true
