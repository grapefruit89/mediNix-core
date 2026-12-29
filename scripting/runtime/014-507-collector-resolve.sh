#!/usr/bin/env bash
# origin: 5-medinix-core/50-foundation/507-observability-baseline.nix:212-266 (Inventur S014, main e0f8948; extrahiert #248 Phase 2)
# purpose: Journal-Collector per DNS-SD aufloesen
# invocation: systemd ExecStart (journal-upload)
# contract: Env: MEDINIX_SERVICE_TYPE, MEDINIX_DOMAIN, MEDINIX_CA_FILE; Args/Exit wie bisher
# used-by: 5-medinix-core/50-foundation/507-observability-baseline.nix:280 (ExecStart); Unit: systemd.services.systemd-journal-upload.serviceConfig = {
# issue: #248
# status: active
set -euo pipefail
service_type="$MEDINIX_SERVICE_TYPE"
domain="$MEDINIX_DOMAIN"
ca="$MEDINIX_CA_FILE"
ptr="$service_type.$domain"
dropin_dir="/run/systemd/journal-upload.conf.d"
dropin="$dropin_dir/10-medinix-collector.conf"
instances="$(resolvectl query --cache=no --type=PTR "$ptr" 2>/dev/null | awk '$2 == "IN" && $3 == "PTR" { print $4 }' | sort -u || true)"
chosen=""
cert_args=(--cacert "$ca")
mapfile -t instance_list <<< "$instances"
for instance in "${instance_list[@]}"; do
  if [ -z "$instance" ]; then
    continue
  fi
  srv="$(resolvectl query --cache=no --type=SRV "$instance" 2>/dev/null | awk '$2 == "IN" && $3 == "SRV" { print $6, $7 }' | head -n 1 || true)"
  if [ -z "$srv" ]; then
    continue
  fi
  port="${srv%% *}"
  target="${srv#* }"
  target="${target%.}"
  if [ -z "$port" ] || [ -z "$target" ]; then
    continue
  fi
  url="https://$target:$port/insert/journald"
  if curl --silent --show-error --fail --max-time 4 "${cert_args[@]}" "https://$target:$port/health" >/dev/null 2>&1; then
    chosen="$url"
    break
  fi
done
if [ -z "$chosen" ]; then
  echo "collector-discovery: no verified candidate; keeping last target"
  exit 0
fi
desired="$(printf '[Upload]\nURL=%s\n' "$chosen")"
if [ -f "$dropin" ] && [ "$(cat "$dropin")" = "$desired" ]; then
  echo "collector-discovery: unchanged $chosen"
  exit 0
fi
printf '%s\n' "$desired" > "$dropin"
chmod 0644 "$dropin"
systemctl restart systemd-journal-upload.service
echo "collector-discovery: using $chosen"
