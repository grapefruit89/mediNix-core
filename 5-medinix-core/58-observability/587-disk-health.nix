# ---
# id: "disk-health"
# kind: module
# num: 587
# title: "SMART Physical Drive Health & Failure Alerts (smartd)"
# status: active
# anchors: ["site-reliability-engineering", "andon"]
# upstream: "intern"
# provides: ["disk-health"]
# ---
# Monitors physical drive health (smartd with '-n standby,q' to avoid wakeups)
# and sends urgent push notifications via ntfy on impending drive failures.
# (Spindown timeout and standby power-event logging reside in 570-storage.nix).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.diskHealth;
  svc = config.medinix;
  ntfySock = (config.medinix.manifest.ntfy or { udsPath = "/run/ntfy/ntfy.sock"; }).udsPath;

  # Alert script executed by smartd on failure (-M exec ...)
  smartdAlertScript = pkgs.writeShellScript "smartd-ntfy-alert" ''
    set -eu
    DEV="''${SMARTD_DEVICESTRING:-unknown device}"
    MSG="''${SMARTD_MESSAGE:-SMART health warning}"
    HOST="$(hostname 2>/dev/null || echo "mediNix")"
    ALERT_TEXT="SMART Warning on $HOST ($DEV): $MSG"

    echo "$ALERT_TEXT" >&2

    ${lib.optionalString cfg.notifyNtfy ''
      ${pkgs.curl}/bin/curl -s --unix-socket "${ntfySock}" -d "$ALERT_TEXT" \
        -H "Title: SMART Disk Warning" \
        -H "Priority: urgent" \
        -H "Tags: warning,harddrive" \
        "http://localhost/alerts" || true
    ''}
  '';

  standbyOpt = if cfg.spindownPreservation then "-n standby,q" else "";
  alertOpt = "-m root -M exec ${smartdAlertScript}";
  smartdOpts = lib.concatStringsSep " " (
    lib.filter (s: s != "") [
      "-a"
      "-o on"
      "-S on"
      standbyOpt
      alertOpt
    ]
  );
in
{
  # _8 observability
  config = lib.mkIf (svc.enable && cfg.enable) {
    services.smartd = {
      enable = true;
      autodetect = cfg.devices == [ "DEVICESCAN" ];
      devices = map (dev: {
        device = dev;
        options = smartdOpts;
      }) cfg.devices;
      notifications = {
        mail.enable = false;
        wall.enable = false;
      };
    };
  };
}
