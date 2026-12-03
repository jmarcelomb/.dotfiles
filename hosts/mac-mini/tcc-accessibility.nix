# macOS TCC accessibility check that survives rebuilds.
#
# TCC keys grants on the responsible-process path, so when the Hermes
# tool-runner python moves (toolchain update) its Accessibility grant
# silently disappears and agents that drive the UI (WhatsApp groups,
# imsg, screencapture, computer_use) get "not allowed assistive access".
# macOS 27+ makes the system TCC database read-only even to root, so the
# grant cannot be scripted: it must be added once through System Settings
# > Privacy & Security > Accessibility. This activation script runs as
# root on every switch, checks the row still exists and, when it does
# not, prints the exact path to re-add so the reminder is impossible to
# miss in the switch output.
{ user, homeDirectory, ... }:
let
  hermesTools = "${homeDirectory}/.hermes/tools";
  tccDb = "/Library/Application Support/com.apple.TCC/TCC.db";
in
{
  system.activationScripts.tccAccessibilityCheck = {
    text = ''
      tcc_db="${tccDb}"
      tcc_py="$(ls -1t ${hermesTools}/python-*/bin/python3 2>/dev/null | head -n 1)"
      if [ -x "$tcc_py" ]; then
        row="$(/usr/bin/sqlite3 "$tcc_db" \
          "SELECT auth_value FROM access
            WHERE service='kTCCServiceAccessibility'
              AND client='$tcc_py' AND auth_value=2;" 2>/dev/null || true)"
        if [ "$row" != "2" ]; then
          echo "" >&2
          echo "  *** TCC: Accessibility grant missing for the Hermes agent ***" >&2
          echo "  *** UI automation (WhatsApp, imsg, computer_use) will fail.  ***" >&2
          echo "  *** System Settings > Privacy & Security > Accessibility.    ***" >&2
          echo "  *** Add this path (+, Cmd+Shift+G to paste):                 ***" >&2
          echo "  ***   $tcc_py" >&2
          echo "" >&2
        fi
      fi
    '';
    deps = [ ];
  };
}
