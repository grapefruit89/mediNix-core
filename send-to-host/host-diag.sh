#!/usr/bin/env bash
# ---
# id: "host-diag"
# title: "Q958 Live-Diagnose: UID-Drift und VPN-Leak-Test"
# domain: 50
# folder: "send-to-host"
# status: active
# kind: tooling
# complexity: 2
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000, ADR-0011
# ---
# send-to-host/host-diag.sh — was nur auf dem Host selbst messbar ist.
#
#   host-diag.sh uid-check      Ist vs. Soll der UIDs/GID (aendert nichts)
#   host-diag.sh uid-apply      UIDs/GID an die Config angleichen (root, einmalig)
#   host-diag.sh vpn-leak-test  echter Egress-/DNS-Leak-Test fuer SABnzbd (root)
#
# Aufruf lokal:   ssh q958 'sudo -n bash -s -- uid-check' < send-to-host/host-diag.sh
# Aufruf remote:  sudo bash host-diag.sh vpn-leak-test wg-medinix
#
# Soll-Werte: 5-medinix-core/50-core/500-framework.nix (Port = UID = Nummer x 10,
# GID media = 5000). Bei Aenderungen dort auch die Tabelle hier nachziehen.
set -uo pipefail

GID_MEDIA=5000

declare -A UID_OF=(
	[sonarr]=5320
	[radarr]=5330
	[readarr]=5340
	[lidarr]=5350
	[prowlarr]=5360
	[sabnzbd]=5410
	[jellyfin]=5510
	[audiobookshelf]=5520
	[navidrome]=5530
)
SVCS=("${!UID_OF[@]}")

# ── uid-check ───────────────────────────────────────────────────────────────
uid_check() {
	local drift=0 u cur st gc
	printf "  %-16s %-8s %-8s %s\n" "Dienst" "Ist" "Soll" "Status"
	for u in $(printf '%s\n' "${!UID_OF[@]}" | sort); do
		cur=$(id -u "$u" 2>/dev/null || echo "-")
		if [ "$cur" = "${UID_OF[$u]}" ]; then st="ok"; else
			st="AENDERN"
			drift=1
		fi
		printf "  %-16s %-8s %-8s %s\n" "$u" "$cur" "${UID_OF[$u]}" "$st"
	done
	gc=$(getent group media | cut -d: -f3 2>/dev/null || echo "-")
	if [ "$gc" = "$GID_MEDIA" ]; then
		echo "  media-gid $gc  ok"
	else
		echo "  media-gid $gc -> $GID_MEDIA  AENDERN"
		drift=1
	fi
	if [ "$drift" = 0 ]; then
		echo "  => alles auf Soll, keine Migration noetig."
	else
		echo "  => Abweichung. 'uid-apply' bringt es in Ordnung."
	fi
	return "$drift"
}

# ── uid-apply ───────────────────────────────────────────────────────────────
uid_apply() {
	if [ "$(id -u)" != 0 ]; then
		echo "uid-apply braucht root — mit sudo aufrufen." >&2
		return 1
	fi
	local u d
	echo "1/5 Dienste stoppen ..."
	systemctl stop "${SVCS[@]}" 2>/dev/null || true
	sleep 3
	echo "2/5 Gruppe media -> $GID_MEDIA"
	groupmod -g "$GID_MEDIA" media 2>/dev/null || groupadd -g "$GID_MEDIA" media
	echo "3/5 Benutzer umnummerieren"
	for u in "${!UID_OF[@]}"; do
		if id "$u" >/dev/null 2>&1; then
			usermod -u "${UID_OF[$u]}" "$u" && echo "     $u -> ${UID_OF[$u]}"
		fi
	done
	echo "4/5 State-Verzeichnisse uebereignen (chown)"
	for u in "${!UID_OF[@]}"; do
		for d in "/var/lib/$u" "/var/lib/$u-${UID_OF[$u]}" "/var/cache/$u" "/var/cache/$u-${UID_OF[$u]}"; do
			[ -d "$d" ] && chown -R "${UID_OF[$u]}":media "$d" && echo "     $d"
		done
	done
	[ -d /data ] && chgrp -R media /data && echo "     /data -> Gruppe media"
	echo "5/5 Dienste starten ..."
	systemctl start "${SVCS[@]}"
	sleep 5
	echo ""
	echo "Kontrolle:"
	uid_check || true
}

# ── vpn-leak-test ───────────────────────────────────────────────────────────
vpn_leak_test() {
	local iface="${1:-wg-medinix}"
	local sab="sabnzbd"
	local leak=0

	if [ "$(id -u)" != 0 ]; then
		echo "vpn-leak-test braucht root — mit sudo aufrufen." >&2
		return 1
	fi

	sab() { sudo -u "$sab" "$@"; }

	echo "== 1. SABnzbd-UID (muss 5410 sein) =="
	id "$sab"

	echo "== 2. nftables Kill-Switch (Tabelle medinix_vpn_filter) =="
	nft list table inet medinix_vpn_filter 2>/dev/null || echo "  FEHLT!"

	echo "== 3. Policy-Routing (Tabelle 51820 / UID 5410) =="
	ip rule show | grep 5410 || echo "  keine rule fuer UID 5410"
	ip route show table 51820 || echo "  Routing-Tabelle 51820 ist leer"

	echo "== 4. VPN OBEN -> Traffic (sollte VPN-IP zeigen) =="
	sab curl -s --max-time 8 https://ipv4.icanhazip.com && echo || echo "  kein Traffic (VPN unten?)"

	echo "== 5. DNS-Aufloesung SABnzbd =="
	sab getent hosts example.com || echo "  keine DNS-Aufloesung"

	echo
	echo "== 6. VPN RUNTER: 'sudo ip link set $iface down' -- dann Enter druecken =="
	read -r _

	echo "== 7. VPN UNTEN -> NICHTS darf raus =="
	if sab curl -s --max-time 8 https://ipv4.icanhazip.com; then
		echo "  !!! LEAK: Traffic fliesst trotz downed VPN !!!"
		leak=1
	else
		echo "  OK: fail-closed, kein Byte raus"
	fi

	echo "== 8. Drop-Zaehler =="
	nft list table inet medinix_vpn_filter 2>/dev/null | grep -A1 drop || echo "  keine Drop-Zaehler gefunden"

	echo "== 9. DNS unten -> darf nicht aufloesen =="
	if sab getent hosts example.com; then
		echo "  !!! DNS-LEAK: DNS loest bei downed VPN auf !!!"
		leak=1
	else
		echo "  OK: DNS auch blockiert"
	fi

	return "$leak"
}

case "${1:-}" in
	uid-check) uid_check ;;
	uid-apply) uid_apply ;;
	vpn-leak-test) shift; vpn_leak_test "$@" ;;
	*)
		echo "Aufruf: $0 {uid-check|uid-apply|vpn-leak-test [interface]}"
		echo "  uid-check      Ist vs. Soll der UIDs/GID (aendert nichts)"
		echo "  uid-apply      Migration ausfuehren (root)"
		echo "  vpn-leak-test  Egress-/DNS-Leak-Test (root, interaktiv)"
		exit 2
		;;
esac
