#!/usr/bin/env python3
"""Searches the data of balance runs (docs/bot-runs.md) with SQL, instead of reading it.

  scripts/bot_query.py "SELECT what, count(*) n FROM events WHERE kind='died' GROUP BY what ORDER BY n DESC"
  scripts/bot_query.py --fetch "..."   first gets the newest runs from the GitHub release
  scripts/bot_query.py --batch=7 "..."  a kept batch, got from GitHub the first time
  scripts/bot_query.py --batch=9 --against=7 "..."  two at once: the tables of 7 are old.runs, old.fights, old.events
  scripts/bot_query.py --batches       lists the batches that are kept
  scripts/bot_query.py                 lists the tables and their columns

Tables: runs, fights, events, joined by their `run` column. Data is read from build/bot-runs
(or --dir=<folder>) into an indexed database next to it. Prints at most 50 rows (--rows=<n>).
"""
import csv
import io
import json
import os
import sqlite3
import sys
import urllib.request
import zipfile

TABLES = ("runs", "fights", "events")
INDEXES = {"runs": ("kind", "skill"), "fights": ("run",), "events": ("run", "kind", "what")}
URL = "https://github.com/neistadt/pixel-rpg/releases/download/%s/data.zip"
RELEASES = "https://api.github.com/repos/neistadt/pixel-rpg/releases?per_page=100&page=%d"
BUILD = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build")


def fetch(folder, release="bot-runs"):
    os.makedirs(folder, exist_ok=True)
    with urllib.request.urlopen(URL % release) as answer:
        data = zipfile.ZipFile(io.BytesIO(answer.read()))
    for name in ["summary.md"] + [t + ".csv" for t in TABLES]:
        with open(os.path.join(folder, name), "wb") as f:
            f.write(data.read(name))


def batch(name):
    """The folder of a kept batch. It never changes, so it is fetched once."""
    if not name.isdigit():
        sys.exit("Not a batch number: " + name)
    folder = os.path.join(BUILD, "bot-runs-" + name)
    if not os.path.exists(os.path.join(folder, "events.csv")):
        fetch(folder, "bot-runs-" + name)
    return folder


def list_batches():
    page = 1
    while True:
        with urllib.request.urlopen(RELEASES % page) as answer:
            releases = json.load(answer)
        for r in releases:
            if r["tag_name"].startswith("bot-runs-"):
                print("%s  %s" % (r["created_at"][:10], r["name"]))
        if len(releases) < 100:
            return
        page += 1


def number(cell):
    """Numbers as numbers, so that they compare and add up."""
    for kind in (int, float):
        try:
            return kind(cell)
        except ValueError:
            pass
    return cell


def database(folder):
    files = [os.path.join(folder, t + ".csv") for t in TABLES]
    path = os.path.join(folder, "runs.db")
    if os.path.exists(path) and os.path.getmtime(path) > max(map(os.path.getmtime, files)):
        return sqlite3.connect(path)
    if os.path.exists(path):
        os.remove(path)
    db = sqlite3.connect(path)
    for table, file in zip(TABLES, files):
        with open(file, newline="") as f:
            rows = csv.reader(f)
            columns = next(rows)
            db.execute("CREATE TABLE %s (%s)" % (table, ", ".join('"%s"' % c for c in columns)))
            marks = ", ".join("?" * len(columns))
            db.executemany("INSERT INTO %s VALUES (%s)" % (table, marks), ([number(c) for c in row] for row in rows))
        for column in INDEXES[table]:
            db.execute('CREATE INDEX %s_%s ON %s ("%s")' % (table, column, table, column))
    db.commit()
    return db


def main(args):
    folder = os.path.join(BUILD, "bot-runs")
    against = ""
    most = 50
    sql = ""
    get = False
    for arg in args:
        if arg == "--fetch":
            get = True
        elif arg == "--batches":
            return list_batches()
        elif arg.startswith("--batch="):
            folder = batch(arg[8:])
        elif arg.startswith("--against="):
            against = batch(arg[10:])
        elif arg.startswith("--dir="):
            folder = arg[6:]
        elif arg.startswith("--rows="):
            most = int(arg[7:])
        else:
            sql = arg
    if get:
        fetch(folder)
    if not os.path.exists(os.path.join(folder, "runs.csv")):
        sys.exit("No runs in %s. Get some with --fetch, or play some with scripts/balance.sh." % folder)
    db = database(folder)
    if against:
        database(against).close()
        db.execute("ATTACH ? AS old", (os.path.join(against, "runs.db"),))
    if not sql:
        for table in TABLES:
            count = db.execute("SELECT count(*) FROM " + table).fetchone()[0]
            print("%s (%d rows): %s" % (table, count, ", ".join(r[1] for r in db.execute("PRAGMA table_info(%s)" % table))))
        return
    found = db.execute(sql)
    print("|".join(c[0] for c in found.description))
    rows = found.fetchmany(most + 1)
    for row in rows[:most]:
        print("|".join(str(round(c, 3)) if isinstance(c, float) else str(c) for c in row))
    if len(rows) > most:
        print("... more rows (--rows=<n>)")


main(sys.argv[1:])
