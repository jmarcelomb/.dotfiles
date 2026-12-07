# Jellyfin DateCreated fixer.
#
# The media tree reaches this machine over NFSv3 from the TrueNAS pool, and
# NFSv3 carries no file creation time. Jellyfin takes DateCreated from that
# birth time, so every imported item lands on 1970-01-01 and "Recently Added"
# pushes it to the bottom, which looks exactly like the download never arrived.
# Jellyfin has no library option to change this.
#
# This agent rewrites DateCreated from the file's mtime for rows still at the
# epoch, every 5 minutes. It replaces the Hermes cron job of the same name, so
# the fix keeps working with the gateway stopped.
#
# The real fix would be mounting the media over SMB (which does carry a
# creation time); until then this is the cheapest correction.
{
  pkgs,
  homeDirectory,
  ...
}: {
  launchd.user.agents.jellyfin-dates = {
    serviceConfig = {
      Label = "com.user.jellyfin-dates";
      ProgramArguments = [
        "${pkgs.python3}/bin/python3"
        "${./scripts/fix-jellyfin-dates.py}"
        "${homeDirectory}/server/jellyfin/data/jellyfin.db"
      ];
      StartInterval = 300;
      RunAtLoad = true;
      ProcessType = "Background";
      StandardOutPath = "${homeDirectory}/Library/Logs/jellyfin-dates.log";
      StandardErrorPath = "${homeDirectory}/Library/Logs/jellyfin-dates.log";
    };
  };
}
