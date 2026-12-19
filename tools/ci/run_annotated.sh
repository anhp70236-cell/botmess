#!/usr/bin/env bash
# Run a CI command and, when it fails, emit compiler/test failure blocks as
# GitHub Actions annotations so failures are readable via check-run annotations.
set -uo pipefail

title="${1:-ci}"
shift

log=$(mktemp "${RUNNER_TEMP:-/tmp}/annotated.XXXXXX.log")
trap 'rm -f "$log"' EXIT

"$@" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
if [ "$status" -eq 0 ]; then
  exit 0
fi

python3 - "$log" "$title" <<'PY'
import pathlib, re, sys

lines = pathlib.Path(sys.argv[1]).read_text(errors="replace").splitlines()
title = sys.argv[2]

blocks = []
for i, line in enumerate(lines):
    if re.match(r"^(error(\[E\d+\])?:|warning:|thread '.*' panicked|panicked at|---- .* stdout ----|FAILED)", line):
        if "could not compile" in line or "due to " in line:
            continue
        blocks.append("\n".join(lines[i : i + 16]))
        if len(blocks) >= 18:
            break

if not blocks:
    blocks.append("\n".join(lines[-40:]))

chunks = []
cur = ""
for b in blocks:
    if len(cur) + len(b) + 2 > 2800 and cur:
        chunks.append(cur)
        cur = b
    else:
        cur = f"{cur}\n\n{b}" if cur else b
if cur:
    chunks.append(cur)

for idx, chunk in enumerate(chunks[:15], 1):
    level = "error" if idx <= 9 else "warning"
    esc = chunk.replace("%", "%25").replace("\r", "").replace("\n", "%0A")
    print(f"::{level} title={title} ({idx})::{esc}")
PY

exit "$status"
