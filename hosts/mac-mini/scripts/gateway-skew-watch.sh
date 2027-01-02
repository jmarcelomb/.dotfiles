#!/bin/bash
# Gateway code-skew watchdog for the Mac mini (launchd dev.hermes.skew-restart).
#
# The launchd gateway serves from the live checkout. When a commit lands there
# after the gateway booted, the process keeps running old code and
# hermes_cli's stale-module guard refuses guarded routes (GET
# /api/model/options -> "This process is running code from ... but the
# checkout on disk is now ..."), which breaks the model picker on every
# client until someone reloads the gateway by hand. `hermes update` reloads
# it for its upstream runs, but local development commits get no such step.
# This agent closes that gap: it infers each gateway process's boot revision
# (newest commit older than the process start), compares it with HEAD, and
# when they differ and the host is provably busy-free, runs the official
# `hermes gateway` reload command so the new code loads.
#
# Gates, all of which must hold before a reload:
#   - clean tree (an agent might be mid-edit)
#   - newest commit at least 10 min old (commit series have settled)
#   - no live `hermes update` claim (the checkout's own update_lock probe)
#   - no darwin-rebuild / nix build running (real command argv only)
#   - no delegated subagent mid-task (its live transcript still growing)
#   - no gateway activity for 11 min (no inbound message or response ready)
#   - no unanswered inbound message younger than an hour (a turn can
#     generate for many minutes and write nothing in between)
#   - at least 30 min since this watcher's previous reload
#   - at most 3 reloads per rolling 24 h
#
# No gate pattern-matches command text for workers or venv paths: the first
# version did, and on 2026-12-13 it stood down for four hours because
# terminal panes and MCP bridges carry the installs venv path inside their
# PATH text and the gateway's own `python -c` bootstrap source contains the
# watched words, so it reported busy=managed-workers on every 5-minute pass
# while the model picker stayed broken. Every evaluation (skewed or not)
# appends one line to skew-watch.log, and reloads land in
# ~/.hermes/state/skew-watch/restarts.log.
set -uo pipefail

HERMES_HOME="${HERMES_HOME:-/Users/jmmb/hermes/hermes}"
CHECKOUT="$HERMES_HOME/hermes-agent"
UPD_MARKER="$HERMES_HOME/.hermes-update-in-progress"
DELEG_LIVE="$HERMES_HOME/cache/delegation/live"
GLOG="$HOME/.hermes/logs/gateway.log"
LOG="$HOME/.hermes/logs/skew-watch.log"
STATE="$HOME/.hermes/state/skew-watch"
GW_PORT=9119
QUIET_MIN=11
COMMIT_AGE_MIN=10
MIN_GAP_MIN=30
MAX_24H=3
DELEG_QUIET_MIN=15
INFLIGHT_MAX_MIN=60

stamp() { date '+%Y-%m-%d %H:%M:%S'; }
log() { echo "$(stamp) $*" >> "$LOG"; }
mkdir -p "$(dirname "$LOG")" "$STATE"

# --- disk side ------------------------------------------------------------
disk_rev=$(git -C "$CHECKOUT" rev-parse --short HEAD 2>/dev/null) || { log "SKIP no-checkout"; exit 0; }
disk_full=$(git -C "$CHECKOUT" rev-parse HEAD 2>/dev/null)
if [ -n "$(git -C "$CHECKOUT" status --porcelain 2>/dev/null)" ]; then
  log "SKEW wait tree-dirty disk=$disk_rev"; exit 0
fi
last_commit=$(git -C "$CHECKOUT" log -1 --format=%ct 2>/dev/null)
now=$(date +%s)
if [ -z "$last_commit" ] || (( now - last_commit < COMMIT_AGE_MIN * 60 )); then
  log "SKEW wait commit-age disk=$disk_rev"; exit 0
fi

