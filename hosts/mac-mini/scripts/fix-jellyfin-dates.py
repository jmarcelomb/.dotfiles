#!/usr/bin/env python3
"""Fix Jellyfin DateCreated for items stored on NFS.

Media arrives on the mini over NFSv3, which does not carry a file creation
time, so Jellyfin stamps every new item with 1970-01-01 and "Recently Added"
sorts it to the bottom, which looks exactly like the download never arrived.

The fixer stamps those rows with the moment it first sees them: for an item
that just appeared, that IS its addition time, so it lands at the top of
"Recently Added" as expected. The file mtime is only used when a large batch
is pending (a fresh DB or a re-migration), where stamping everything with one
instant would flatten the library into a single date.

Safe to run repeatedly: it only touches rows still at the epoch, and a single
pass fixes everything that accumulated in the meantime.

Runs from the com.user.jellyfin-dates LaunchAgent every 5 minutes; the DB path
comes in as argv[1] so nothing depends on the environment of the caller.
"""
import datetime
import os
import sqlite3
import sys

DB = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser(
    "~/server/jellyfin/data/jellyfin.db"
)

# Above this many pending rows, assume a bulk migration and keep the file
# mtime instead of collapsing everything onto one timestamp.
BULK_THRESHOLD = 50


def stamp(use_mtime: bool, path: str) -> str:
    if use_mtime:
        when = datetime.datetime.fromtimestamp(os.stat(path).st_mtime, datetime.UTC)
    else:
        when = datetime.datetime.now(datetime.UTC)
    return when.strftime("%Y-%m-%d %H:%M:%S.0000000")


def main() -> int:
    con = sqlite3.connect(DB, timeout=30)
    cur = con.cursor()
    rows = cur.execute(
        "SELECT Id, Path FROM BaseItems "
        "WHERE DateCreated < '1971-01-01' AND Path IS NOT NULL AND Path != ''"
    ).fetchall()
    use_mtime = len(rows) > BULK_THRESHOLD
    fixed = missing = 0
    for item_id, path in rows:
        try:
            ts = stamp(use_mtime, path)
        except OSError:
            missing += 1
            continue
        cur.execute("UPDATE BaseItems SET DateCreated=? WHERE Id=?", (ts, item_id))
        fixed += 1
    con.commit()
    con.close()
    print(f"jellyfin-dates: fixed={fixed} missing={missing} mode={'mtime' if use_mtime else 'now'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
