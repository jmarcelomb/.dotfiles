# Nightly backup of the Hindsight pg0 database (instance hindsight-embed-hermes).
#
# pg_dump from the pg0 installation into ~/.hindsight/backups, keeping the
# newest 7 hindsight-auto-* dumps and pruning oldest past 16 GB total, but
# never the newest dump. Manual hindsight-manual-* dumps are never touched.
# A failed dump never triggers rotation, and a stopped pg0 is logged and
# skipped. The old policy (10 dumps, 1 GB cap) self-destructed: the DB passed
# 1 GB in Dec 2026, so the size rotation deleted each fresh ~1.9 GB dump the
# same morning it was made and ~/.hindsight/backups stayed empty; the size
# cap must always exceed MAX_COUNT x the dump size, and the newest dump is
# pruned by count only, never by size.
#
# pg0 runs the instance on 127.0.0.1:5432 (see ~/.pg0/instances/
# hindsight-embed-hermes/instance.json; port differs from the work Mac's 5433).
# The 03:30 slot keeps the backup off the evening window when the local models
# are in use; pg_dump is I/O-light and does not touch the GPUs.
{
  user,
  homeDirectory,
  pkgs,
  ...
}:

let
  backupScript = pkgs.writeShellScript "hindsight-backup" ''
    set -euo pipefail

    BACKUP_DIR="${homeDirectory}/.hindsight/backups"
    LOG_FILE="${homeDirectory}/.hindsight/logs/backup.log"
    # Resolve pg binaries from the instance manifest; a pinned version goes
    # stale as soon as pg0 upgrades and every run then logs SKIP forever.
    PG_BIN=""
    PG_VERSION="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("version",""))' \
      "${homeDirectory}/.pg0/instances/hindsight-embed-hermes/instance.json" 2>/dev/null || true)"
    if [ -n "$PG_VERSION" ]; then
      PG_BIN="${homeDirectory}/.pg0/installation/$PG_VERSION/bin"
    fi
    if [ -z "$PG_BIN" ] || [ ! -x "$PG_BIN/pg_dump" ]; then
      PG_BIN="$(ls -d "${homeDirectory}"/.pg0/installation/*/bin 2>/dev/null | sort -V | tail -n 1)"
    fi
    PG_HOST="127.0.0.1"
    PG_PORT="5432"
    PG_USER="hindsight"
    PG_DB="hindsight"
    MAX_COUNT=7   # one week of daily dumps (~2 GB each)
    MAX_SIZE_BYTES=17179869184  # 16 GB; must exceed MAX_COUNT x dump size

    mkdir -p "$BACKUP_DIR" "$(dirname "$LOG_FILE")"

    log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG_FILE"; }
    # GNU stat -f means filesystem status, not format, so stat -f%z returns 0
    # under the nix coreutils PATH; wc -c is portable.
    size_of() { wc -c < "$1" | tr -d ' '; }

    # Skip if pg0 is not running — a skipped backup never triggers rotation.
    if ! "$PG_BIN/pg_isready" -h "$PG_HOST" -p "$PG_PORT" 2>/dev/null; then
      log "SKIP: pg0 not running on $PG_HOST:$PG_PORT"
      exit 0
    fi

    STAMP=$(date '+%Y%m%d-%H%M%S')
    DUMP_FILE="$BACKUP_DIR/hindsight-auto-''${STAMP}.dump"

    log "Starting dump -> $DUMP_FILE"
    if ! PGPASSWORD=hindsight "$PG_BIN/pg_dump" -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$PG_DB" -F c -f "$DUMP_FILE" 2>> "$LOG_FILE"; then
      log "FAIL: pg_dump failed, removing partial dump"
      rm -f "$DUMP_FILE"
      exit 1
    fi

    SIZE=$(size_of "$DUMP_FILE" 2>/dev/null || echo 0)
    log "Dump OK: $(echo "$SIZE" | awk '{printf "%.1f MB", $1/1048576}')"

    # Rotation: keep newest MAX_COUNT, then prune by size up to MAX_SIZE_BYTES,
    # never the newest dump (also runs under macOS's /bin/bash 3.2 via the
    # temporary pre-rebuild plist, so no arrays and no nullglob). Only ever
    # touches hindsight-auto-* files.
    cd "$BACKUP_DIR"

    count=0
    for f in hindsight-auto-*.dump; do [ -e "$f" ] && count=$((count + 1)); done
    if (( count > MAX_COUNT )); then
      for f in $(ls -1t hindsight-auto-*.dump 2>/dev/null | tail -n +$((MAX_COUNT + 1))); do
        if [ -e "$f" ]; then
          rm -f "$f" || true
          log "ROTATE (count): removed $f"
        fi
      done
    fi

    total=0
    for f in hindsight-auto-*.dump; do
      [ -e "$f" ] && total=$(( total + $(size_of "$f" 2>/dev/null || echo 0) ))
    done

    if (( total > MAX_SIZE_BYTES )); then
      # Prune oldest first, but never the newest dump: list is newest-first,
      # tail -n +2 drops the newest, and awk reverses to oldest-first order.
      prune_list=$(ls -1t hindsight-auto-*.dump 2>/dev/null | tail -n +2 \
        | awk '{a[NR]=$0} END {for (i=NR; i>=1; i--) print a[i]}')
      for f in $prune_list; do
        if (( total <= MAX_SIZE_BYTES )); then break; fi
        if [ -e "$f" ]; then
          sz=$(size_of "$f" 2>/dev/null || echo 0)
          rm -f "$f" || true
          total=$(( total - sz ))
          log "ROTATE (size): removed $f"
        fi
      done
    fi

    remaining=0
    for f in hindsight-auto-*.dump; do [ -e "$f" ] && remaining=$((remaining + 1)); done || true
    log "Rotation done: $remaining auto backups remaining"
  '';
in
{
  launchd.user.agents.hindsight-backup = {
    script = ''
      exec ${backupScript}
    '';
    serviceConfig = {
      Label = "io.hindsight.backup-mini";
      RunAtLoad = false;
      StartCalendarInterval = {
        Hour = 3;
        Minute = 30;
      };
      ProcessType = "Background";
      StandardOutPath = "${homeDirectory}/.hindsight/logs/backup-launchd.out";
      StandardErrorPath = "${homeDirectory}/.hindsight/logs/backup-launchd.out";
    };
  };
}
