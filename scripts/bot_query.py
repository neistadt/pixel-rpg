#!/usr/bin/env python3
"""Searches the data of balance runs (docs/bot-runs.md) with SQL, instead of reading it.

  scripts/bot_query.py "SELECT what, count(*) n FROM events WHERE kind='died' GROUP BY what ORDER BY n DESC"
  scripts/bot_query.py --fetch "..."   first gets the newest runs from the GitHub release
  scripts/bot_query.py                 lists the tables and their columns

Tables: runs, fights, events, joined by their `run` column. Data is read from build/bot-runs
(or --dir=<folder>) into an indexed database next to it. Prints at most 50 rows (--rows=<n>).
"""
import csv
import io
import os
import sqlite3
import sys
import urllib.request
import zipfile

TABLES = ("runs", "fights", "events")
INDEXES = {"runs": ("kind", "skill"), "fights": ("run",), "events": ("run", "kind", "what")}
URL = "https://github.com/neistadt/pixel-rpg/releases/download/bot-runs/data.zip"


def fetch(folder):
    os.makedirs(folder, exist_ok=True)
    with urllib.request.urlopen(URL) as answer:
        data = zipfile.ZipFile(io.BytesIO(answer.read()))
    for name in ["summary.md"] + [t + ".csv" for t in TABLES]:
        with open(os.path.join(folder, name), "wb") as f:
            f.write(data.read(name))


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
    folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build", "bot-runs")
    most = 50
    sql = ""
    get = False
    for arg in args:
        if arg == "--fetch":
            get = True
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
