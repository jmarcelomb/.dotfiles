#!/bin/bash
# Gateway code-skew watchdog for the Mac mini (launchd dev.hermes.skew-restart).
#
# The launchd gateway serves from the live checkout. When a commit lands there
# after the gateway booted, the process keeps running old code and
# hermes_cli's stale-module guard refuses guarded routes (GET
# /api/model/options -> "This process is running code from ... but the
# checkout on disk is now ..."), which breaks the model picker on every
# client until someone restarts the gateway by hand. `hermes update` restarts
# it for upstream updates, but local development commits get no such step.
# This agent closes that gap: it boots each gateway process on a revision
# (newest commit older than the process start), compares it with HEAD, and
# when they differ and the host is provably quiet, runs the official
# `hermes gateway restart` so the new code loads.
#
# Gates, all of which must hold before a restart:
#   - clean tree (agent might be mid-edit)
#   - newest commit at least 10 min old (commit series have settled)
#   - no gateway activity for 11 min (no inbound message or response ready)
#   - no managed workers running, no `hermes update` / `darwin-rebuild`
#   - at least 30 min since this watcher's previous restart
#   - at most 3 restarts per rolling 24 h
# Every evaluation (skewed or not) appends one line to skew-watch.log, so a
# quiet log means the watcher never fired, and restarts land in
# ~/.hermes/state/skew-watch/restarts.log.
set -uo pipefail

HERMES_HOME="${HERMES_HOME:-/Users/jmmb/hermes/hermes}"
CHECKOUT="$HERMES_HOME/hermes-agent"
GLOG="$HOME/.hermes/logs/gateway.log"
LOG="$HOME/.hermes/logs/skew-watch.log"
STATE="$HOME/.hermes/state/skew-watch"
GW_PORT=9119
QUIET_MIN=11
COMMIT_AGE_MIN=10
MIN_GAP_MIN=30
MAX_24H=3
STALE_MAX_MIN=60

stamp() { date '+%Y-%m-%d %H:%M:%S'; }
log() { echo "$(stamp) $*" >> "$LOG"; }
mkdir -p "$(dirname "$LOG")" "$STATE"

# --- disk side ------------------------------------------------------------
disk_rev=$(git -C "$CHECKOUT" rev-parse --short HEAD 2>/dev/null) || { log "SKIP no-checkout"; exit 0; }
if [ -n "$(git -C "$CHECKOUT" status --porcelain 2>/dev/null)" ]; then
  log "SKEW wait tree-dirty disk=$disk_rev"; exit 0
fi
last_commit=$(git -C "$CHECKOUT" log -1 --format=%ct 2>/dev/null)
now=$(date +%s)
if [ -z "$last_commit" ] || (( now - last_commit < COMMIT_AGE_MIN * 60 )); then
  log "SKEW wait commit-age disk=$disk_rev"; exit 0
fi

# --- boot side: the revision the serving process booted on ------------------
gw_pid=$(lsof -nP -iTCP:$GW_PORT -sTCP:LISTEN -t 2>/dev/null | head -1)
[ -n "$gw_pid" ] || { log "SKIP no-gateway-listener"; exit 0; }
etime_raw=$(ps -p "$gw_pid" -o etime= 2>/dev/null | tr -d ' ')
[ -n "$etime_raw" ] || { log "SKIP no-etime pid=$gw_pid"; exit 0; }
# BSD ps etime formats: [dd-]hh:mm:ss for >= 1 h, else mm:ss.
if [ "$etime_raw" = *-* ]; then
  days="${etime_raw%%-*}"; rest="${etime_raw#*-}"
else
  days=0; rest="$etime_raw"
fi
ncolons=$(awk -F: '{print NF-1}' <<< "$rest")
if [ "$ncolons" -eq 1 ]; then
  hh=0; IFS=: read -r mm ss <<< "$rest"
else
  IFS=: read -r hh mm ss <<< "$rest"
