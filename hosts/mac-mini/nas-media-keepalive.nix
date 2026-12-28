# Keep the nas-media NFS automount permanently resident.
#
# The media tree mounts via autofsd from the /etc/fstab nfs entry written by
# the jellyfin.nix activation: even though the entry is boot-time, macOS
# serves it through the static autofs map, which drops the share after an
# idle period. A library scan (or any first reader racing the remount) then
# enumerates an empty directory and purges every library item while the
# files are intact on disk. That happened twice on 2026-12-28: the 22:58
# scheduled scan and a 10:06 manual scan both walked an empty mount.
#
# A stat touch every 30 s keeps the mount resident, so no scan ever races
# an empty mount again.
{
  homeDirectory,
  ...
}:

{
  launchd.user.agents.nas-media-keepalive = {
    serviceConfig = {
      Label = "com.user.nas-media-keepalive";
      ProgramArguments = [
        "/bin/sh"
        "-c"
        "/usr/bin/stat '${homeDirectory}/server/nas-media/Movies' > /dev/null 2>&1 || exit 0"
      ];
      StartInterval = 30;
      RunAtLoad = true;
      ProcessType = "Background";
      StandardOutPath = "/dev/null";
      StandardErrorPath = "/dev/null";
    };
  };
}
