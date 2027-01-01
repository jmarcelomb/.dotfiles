# Life dashboard web app for the phone (Hermes plugin life-dashboard).
#
# Serves the same card store the desktop page reads: the phone can only
# done/dismiss/later/reopen a card, approvals and sends stay on the desktop.
# webapp.py is stdlib only and pinned to /usr/bin/python3, so it does not
# follow the nix toolchain; KeepAlive brings the listener back after a
# crash. Access is the per-install token URL (stored inside the plugin's
# data folder, never in this repo).
{
  user,
  homeDirectory,
  ...
}:
let
  logDir = "${homeDirectory}/Library/Logs/life-dashboard";
in
{
  system.activationScripts.extraActivation.text = ''
    mkdir -p "${logDir}"
    chown "${user}:staff" "${logDir}"
  '';

  launchd.user.agents.life-dashboard-web = {
    serviceConfig = {
      Label = "com.user.life-dashboard-web";
      ProgramArguments = [
        "/usr/bin/python3"
        "${homeDirectory}/.hermes/plugins/life-dashboard/dashboard/webapp.py"
      ];
      RunAtLoad = true;
      KeepAlive = true;
      ProcessType = "Background";
      StandardOutPath = "${logDir}/launchd.out";
      StandardErrorPath = "${logDir}/launchd.out";
    };
  };
}
