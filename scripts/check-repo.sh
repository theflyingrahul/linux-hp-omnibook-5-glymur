#!/usr/bin/env bash
set -uo pipefail

# Checks the repository itself, in a few seconds. Run it before you commit.
#   bash scripts/check-repo.sh

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
PY="$(command -v python3 || command -v python)"
bad=0
step() { if "${@:2}"; then echo "ok    $1"; else echo "FAIL  $1"; bad=1; fi; }
shell() { local f r=0; while read -r f; do bash -n "$f" || r=1; done < <(git ls-files '*.sh'); return "$r"; }
python() {
    git ls-files '*.py' | "$PY" -c 'import ast, sys
for f in sys.stdin.read().split("\n"):
    if f: ast.parse(open(f, encoding="utf-8").read(), f)'
}
text() { ! git ls-files -z '*.md' '*.sh' '*.py' '*.cfg' '*.ps1' | xargs -0 grep -lE $'\r$|[ \t]+$' --; }

if git submodule status | grep -q '^-'; then
    echo 'sub-repositories missing; run: git submodule update --init' >&2
    exit 1
fi
step 'shell syntax' shell
step 'python syntax' python
step 'no trailing spaces or CRLF' text
step 'documentation links' "$PY" -X utf8 scripts/check-links.py
step 'EC driver and patches' bash scripts/linux/check-ec-in-sync.sh
[ "$bad" = 0 ] && echo 'All checks passed.' || { echo 'Something failed.' >&2; exit 1; }