fi
elapsed=$(( days * 86400 + 10#$hh * 3600 + 10#$mm * 60 + 10#$ss ))
boot_epoch=$(( now - elapsed ))
boot_date=$(date -r "$boot_epoch" '+%Y-%m-%d %H:%M:%S %z' 2>/dev/null) || {
  log "SKIP boot-date pid=$gw_pid"; exit 0
}
boot_rev=$(git -C "$CHECKOUT" rev-list -1 --before="$boot_date" HEAD 2>/dev/null | cut -c1-10)
[ -n "$boot_rev" ] || boot_rev=unknown
if [ "$boot_rev" = "$disk_rev" ]; then
  echo 0 > "$STATE/skew-ticks"
  log "CLEAN boot=$disk_rev"; exit 0
fi
log "SKEW detected boot=$boot_rev disk=$disk_rev"

# --- quiet and busy gates ---------------------------------------------------
# A gate that can never clear is a dead watchdog, so both busy probes below are
# written to look only at real commands, and the managed-workers gate expires.
busy=""

# Managed (cron/kanban) workers run almost permanently on this host: they are
# restart-safe because the scheduler re-fires them, so they must delay a restart
# but never cancel it. After STALE_MAX_MIN of continuous skew they stop gating.
ticks=$(( $(cat "$STATE/skew-ticks" 2>/dev/null || echo 0) + 1 ))
echo "$ticks" > "$STATE/skew-ticks"
stale_min=$(( ticks * 5 / 60 ))
if [ "$stale_min" -lt "$STALE_MAX_MIN" ] && pgrep -f "hermes/hermes/installs/.*/environments/" >/dev/null 2>&1; then
  busy="managed-workers"
fi

# `hermes update` / `darwin-rebuild` / nix builds only. The old pattern matched
# the gateway's own `python -c` command line (it carries the source text, which
# contains those words), which kept this gate busy forever.
if [ -z "$busy" ]; then
  ps -Ao pid=,command= 2>/dev/null | awk -v gw="$gw_pid" '
    $1 == gw { next }
    $0 ~ /python[0-9.]* -I -c |python[0-9.]* -c / { next }
    {
      line = $0
      sub(/^[ \t]*[0-9]+[ \t]+/, "", line)
      if (line ~ /(^|\/)(hermes|hermes_cli|hermes-agent|darwin-rebuild|nix|nix-build|nixos-rebuild)[ \t]+(update|switch|build|develop|boot)/ ||
          line ~ /-m[ \t]+hermes_cli[ \t]+update/) { print "hit"; exit }
    }' | grep -q hit && busy="update-or-rebuild"
fi
if [ -z "$busy" ]; then
  cutoff=$(date -v-${QUIET_MIN}M '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date -d "$QUIET_MIN minutes ago" '+%Y-%m-%d %H:%M:%S')
  recent=$(awk -v c="$cutoff" '($1" "$2) >= c' "$GLOG" 2>/dev/null | grep -cE "inbound message|response ready")
  if [ "${recent:-0}" -gt 0 ]; then busy="gateway-active"; fi
fi
if [ -n "$busy" ]; then
  log "SKEW wait busy=$busy"; exit 0
fi

# --- rate limits -------------------------------------------------------------
last_r=0
[ -f "$STATE/last-restart-epoch" ] && last_r=$(cat "$STATE/last-restart-epoch" 2>/dev/null)
if (( now - last_r < MIN_GAP_MIN * 60 )); then
  log "SKEW wait rate-limit gap"; exit 0
fi
cutoff24=$(date -v-24H '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date -d '24 hours ago' '+%Y-%m-%d %H:%M:%S')
n24=$(awk -v c="$cutoff24" '($1" "$2) >= c' "$STATE/restarts.log" 2>/dev/null | wc -l | tr -d ' ')
if (( ${n24:-0} >= MAX_24H )); then
  log "SKEW wait rate-limit 24h count=$n24"; exit 0
fi

# --- restart: the same CLI the owner runs, from outside the gateway ---------
log "SKEW restarting boot=$boot_rev disk=$disk_rev pid=$gw_pid"
echo "$(stamp) boot=$boot_rev disk=$disk_rev pid=$gw_pid" >> "$STATE/restarts.log"
date +%s > "$STATE/last-restart-epoch"
echo 0 > "$STATE/skew-ticks"
cd "$HERMES_HOME" || true
"$CHECKOUT/.hermes/bin/hermes" gateway restart >> "$LOG" 2>&1
rc=$?
log "SKEW restart done rc=$rc"
exit 0
