#!/usr/bin/env bash
# Compare actual pacman transactions against reviewed manifests, including
# transitive dependencies and package releases. Updating is always explicit.
set -Eeuo pipefail
if [[ ${UPDATE_LOCK:-0} == 1 ]]; then
  [[ $2 == build/locks/*.lock ]]
  mkdir -p build/locks
  cp "$1" "$2"
elif ! diff -u "$2" "$1"; then
  echo "Dependency drift ($2). Use a matching mirror or review 'make update-lock' and commit the diff." >&2
  exit 1
fi