# --- boot side: the revision the serving process booted on -----------------
gw_pid=$(lsof -nP -iTCP:$GW_PORT -sTCP:LISTEN -t 2>/dev/null | head -1)
[ -n "$gw_pid" ] || { log "SKIP no-gateway-listener"; exit 0; }
etime_raw=$(ps -p "$gw_pid" -o etime= 2>/dev/null | tr -d ' ')
[ -n "$etime_raw" ] || { log "SKIP no-etime pid=$gw_pid"; exit 0; }
# BSD ps etime formats: [dd-]hh:mm:ss for >= 1 h, else mm:ss. case, never
# `= *-*` in a [ test ]: unquoted, an etime-shaped glob can expand against
# files in the working directory and split the test.
days=0; rest="$etime_raw"
case "$etime_raw" in
  *-*) days="${etime_raw%%-*}"; rest="${etime_raw#*-}" ;;
esac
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
boot_rev=$(git -C "$CHECKOUT" rev-list -1 --before="$boot_date" HEAD 2>/dev/null)
[ -n "$boot_rev" ] || boot_rev=unknown
if [ "$boot_rev" = "$disk_full" ]; then
  log "CLEAN boot=$disk_rev"; exit 0
fi
log "SKEW detected boot=$boot_rev disk=$disk_rev"

# --- busy and quiet gates ---------------------------------------------------
# A gate that can never clear is a dead watchdog. None of the probes below
# pattern-matches process command text: none of them can be held open by a
# permanent resident of this host.
busy=""

# A live `hermes update` claim, judged by the checkout's own cross-process
# contract (a live marker owner or a held checkout kernel lock) with the
# same stdlib code hermes itself uses. /usr/bin/python3 (3.9) must not import
# hermes_constants (needs 3.10 unions), so this reads update_lock directly
# with explicit paths. Fail-closed, like the gateway's own retirement
# watchdog: a probe that cannot run cannot prove the swap is over.
upd="$(/usr/bin/python3 -c '
import sys
sys.path.insert(0, sys.argv[1])
from hermes_cli.update_lock import read_live_update, checkout_lock_held
checkout, marker = sys.argv[1], sys.argv[2]
busy = read_live_update(path=marker, install_root=checkout) is not None \
    or checkout_lock_held(checkout)
print("busy" if busy else "clear")
' "$CHECKOUT" "$UPD_MARKER" 2>/dev/null)"
if [ "$?" -ne 0 ] || [ "${upd:-busy}" != "clear" ]; then
  busy="update-in-progress"
fi

# darwin-rebuild / nix builders regenerate this very unit and the store: they
# own the reload window while they run. Real command argv only; a
# `python -c` line carries source text, never a command.
if [ -z "$busy" ]; then
  ps -Ao command= 2>/dev/null | awk '
    /python[0-9.]* -I -c |python[0-9.]* -c / { next }
    /(^|\/)(darwin-rebuild|nix|nix-build|nixos-rebuild)[ \t]+(build|switch|develop|boot|repl|test)/ { print "hit"; exit }
    /-m[ \t]+hermes_cli[ \t]+update/ { print "hit"; exit }
  ' | grep -q hit && busy="rebuild"
fi

# Delegated subagents stream append-only transcripts into
# <home>/cache/delegation/live/<id>/task-*.log; a write inside the last
# DELEG_QUIET_MIN minutes means one is mid-task, and a gateway reload takes
# its process tree with it. The signal self-expires the moment the transcript
# stops growing, so this gate always clears eventually.
if [ -z "$busy" ]; then
  live_task=$(find "$DELEG_LIVE" -name 'task-*.log' -mmin -"$DELEG_QUIET_MIN" 2>/dev/null | head -1)
  [ -n "$live_task" ] && busy="delegation-active"
fi

