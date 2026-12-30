#!/usr/bin/env bash
# Only for managed build caches, never for a developer's working tree.
set -Eeuo pipefail
url=$1 ref=$2 dir=$3
[[ $ref =~ ^[0-9a-f]{40}$ ]] || { echo "Not a full revision: $ref" >&2; exit 1; }
if [[ ! -d $dir/.git ]]; then
  git init -q "$dir"
fi
if (( $# == 4 )); then
  tag="refs/tags/$4"
  git check-ref-format "$tag"
  if ! git -C "$dir" show-ref --verify --quiet "$tag"; then
    git -C "$dir" fetch --depth=1 --no-tags "$url" "$tag:$tag"
  fi
  [[ $(git -C "$dir" rev-parse "$tag^{commit}") == "$ref" ]] || {
    echo "$tag does not match pinned commit $ref" >&2; exit 1;
  }
elif ! git -C "$dir" cat-file -e "$ref^{commit}" 2>/dev/null; then
  git -C "$dir" fetch --depth=1 --no-tags "$url" "$ref"
fi
git -C "$dir" checkout -q --detach -f "$ref"
[[ $(git -C "$dir" rev-parse HEAD) == "$ref" ]]
