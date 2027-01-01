#!/usr/bin/env bash
set -euo pipefail

# The EC driver exists twice: as source in drivers/ec and as the kernel
# patches 0004 and 0005. Fails if the two differ.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
EC="$REPO/drivers/ec"
P="$REPO/patches/kernel/upstream/qcom-next"
[ -f "$EC/hp-omnibook-5-ec.c" ] && [ -d "$P" ] || { echo 'run: git submodule update --init' >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
git init -q "$work"
cat "$P"/0004-*.patch "$P"/0005-*.patch >"$work/p"
git -C "$work" -c core.autocrlf=false apply --include='Documentation/*' --include='drivers/platform/arm64/hp-*' p
bad=0
same() { diff --strip-trailing-cr -u "$1" "$2" || bad=1; }
same "$EC/hp-omnibook-5-ec.c" "$work/drivers/platform/arm64/hp-omnibook-5-ec.c"
for f in "$work"/Documentation/devicetree/bindings/*/*.yaml; do same "$EC/bindings/$(basename "$f")" "$f"; done
for f in "$work"/Documentation/ABI/testing/*; do same "$EC/ABI/$(basename "$f")" "$f"; done
[ "$bad" = 0 ] || { echo 'FAIL: drivers/ec and the kernel patches differ' >&2; exit 1; }
echo 'EC driver and kernel patches are the same'
