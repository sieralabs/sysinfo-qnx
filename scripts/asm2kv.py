#!/usr/bin/env python3
"""Extract probe constants from AArch64 assembly into KEY=VALUE form."""
import re
import sys
from pathlib import Path

if len(sys.argv) != 3:
    print("usage: asm2kv.py INPUT.s OUTPUT.txt", file=sys.stderr)
    raise SystemExit(2)

text = Path(sys.argv[1]).read_text()
out = []
pattern = re.compile(
    r"(?:^|\n)\s*\.globl\s+v_([A-Z0-9_]+).*?\n\s*v_\1:\s*\n(?:\s*\.(?:zero|space)\s+\d+\s*\n)?\s*\.(?:quad|xword|word|long)\s+([^\s#]+)",
    re.DOTALL,
)
for key, raw in pattern.findall(text):
    raw = raw.strip().rstrip(",")
    try:
        value = int(raw, 0)
    except ValueError:
        continue
    out.append(f"{key}={value}")

if not out:
    # Some GCC versions place the label before .globl or use a type directive.
    blocks = re.split(r"(?=\n\s*\.globl\s+v_)|(?=\nv_)", text)
    for block in blocks:
        match = re.search(r"v_([A-Z0-9_]+):", block)
        if not match:
            continue
        value_match = re.search(r"\.(?:quad|xword|word|long)\s+([^\s#]+)", block)
        if not value_match:
            continue
        try:
            value = int(value_match.group(1).strip().rstrip(","), 0)
        except ValueError:
            continue
        out.append(f"{match.group(1)}={value}")

seen = set()
lines = []
for line in out:
    key = line.split("=", 1)[0]
    if key not in seen:
        seen.add(key)
        lines.append(line)

if not lines:
    print(f"no probe constants found in {sys.argv[1]}", file=sys.stderr)
    raise SystemExit(1)

Path(sys.argv[2]).write_text("\n".join(lines) + "\n")
