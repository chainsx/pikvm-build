#!/usr/bin/env bash
# The only networked pacman sync. Never install from these mutable databases.
set -Eeuo pipefail
docker=${DOCKER:-docker}
base=pikvm-$ARCH-arch:resolver
printf 'FROM scratch\nADD arch-%s-%s.tar /\n' "$BOARD" "$ARCH" | \
  "$docker" build --network=none -f - -t "$base" .pi-builder/base
"$docker" run --rm -e ARCH_DIST_REPO_URL -e ARCH_PIKVM_REPO_URL -e ARCH_PIKVM_REPO_BOARD \
  -v "$PWD/docker/arch/targets.sh:/targets.sh:ro" "$base" bash /targets.sh resolve \
  > "$LOCK_DIR/arch-packages.lock"
scripts/arch-lock.py "$LOCK_DIR/arch-packages.lock"