# Last, the chat log. (1) Any marker inside the quiet window means somebody
# is mid-conversation. (2) An inbound message whose response has not landed
# yet is a turn still being generated: a long turn writes nothing to the log
# for minutes, so the marker window alone can see "quiet" while a session is
# alive and would be severed mid-reply. Delayed up to INFLIGHT_MAX_MIN only:
# an unanswered inbound older than that is stuck, not working.
if [ -z "$busy" ]; then
  cutoff=$(date -v-${QUIET_MIN}M '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date -d "$QUIET_MIN minutes ago" '+%Y-%m-%d %H:%M:%S')
  recent=$(awk -v c="$cutoff" '($1" "$2) >= c' "$GLOG" 2>/dev/null | grep -cE "inbound message|response ready")
  if [ "${recent:-0}" -gt 0 ]; then
    busy="gateway-active"
  else
    last_in=$(awk '/inbound message/ {t=$1" "$2} END {print t}' "$GLOG" 2>/dev/null)
    last_rsp=$(awk '/response ready/ {t=$1" "$2} END {print t}' "$GLOG" 2>/dev/null)
    if [ -n "$last_in" ] && { [ -z "$last_rsp" ] || [ "$last_in" \> "$last_rsp" ]; }; then
      in_epoch=$(date -j -f '%Y-%m-%d %H:%M:%S' "$last_in" +%s 2>/dev/null || date -d "$last_in" +%s 2>/dev/null || echo 0)
      if [ "${in_epoch:-0}" -gt 0 ] && (( now - in_epoch < INFLIGHT_MAX_MIN * 60 )); then
        busy="turn-in-flight"
      fi
    fi
  fi
fi
if [ -n "$busy" ]; then
  log "SKEW wait busy=$busy"; exit 0
fi

# --- rate limits -------------------------------------------------------------
# The 30-min gap throttles ATTEMPTS (a refusal may repeat); the 24h budget
# (restarts.log) counts only reloads that actually happened.
last_r=0
[ -f "$STATE/last-attempt-epoch" ] && last_r=$(cat "$STATE/last-attempt-epoch" 2>/dev/null)
if (( now - last_r < MIN_GAP_MIN * 60 )); then
  log "SKEW wait rate-limit gap"; exit 0
fi
cutoff24=$(date -v-24H '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date -d '24 hours ago' '+%Y-%m-%d %H:%M:%S')
n24=$(awk -v c="$cutoff24" '($1" "$2) >= c' "$STATE/restarts.log" 2>/dev/null | wc -l | tr -d ' ')
if (( ${n24:-0} >= MAX_24H )); then
  log "SKEW wait rate-limit 24h count=$n24"; exit 0
fi

# --- reload: the official CLI path, from outside the gateway ----------------
# The CLI's own liveness gate is the final word and it is right: it refuses
# when an in-process cron run or a session worker would be interrupted
# (observed 2026-12-14: a Gmail triagem cron and a stuck dm process from
# 19:13 blocked every overnight retry, and were protected as they should
# be). A refusal consumes the 30-min attempt gap but never the 24h budget:
# restarts.log counts reloads that actually happened, refusals go to
# failed-reloads.log and the watcher keeps retrying on its attempt cadence.
log "SKEW reload attempt boot=$boot_rev disk=$disk_rev pid=$gw_pid"
date +%s > "$STATE/last-attempt-epoch"
cd "$HERMES_HOME" || true
"$CHECKOUT/.hermes/bin/hermes" gateway restart >> "$LOG" 2>&1
rc=$?
if [ "$rc" -eq 0 ]; then
  echo "$(stamp) boot=$boot_rev disk=$disk_rev pid=$gw_pid rc=0" >> "$STATE/restarts.log"
  log "SKEW reload done rc=0"
else
  echo "$(stamp) boot=$boot_rev disk=$disk_rev pid=$gw_pid rc=$rc" >> "$STATE/failed-reloads.log"
  log "SKEW reload refused rc=$rc (CLI protected live sessions, or another error: output above)"
fi
exit 0
