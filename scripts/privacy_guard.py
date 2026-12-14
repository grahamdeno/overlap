#!/usr/bin/env python3
"""Fails CI if app code could reach the network or change the calendar on its own.

Overlap keeps everything on the iPhone. It only reads the calendar; app code never saves or removes events.
Usage: privacy_guard.py check | selftest
"""
import re
import sys
from pathlib import Path

FORBIDDEN = [
    (r"\.save\s*\(\s*\w*[Ee]vent", "EventKit save"),
    (r"\.remove\s*\(\s*\w*[Ee]vent", "EventKit remove"),
    (r"\bstore\.(save|remove|commit|reset)\b", "EventKit store write"),
    (r"\bURLSession\b", "network (URLSession)"),
    (r"\bNWConnection\b", "network (Network.framework)"),
    (r"\bURLRequest\b", "network request"),
    (r"import\s+(Firebase\w*|Mixpanel|Amplitude|Segment|Sentry|TelemetryDeck)", "analytics or crash SDK"),
]


def scan(text: str):
    hits = []
    for pattern, why in FORBIDDEN:
        for m in re.finditer(pattern, text):
            line = text.count("\n", 0, m.start()) + 1
            hits.append((line, why))
    return hits


def check() -> int:
    bad = 0
    # StoreKit (Overlap Pro) only in Services/Purchases.swift.
    for path in sorted(Path("App").rglob("*.swift")):
        if path.as_posix() != "App/Overlap/Services/Purchases.swift" and re.search(r"import\s+StoreKit", path.read_text(encoding="utf-8")):
            print(f"::error file={path}::StoreKit is only allowed in Services/Purchases.swift")
            bad += 1
    paths = sorted(Path("App/Overlap").rglob("*.swift")) + sorted(Path("App/OverlapWidgets").rglob("*.swift"))
    for path in paths:
        for line, why in scan(path.read_text(encoding="utf-8")):
            print(f"::error file={path},line={line}::{why} is not allowed in Overlap")
            bad += 1
    if bad:
        return 1
    print("Privacy guard: no network, analytics or calendar writes in app code.")
    return 0


def selftest() -> int:
    samples = {
        "try store.save(event, span: .thisEvent)": True,
        "let s = URLSession.shared": True,
        "import FirebaseAnalytics": True,
        "let draft = EKEvent(eventStore: store) // handed to Apple's editor": False,
        "model.save(person)": False,
    }
    ok = True
    for text, should_hit in samples.items():
        hit = bool(scan(text))
        if hit != should_hit:
            print(f"selftest failed for: {text}")
            ok = False
    print("Privacy guard selftest passed." if ok else "Privacy guard selftest FAILED.")
    return 0 if ok else 1


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "check"
    sys.exit(selftest() if mode == "selftest" else check())
