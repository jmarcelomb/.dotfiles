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
    # Dedicated Hindsight extraction server (gemma-4-e2b-it-4bit, :8085)
    ./mlx-hindsight-server.nix
    # LAN bridge exposing the local-models pause state to HA (:8086)
    ./mlx-local-models-bridge.nix
    # Remote dashboard on the NetBird IP (phone app / browser extension)
    ./hermes-dashboard.nix
    # Firecrawl Local (:3002) local web_extract backend, no cloud key
    ./firecrawl-local.nix
    # Hindsight memory daemon (profile hermes, pg0 hindsight-embed-hermes)
    ./hindsight-daemon.nix
    # Hindsight control plane web UI (:19177), loopback only
    ./hindsight-control-plane.nix
    # Nightly pg_dump of the Hindsight pg0 DB (03:30, rotate 10 / 1GB)
    ./hindsight-backup.nix
    # Google Workspace CLI (gws) - admin tooling
    ./googleworkspace.cli.nix
    # Jellyfin media server (native build: VideoToolbox transcoding; media
    # over NFS from the TrueNAS pool)
    ./jellyfin.nix
    # DateCreated fixer for the NFS media tree (5 min, replaces the Hermes cron)
    ./jellyfin-dates.nix
    # Chromium dedicado ao Hermes (CDP :9222, perfil ~/.chrome-hermes)
    ./chromium-hermes.nix
    ./sabnzbd.nix
    # newsyslog rotation for the netbird daemon logs (stdout grew to 3.3 GB)
    ./netbird-log.nix
    # Keep macOS Accessibility / Automation grants alive across rebuilds
    # (tool-runner python moves on every Hermes toolchain update)
    ./tcc-accessibility.nix
  ];

  # Host-specific configuration
  # (Most config comes from nix-darwin/profiles/base.nix)

  # Automatic login at boot, so the user LaunchAgents (Hermes gateway, MLX
  # proxies, Hindsight, dashboard) come up with nobody at the console.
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
