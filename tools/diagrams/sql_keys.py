"""Read keys and nullability from the core SCMS DDL's generated T-SQL format."""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def names(text):
    return tuple(column.strip().strip("[]") for column in text.split(","))


def read_keys(sql):
    tables = {}
    for table, body in re.findall(r"^CREATE TABLE dbo\.\[(\w+)\] \(\n(.*?)^\);", sql, re.M | re.S):
        fields = re.findall(r"^    \[(\w+)\] (.*?) (NOT NULL|NULL)\b", body, re.M)
        pk = names(re.search(r"PRIMARY KEY \(([^)]+)\)", body)[1])
        tables[table] = {"types": {name: sql_type for name, sql_type, _ in fields},
                         "nullable": {name: null == "NULL" for name, _, null in fields},
                         "pk": pk, "unique": [pk], "fks": []}
    for table, key in re.findall(r"ALTER TABLE dbo\.\[(\w+)\] ADD CONSTRAINT \[\w+\] UNIQUE \(([^)]+)\)", sql):
        tables[table]["unique"].append(names(key))
    for table, key, predicate in re.findall(
        r"CREATE UNIQUE INDEX \[\w+\] ON dbo\.\[(\w+)\]\s*\(([^)]+)\)([^;]*);", sql
    ):
        key = names(key)
        present = re.fullmatch(r"\s*WHERE \[?(\w+)\]? IS NOT NULL\s*", predicate)
        if not predicate.strip() or (present and present[1] in key):
            tables[table]["unique"].append(key)
    for table, constraint, fk, parent, target in re.findall(
        r"ALTER TABLE dbo\.\[(\w+)\] WITH CHECK ADD CONSTRAINT \[(\w+)\] FOREIGN KEY "
        r"\(([^)]+)\) REFERENCES dbo\.\[(\w+)\] \(([^)]+)\)", sql
    ):
        tables[table]["fks"].append((constraint, names(fk), parent, names(target)))
    return tables


def core_keys():
    return read_keys((ROOT / "db/02_tables.sql").read_text(encoding="utf-8"))


def ends(table, fk):
    """Return the crow's foot markers at the referencing and referenced ends."""
    child = "ERzeroToOne" if any(set(key) <= set(fk) for key in table["unique"]) else "ERzeroToMany"
    parent = "ERzeroToOne" if any(table["nullable"][col] for col in fk) else "ERmandOne"
    return child, parent
