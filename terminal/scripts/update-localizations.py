#!/usr/bin/env python3
"""Extract English localized(...) keys and check native translation tables."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--check", action="store_true", help="Check resources without rewriting the English tables")
args = parser.parse_args()
source = Path(__file__).resolve().parents[1] / "Sources/Brisa"
resources = source / "Resources"
quoted = r'"((?:\\.|[^"\\])*)"'
calls = re.compile(r'\blocalized\(\s*' + quoted)
table_argument = re.compile(r'\s*,\s*table:\s*' + quoted)
tables = {}
for file in sorted(source.glob("*.swift")):
    text = file.read_text()
    for call in calls.finditer(text):
        key = json.loads('"' + call[1] + '"')
        table = table_argument.match(text, call.end())
        name = json.loads('"' + table[1] + '"') if table else "Localizable"
        tables.setdefault(name, {}).setdefault(key, set()).add(file.name)


def read_table(file):
    if not file.exists():
        return {}
    result = subprocess.run(["plutil", "-convert", "json", "-o", "-", str(file)], check=True, capture_output=True)
    return json.loads(result.stdout)


def quote(text):
    return json.dumps(text, ensure_ascii=False)


def format_arguments(text):
    arguments = {}
    position = 0
    for match in re.finditer(r"%%|%(?:(\d+)\$)?(ld|@)", text):
        if match[0] == "%%":
            continue
        if match[1] is None:
            position += 1
        arguments[int(match[1]) if match[1] else position] = match[2]
    return arguments


problems = []
for table, entries in sorted(tables.items()):
    english = resources / "en.lproj" / (table + ".strings")
    plurals = read_table(english.with_suffix(".stringsdict"))
    expected = {key: key for key in entries if key not in plurals}
    if args.check:
        if read_table(english) != expected:
            problems.append(f"{english.relative_to(source)}: run scripts/update-localizations.py")
    else:
        lines = ["/* Generated English source strings. Run scripts/update-localizations.py to update. */", ""]
        for key in sorted(expected):
            lines += ["/* " + ", ".join(sorted(entries[key])) + " */", quote(key) + " = " + quote(key) + ";", ""]
        english.write_text("\n".join(lines))
    for language in sorted(resources.glob("*.lproj")):
        if language.name == "en.lproj":
            continue
        translated = read_table(language / (table + ".strings"))
        translated.update(read_table(language / (table + ".stringsdict")))
        for key in entries.keys() & translated.keys():
            if isinstance(translated[key], str) and format_arguments(key) != format_arguments(translated[key]):
                problems.append(f"{language.name}/{table}: mismatched format arguments for {key!r}")
        for key in sorted(entries.keys() - translated.keys()):
            problems.append(f"{language.name}/{table}: missing {key!r}")

for problem in problems:
    print(problem, file=sys.stderr)
print(f"Checked {sum(map(len, tables.values()))} source strings in {len(tables)} tables.")
sys.exit(bool(problems))
