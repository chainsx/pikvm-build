#!/usr/bin/env bash
# Qualify every release as refs/tags, even if a branch has the same name.
set -Eeuo pipefail
export LC_ALL=C
mode=${1:-all}
cache=build/downloads/tags
case $mode in
  all|--check|--driver-only|--list|--vendor-update) ;;
  *) echo "Unknown tag operation: $mode" >&2; exit 2 ;;
esac

fetch() {
  local repo=$1 tag=$2 sha=$3
  if ! [[ $tag =~ ^[a-zA-Z0-9][a-zA-Z0-9._+-]*$ && $tag =~ [0-9] &&
          $sha =~ ^[0-9a-f]{64}$ ]] || ! git check-ref-format "refs/tags/$tag"; then
    echo "Invalid release tag or SHA-256 for $repo: $tag" >&2
    exit 1
  fi
  local url="https://codeload.github.com/$repo/tar.gz/refs/tags/$tag"
  local file="vendor/sources/${repo##*/}-$tag.tar.gz"
  if [[ $mode == --list ]]; then
    echo "$url $sha"
    return
  fi
  # A missing or damaged snapshot must fail even with a warm cache.
  if [[ $mode == --vendor-update ]]; then
    mkdir -p vendor/sources
    echo "Fetching $url"
    (
      tmp=$(mktemp "vendor/sources/.download.XXXXXXXX")
      trap 'rm -f "$tmp"' EXIT
      curl --proto '=https' --retry 3 -fsSL "$url" -o "$tmp"
      echo "$sha  $tmp" | sha256sum --quiet -c -
      chmod 644 "$tmp"
      mv -T "$tmp" "$file"
    )
  fi
  [[ ! -L $file ]]
  echo "$sha  $file" | sha256sum -c -
  if [[ $mode == all || $mode == --driver-only ]]; then
    mkdir -p "$cache"
    install -m644 "$file" "$cache/${file##*/}"
  fi
}

source scripts/target.sh
source "$PLATFORM_DIR/tags.sh"
