# Mac Mini - macOS system
{
  self,
  pkgs,
  user,
  homeDirectory,
  system,
  hostname,
  ...
}:
{
  imports = [
    ../../nix-darwin/profiles/base.nix
    ./vm-clipboard-sync.nix
    ./mlx-lm-server.nix
    ./mlx-lm-priority-proxy.nix
    ./mlx-vision-ondemand.nix
    # Dedicated Hindsight extraction server (:8085) REMOVED 2026-12-08:
    # extraction is remote (deepseek via OpenRouter) since 2026-11-14, but
    # this module kept re-arming a resident second Qwen3.5-9B (~5.5 GB
    # wired) at every rebuild, squeezing the vision backend into Metal-OOM.
    # To re-add the local fallback: re-import ./mlx-hindsight-server.nix
    # and point HINDSIGHT_API_LLM_BASE_URL at 127.0.0.1:8085 (recipe in the
    # local-llm-server skill).
    # LAN bridge exposing the local-models pause state to HA (:8086)
    ./mlx-local-models-bridge.nix
    # Firecrawl Local (:3002) local web_extract backend, no cloud key
    ./firecrawl-local.nix
    # Hindsight memory daemon (profile hermes, pg0 hindsight-embed-hermes)
    ./hindsight-daemon.nix
    # Immich ML server (:3003), called by the TrueNAS Immich app
    ./immich-ml.nix

    # Hindsight control plane web UI (:19177), loopback only
    ./hindsight-control-plane.nix
    # Nightly pg_dump of the Hindsight pg0 DB (03:30, rotate 7 / 16GB)
    ./hindsight-backup.nix
    ./hermes-skew-restart.nix
    # Google Workspace CLI (gws) - admin tooling
    ./googleworkspace.cli.nix
    # Jellyfin media server (native build: VideoToolbox transcoding; media
    # over NFS from the TrueNAS pool)
    ./jellyfin.nix
    # DateCreated fixer for the NFS media tree (5 min, replaces the Hermes cron)
    ./jellyfin-dates.nix
    # Keep the nas-media autofs mount resident: an idle unmount hands library
    # scans an empty directory and they purge the libraries (2026-12-28 x2)
    ./nas-media-keepalive.nix
    # Vigia da caixa Gmail (poll de 20 s sobre history.list, fila + triagem)
    ./gmail-watch.nix
    # Chromium dedicado ao Hermes (CDP :9222, perfil ~/.chrome-hermes)
    ./chromium-hermes.nix
    ./sabnzbd.nix
    # newsyslog rotation for the netbird daemon logs (stdout grew to 3.3 GB)
    ./netbird-log.nix
    # Keep macOS Accessibility / Automation grants alive across rebuilds
    # (tool-runner python moves on every Hermes toolchain update)
    ./tcc-accessibility.nix
    # Life dashboard: web app para o telemóvel (plugin life-dashboard)
    ./life-dashboard-web.nix
  ];

  # Host-specific configuration
  # (Most config comes from nix-darwin/profiles/base.nix)

  # Automatic login at boot, so the user LaunchAgents (Hermes gateway, MLX
  # proxies, Hindsight) come up with nobody at the console.
  # macOS refuses automatic login while FileVault is on, so this only takes
  # effect after `sudo fdesetup disable` has finished decrypting the disk.
  # This writes the preference only; the stored password comes from the
  # "Automatically log in as" toggle in System Settings or from
  # `sudo sysadminctl -autologin set`.
  # NOTE (2026-12-03): the console-lock agent that used to follow this
  # (shortcuts run 'Bloquear o ecrã' within 10 min of boot) was removed on
  # purpose: GUI automation (WhatsApp groups, imsg, screencapture,
  # computer_use) silently fails while IOConsoleLocked = Yes, and an agent
  # that is expected to drive the desktop needs the session unlocked.
  system.defaults.loginwindow.autoLoginUser = "jmmb";
}
