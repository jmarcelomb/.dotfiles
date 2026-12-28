# Hindsight memory daemon (profile `hermes`) as a launchd user agent.
# Replaces the stale hand-written io.hindsight.hermes plist that pointed at a
# dead Hermes venv path (hindsight-embed). The daemon now starts at login and
# restarts on crash, so Hermes/OpenCode memory no longer depends on manual
# nohup starts or on-demand plugin spawns.
#
# CRITICAL: HINDSIGHT_API_DATABASE_URL must be set — without it the daemon
# silently serves the EMPTY default pg0 instance `hindsight` instead of
# `hindsight-embed-hermes` (health checks still pass, wrong data).
{ user, homeDirectory, ... }:

let
  cfg = {
    port = 9177;
    logDir = "${homeDirectory}/.hindsight/profiles";
    envFile = "${homeDirectory}/.hindsight/profiles/hermes.env";
    version = "1.4.1";
    # uv from the nix profile; stable across Hermes updates
    uv = "/etc/profiles/per-user/${user}/bin/uv";
  };
in
{
  # Copytruncate log rotation for the two launchd-owned daemon logs.
  # The daemon keeps its stdout FD open forever, so renaming (newsyslog) would
  # make it keep writing into the rotated inode. We snapshot then truncate the
  # live inode instead: no signal, no daemon restart, at most a few lines lost
  # between cp and truncate. .1 is overwritten wholesale each rotation, so disk
  # is capped at roughly size-threshold x 2 plus one day of growth.
  launchd.user.agents.hindsight-logrotate = {
    script = ''
      min_bytes=$((64 * 1024 * 1024))
      for f in launchd.out.log launchd.err.log; do
        p="${cfg.logDir}/$f"
        [ -f "$p" ] || continue
        size=$(/usr/bin/stat -f%z "$p" 2>/dev/null || echo 0)
        if [ "$size" -gt "$min_bytes" ]; then
          /bin/cp "$p" "$p.1" && : > "$p"
        fi
      done
    '';
    serviceConfig = {
      Label = "io.hindsight.hermes-logrotate";
      # After the 03:30 Hindsight dump, before daytime load.
      StartCalendarInterval = [
        {
          Hour = 4;
          Minute = 40;
        }
      ];
    };
  };

  launchd.user.agents.hindsight-daemon = {
    script = ''
      export HINDSIGHT_API_DATABASE_URL="pg0://hindsight-embed-hermes"
      # hermes.env is dotenv format (JSON values), NOT shell-sourceable — parse it.
      # A second, untracked file (hermes-secrets.env) is parsed AFTER it, so keys
      # there win; keep API keys out of the git-tracked hermes.env.
      set -a
      eval "$(/usr/bin/python3 - <<'PYEOF'
      import os, re, shlex
      files = ["${cfg.envFile}", os.path.expanduser("~/.hindsight/profiles/hermes-secrets.env")]
      for path in files:
          if not os.path.isfile(path):
              continue
          for ln in open(path):
              ln = ln.strip()
              if not ln or ln.startswith("#") or "=" not in ln:
                  continue
              k, v = ln.split("=", 1)
              if not re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", k):
                  continue
              if len(v) >= 2 and v[0] == v[-1] and v[0] in "\"'":
                  v = v[1:-1]
              print("export %s=%s" % (k, shlex.quote(v)))
      PYEOF
      )"
      set +a
      # --python 3.14 is REQUIRED: bare uvx resolves the newest CPython (3.15),
      # which has no onnxruntime wheels, so resolution fails outright.
      exec ${cfg.uv} tool uvx --python 3.14 hindsight-api@${cfg.version} --port ${toString cfg.port}
    '';
    serviceConfig = {
      Label = "io.hindsight.hermes";
      RunAtLoad = true;
      KeepAlive = true; # restart on crash
      # Background QoS pins the daemon to the efficiency cores. The reranker is
      # CPU-bound: the same batch of 60 pairs took 26 s under `taskpolicy -b`
      # and 1 s at normal priority (M2 Pro), so a recall cost 30 s instead of 3.
      ProcessType = "Standard";
      StandardOutPath = "${cfg.logDir}/launchd.out.log";
      StandardErrorPath = "${cfg.logDir}/launchd.err.log";
    };
  };
}
