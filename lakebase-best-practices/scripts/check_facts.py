#!/usr/bin/env python3
"""Maintainer check for references/*.md (all source links) and the facts-*.md dates.

- Every URL in the reference files must resolve (HEAD, then GET as a fallback).
- Warns when the "Verified on YYYY-MM-DD" date is older than MAX_AGE_DAYS.

Exit code 1 if any link is broken. Standard library only, Python 3.9+.
Usage: python3 scripts/check_facts.py [--max-age-days 60] [--timeout 20]
"""
import argparse
import datetime as dt
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REFS = sorted((ROOT / "references").glob("*.md"))
FACTS = sorted((ROOT / "references").glob("facts-*.md"))
USER_AGENT = "Mozilla/5.0 (compatible; link-check)"
URL_RE = re.compile(r"https?://[^\s)>\]\"'`|]+")
DATE_RE = re.compile(r"[Vv]erified on[:\s]*(\d{4}-\d{2}-\d{2})")


def fetch(url, method, timeout):
    req = urllib.request.Request(url, method=method, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.status


def check(url, timeout):
    """Return (ok, detail)."""
    last = ""
    for method in ("HEAD", "GET"):
        try:
            status = fetch(url, method, timeout)
            if 200 <= status < 400:
                return True, str(status)
            last = str(status)
        except urllib.error.HTTPError as exc:
            last = "HTTP %s" % exc.code
        except Exception as exc:  # timeouts, DNS, TLS
            last = "%s: %s" % (type(exc).__name__, exc)
    return False, last


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--max-age-days", type=int, default=60)
    ap.add_argument("--timeout", type=int, default=20)
    args = ap.parse_args()

    if not FACTS:
        print("missing: references/facts-*.md")
        return 1
    text = "\n".join(p.read_text(encoding="utf-8") for p in REFS)
    facts_text = "\n".join(p.read_text(encoding="utf-8") for p in FACTS)

    urls = sorted({u.rstrip(".,;:") for u in URL_RE.findall(text)})
    broken = 0
    for url in urls:
        ok, detail = check(url, args.timeout)
        print("%-6s %s  (%s)" % ("ok" if ok else "BROKEN", url, detail))
        if not ok:
            broken += 1

    dates = [dt.date.fromisoformat(d) for d in DATE_RE.findall(facts_text)]
    today = dt.date.today()
    if not dates:
        print("WARN   no 'Verified on YYYY-MM-DD' date found in facts-*.md")
    else:
        oldest = min(dates)
        age = (today - oldest).days
        level = "WARN  " if age > args.max_age_days else "ok    "
        print("%s oldest 'Verified on' date is %s (%d days ago, limit %d)"
              % (level, oldest, age, args.max_age_days))

    print("%d URLs checked, %d broken" % (len(urls), broken))
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
