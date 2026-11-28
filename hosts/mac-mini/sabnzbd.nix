# SABnzbd for manual (non-arr) usenet downloads on this machine.
#
# The arr stack keeps using the SABnzbd app on TrueNAS (192.168.0.235:30055);
# this is a second, independent instance so Marcelo can grab software, ebooks
# and other one-off things like he does with Transmission. Same theCubeNet
# provider account (50 SSL connections are per-plan, shared with the NAS
# instance), fresh API keys.
#
# Layout:
#   ~/server/sabnzbd/sabnzbd.ini   config (600; web login + NNTP creds inside)
#   ~/Downloads/usenet/incomplete  in-flight downloads (fast local disk)
#   ~/Downloads/usenet/complete    finished downloads, one folder per job
#   ~/Downloads/usenet/nzb-watch   drop an .nzb here and it starts downloading
#   ~/Downloads/usenet/nzb-backup  copies of every fetched nzb
#
# Web UI: http://localhost:8087 (bound to the LAN, same login as the NAS
# instance). The app is brew-managed (cask "sabnzbd" in nix-darwin/homebrew.nix);
# launchd runs its binary in the foreground with our ini, no tray icon.
{
  user,
  homeDirectory,
  ...
}: let
  configDir = "${homeDirectory}/server/sabnzbd";
  logDir = "${homeDirectory}/Library/Logs/sabnzbd";
in {
  system.activationScripts.extraActivation.text = ''
    mkdir -p "${configDir}" "${logDir}"
    chown "${user}:staff" "${configDir}" "${logDir}"
  '';

  launchd.user.agents.sabnzbd = {
    serviceConfig = {
      Label = "com.user.sabnzbd";
      ProgramArguments = [
        "/Applications/SABnzbd.app/Contents/MacOS/SABnzbd"
        "-f"
        "${configDir}/sabnzbd.ini"
        "-b"
        "0"
      ];
      RunAtLoad = true;
      KeepAlive = true;
      ProcessType = "Background";
      StandardOutPath = "${logDir}/launchd.out";
      StandardErrorPath = "${logDir}/launchd.out";
    };
  };
}
