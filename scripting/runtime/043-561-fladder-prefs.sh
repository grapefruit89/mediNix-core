#!/usr/bin/env bash
# origin: 5-medinix-core/56-player/561-player.nix:302-314 (Inventur S043, main e0f8948; extrahiert #248 Phase 2)
# purpose: Fladder-Shared-Preferences vorbelegen
# invocation: system.activationScripts.text
# contract: Env: MEDINIX_PLAYER_USER, MEDINIX_COREUTILS, MEDINIX_JQ
# used-by: 5-medinix-core/56-player/561-player.nix:302 (system.activationScripts.text); Unit: systemd.tmpfiles.rules = [
# issue: #248
# status: active
p=/home/"$MEDINIX_PLAYER_USER"/.local/share/nl.jknaapen.fladder/shared_preferences.json
if [ -f "$p" ]; then
  tmp=$("$MEDINIX_COREUTILS"/bin/mktemp)
  if "$MEDINIX_JQ"/bin/jq '
    .["flutter.clientSettings"]
    |= (fromjson | .forceLeanBackMode = true | .useTVExpandedLayout = true | tojson)
  ' "$p" > "$tmp" && [ -s "$tmp" ]; then
    "$MEDINIX_COREUTILS"/bin/install -o "$MEDINIX_PLAYER_USER" -g users -m 0640 "$tmp" "$p"
  fi
  "$MEDINIX_COREUTILS"/bin/rm -f "$tmp"
fi
