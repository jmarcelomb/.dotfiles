# NetBird daemon logs
#
# /Library/LaunchDaemons/netbird.plist (installed by the netbird client, not by
# this flake) sends StandardOutPath to /var/log/netbird.out.log with no rotation
# rule. On 28/11/2026 that file was 3.3 GB, all of it the same repeating line:
#
#   level=ERROR msg="Failed to handle message" error="received unexpected
#   message type: RespHello"
#
# The daemon retries the handshake every ~30 s, so the log grows without bound.
# This rule caps it at 10 MB per file with 3 compressed archives, which keeps
# the whole set under ~13 MB.
{ ... }:
{
  environment.etc."newsyslog.d/netbird.conf".text = ''
    # logfilename              owner:group  mode  count  size  when  flags
    /var/log/netbird.out.log   root:wheel   644   3      10240 *     J
    /var/log/netbird.err.log   root:wheel   644   3      10240 *     J
  '';
}
