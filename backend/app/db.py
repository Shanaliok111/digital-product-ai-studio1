import os, sqlite3
from pathlib import Path
from dotenv import load_dotenv

load_dotenv()
DB_PATH = os.getenv("DATABASE_PATH", "./studio.db")

SCHEMA = """
CREATE TABLE IF NOT EXISTS projects (
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 name TEXT NOT NULL,
 market TEXT NOT NULL DEFAULT 'USA',
 product_type TEXT NOT NULL DEFAULT 'printable',
 audience TEXT NOT NULL DEFAULT '',
 custom_instructions TEXT NOT NULL DEFAULT '',
 status TEXT NOT NULL DEFAULT 'research',
 brief TEXT NOT NULL DEFAULT '',
 draft TEXT NOT NULL DEFAULT '',
 created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
 updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS evidence (
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
 source_url TEXT NOT NULL,
 source_title TEXT NOT NULL DEFAULT '',
 notes TEXT NOT NULL DEFAULT '',
 demand_signal TEXT NOT NULL DEFAULT '',
 competition_signal TEXT NOT NULL DEFAULT '',
 created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
"""

def connect():
    Path(DB_PATH).parent.mkdir(parents=True, exist_ok=True)
    con = sqlite3.connect(DB_PATH)
    con.row_factory = sqlite3.Row
    con.execute("PRAGMA foreign_keys = ON")
    return con

def init_db():
    with connect() as con:
        con.executescript(SCHEMA + PLATFORM_SCHEMA)
        columns = {
            row["name"]
            for row in con.execute("PRAGMA table_info(projects)").fetchall()
        }
        if "custom_instructions" not in columns:
            con.execute(
                "ALTER TABLE projects ADD COLUMN custom_instructions TEXT NOT NULL DEFAULT ''"
            )
            con.commit()


PLATFORM_SCHEMA = '''
CREATE TABLE IF NOT EXISTS project_platforms (
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
 platform TEXT NOT NULL,
 selected INTEGER NOT NULL DEFAULT 0,
 status TEXT NOT NULL DEFAULT 'not_selected',
 approved_at TEXT NOT NULL DEFAULT '',
 updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
 UNIQUE(project_id, platform)
);
'''
