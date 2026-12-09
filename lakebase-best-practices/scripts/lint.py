#!/usr/bin/env python3
"""Maintainer lint for the lakebase-best-practices skill.

Checks:
  1. Size limits: SKILL.md <= 90 lines; references/*.md <= 150 lines and
     <= 9,000 characters; examples/*.md <= 80 lines and <= 6,000 characters.
  2. Frontmatter description <= 60 words.
  3. Every file SKILL.md points to (references/, examples/, scripts/) exists.
  4. Rule IDs defined in references are unique.
  5. Every rule ID cited anywhere (references, examples, evals, SKILL.md) is defined.
  6. No file contains an em dash.

Exit code 1 on any failure. Standard library only, Python 3.9+.
Usage: python3 scripts/lint.py
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIMITS = {
    "SKILL.md": (90, None),
    "references": (150, 9000),
    "examples": (80, 6000),
}
# Rule ID prefixes used by the skill. DEC-1 is defined in SKILL.md.
PREFIXES = ("PLACE", "SIZE", "HA", "REPL", "REC", "SCH", "SRCH", "SYNC", "CDF", "UC",
            "CONN", "SEC", "TF", "DAB", "CLI", "BR", "CI", "TS", "COST", "MIG", "API", "DEC")
ID_RE = re.compile(r"\b(?:%s)-\d+\b" % "|".join(PREFIXES))
DEF_RE = re.compile(r"^\|\s*((?:%s)-\d+)\s*\|" % "|".join(PREFIXES), re.M)
RANGE_RE = re.compile(r"\b(%s)-(\d+) (?:to|through) (?:\1-)?(\d+)\b" % "|".join(PREFIXES))
PATH_RE = re.compile(r"`((?:references|examples|scripts|evals)/[A-Za-z0-9_.\-]+)`")
EM_DASH = chr(0x2014)

errors = []


def err(msg):
    errors.append(msg)


def read(path):
    return path.read_text(encoding="utf-8")


def check_sizes():
    skill = ROOT / "SKILL.md"
    if not skill.exists():
        err("SKILL.md is missing")
    else:
        n = len(read(skill).splitlines())
        if n > LIMITS["SKILL.md"][0]:
            err("SKILL.md has %d lines (limit %d)" % (n, LIMITS["SKILL.md"][0]))
    for folder in ("references", "examples"):
        max_lines, max_chars = LIMITS[folder]
        for path in sorted((ROOT / folder).glob("*.md")):
            text = read(path)
            n = len(text.splitlines())
            if n > max_lines:
                err("%s/%s has %d lines (limit %d)" % (folder, path.name, n, max_lines))
            if len(text) > max_chars:
                err("%s/%s has %d characters (limit %d)" % (folder, path.name, len(text), max_chars))


def check_description():
    skill = ROOT / "SKILL.md"
    if not skill.exists():
        return
    m = re.search(r"^description:\s*(.+)$", read(skill), re.M)
    if not m:
        err("SKILL.md frontmatter has no description")
        return
    words = len(m.group(1).strip().strip('"').split())
    if words > 60:
        err("description has %d words (limit 60)" % words)


def check_router_targets():
    skill = ROOT / "SKILL.md"
    if not skill.exists():
        return
    for rel in sorted(set(PATH_RE.findall(read(skill)))):
        if "*" in rel:
            continue
        if not (ROOT / rel).exists():
            err("SKILL.md points to missing file: %s" % rel)
    # Bare file names in the router, e.g. `connections-auth.md`.
    for name in sorted(set(re.findall(r"`([a-z0-9\-]+\.md)`", read(skill)))):
        if not (ROOT / "references" / name).exists() and not (ROOT / "examples" / name).exists():
            err("SKILL.md points to missing reference: %s" % name)


def all_text_files():
    files = [ROOT / "SKILL.md"]
    for folder in ("references", "examples", "evals", "scripts"):
        files += sorted(p for p in (ROOT / folder).glob("*") if p.is_file())
    return [p for p in files if p.exists()]


def check_rule_ids():
    defined = {}
    sources = sorted((ROOT / "references").glob("*.md")) + [ROOT / "SKILL.md"]
    for path in sources:
        if not path.exists():
            continue
        for rule_id in DEF_RE.findall(read(path)):
            if rule_id in defined:
                err("rule %s defined in both %s and %s" % (rule_id, defined[rule_id], path.name))
            defined[rule_id] = path.name
    # DEC-1 may be defined in prose in SKILL.md.
    skill = ROOT / "SKILL.md"
    if skill.exists() and "DEC-1" in read(skill):
        defined.setdefault("DEC-1", "SKILL.md")

    for path in all_text_files():
        if path.name in ("lint.py", "check_facts.py"):
            continue
        text = read(path)
        cited = set(ID_RE.findall(text))
        for prefix, start, end in RANGE_RE.findall(text):
            cited.update("%s-%d" % (prefix, i) for i in range(int(start), int(end) + 1))
        for rule_id in sorted(cited - set(defined)):
            err("%s cites undefined rule %s" % (path.relative_to(ROOT), rule_id))
    return defined


def check_em_dash():
    for path in all_text_files():
        if path.name == "lint.py":
            continue
        if EM_DASH in read(path):
            err("%s contains an em dash" % path.relative_to(ROOT))


def main():
    check_sizes()
    check_description()
    check_router_targets()
    defined = check_rule_ids()
    check_em_dash()
    for e in errors:
        print("FAIL  " + e)
    print("%d rule IDs defined, %d problems" % (len(defined), len(errors)))
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
