# macOS TCC grants that survive rebuilds.
#
# TCC keys grants on the binary path, so every time the Hermes tool-runner
# python moves (toolchain update) or a new nix store path appears, keyboard /
# mouse control (Accessibility) silently disappears and agents that drive the
# UI (WhatsApp groups, browser automation) stop working. This activation
# script runs as root on every `darwin-rebuild switch` and re-upserts the
# rows directly into the system TCC database, pointing at whichever toolchain
# is currently installed. One grant in the dotfiles, kept alive forever.
#
# Rows written:
#   kTCCServiceAccessibility  -> Hermes tool-runner python3, /usr/bin/osascript
#   kTCCServiceAppleEvents    -> /usr/bin/osascript -> com.apple.systemevents
# (Automation consent for System Events cannot be prompted for background
# processes; without this row osascript hangs instead of asking.)
#
# The writes are best-effort on purpose: a schema change in a future macOS
# must never fail a system switch.
{ pkgs, user, homeDirectory, ... }:
let
  hermesTools = "${homeDirectory}/.hermes/tools";
in
{
  system.activationScripts.tccAccessibility = {
    text = ''
      tcc_db="/Library/Application Support/com.apple.TCC/TCC.db"
      tcc_py="$(ls -1t ${hermesTools}/python-*/bin/python3 2>/dev/null | head -n 1)"
      if [ -x "$tcc_py" ] && [ -f "$tcc_db" ]; then
        /usr/bin/sqlite3 "$tcc_db" \
          "INSERT OR REPLACE INTO access (
             service, client, client_type, auth_value, auth_reason, auth_version,
             csreq, policy_id, indirect_object_identifier_type,
             indirect_object_identifier, indirect_object_code_identity,
             flags, last_modified, pid, pid_version, boot_uuid,
             last_reminded, one_time_reprompt_eligible, reminder_count
           ) VALUES
           ('kTCCServiceAccessibility', '$tcc_py', 1, 2, 4, 1,
            NULL, NULL, 0, 'UNUSED', NULL,
            0, strftime('%s','now'), NULL, NULL, 'UNUSED',
            strftime('%s','now'), NULL, 0),
           ('kTCCServiceAccessibility', '/usr/bin/osascript', 1, 2, 4, 1,
            NULL, NULL, 0, 'UNUSED', NULL,
            0, strftime('%s','now'), NULL, NULL, 'UNUSED',
            strftime('%s','now'), NULL, 0),
           ('kTCCServiceAppleEvents', '/usr/bin/osascript', 1, 2, 4, 1,
            NULL, NULL, 0, 'com.apple.systemevents', NULL,
            0, strftime('%s','now'), NULL, NULL, 'UNUSED',
            strftime('%s','now'), NULL, 0);" || true
        /usr/bin/killall tccd 2>/dev/null || true
      fi
    '';
    deps = [ ];
  };

  # sqlite3 for manual inspection of the TCC database
  environment.systemPackages = [ pkgs.sqlite ];
}
