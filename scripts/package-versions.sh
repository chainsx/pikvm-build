#!/usr/bin/env bash
# Expected package versions are independent of what makepkg actually produced.
set -Eeuo pipefail
export LC_ALL=C
source scripts/target.sh
versions() {
  source "$PLATFORM_DIR/versions.sh"
}
case ${1:-} in
  '') versions ;;
  --check) versions | cut -d' ' -f1,2 | diff -u - "$2" ;;
  --installed)
    versions | awk 'NR == FNR {localpkg[$1]=1; next} $1 in localpkg' - "$2" |
      diff -u <(versions | cut -d' ' -f1,2) - ;;
  --update)
    # Only substitute versions of verified packages, never add/remove rows or
    # re-resolve packages from the distribution repositories.
    "$0" --check build/packages/packages.txt
    awk 'NR == FNR {ver[$1]=$2; next} $1 in ver {$2=ver[$1]} 1' \
      build/packages/packages.txt "$BOARD_DIR/installed.lock" > build/installed.local
    "$0" --installed build/installed.local
    cp build/installed.local "$BOARD_DIR/installed.lock" ;;
  *) exit 2 ;;
esac
