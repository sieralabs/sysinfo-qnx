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
lines = text.splitlines()
value_re = re.compile(r"^\s*\.(?:quad|xword|word|long)\s+([^\s#]+)")
zero_re = re.compile(r"^\s*\.(?:zero|space)\s+(\d+)")
label_re = re.compile(r"^v_([A-Z0-9_]+):")

for index, line in enumerate(lines):
    match = label_re.match(line)
    if not match:
        continue
    key = match.group(1)
    value = None
    for following in lines[index + 1 : index + 10]:
        if label_re.match(following) or re.match(r"^\s*\.globl\s+v_", following):
            break
        value_match = value_re.match(following)
        if value_match:
            raw = value_match.group(1).strip().rstrip(",")
            try:
                value = int(raw, 0)
            except ValueError:
                pass
            break
        zero_match = zero_re.match(following)
        if zero_match and int(zero_match.group(1)) > 0:
            value = 0
            break
    if value is not None:
        out.append(f"{key}={value}")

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
