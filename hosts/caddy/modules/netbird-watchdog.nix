{ pkgs, ... }:

# The netbird-client container on caddy sometimes drops its Management and
# Signal streams and never reconnects on its own (the peer shows as offline
# in the dashboard and every *.p.marceloborges.dev stops answering over the
# mesh). Restarting the client and then caddy (caddy shares its netns)
# brings the mesh back. Poll every 2 minutes and log the repair.
let
  check = pkgs.writeShellScript "netbird-mesh-watchdog" ''
    set -u
    PATH=${pkgs.docker}/bin:${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin
    status="$(docker exec netbird-client netbird status 2>&1 || true)"
    if printf '%s\n' "$status" | grep -q "Management: Connected"; then
      exit 0
    fi
    echo "netbird-client management down; restarting netbird-client and caddy"
    docker restart netbird-client
    sleep 12
    docker restart caddy
  '';
in
{
  systemd.services.netbird-mesh-watchdog = {
    description = "Restart netbird-client and caddy when the mesh connection drops";
    path = [
      pkgs.docker
      pkgs.coreutils
      pkgs.gnugrep
    ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = check;
    };
  };

  systemd.timers.netbird-mesh-watchdog = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "2min";
      OnUnitActiveSec = "2min";
      AccuracySec = "30s";
    };
  };
}
