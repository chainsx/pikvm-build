#!/usr/bin/env bash
# Exercise the release-only path offline, including a moved tag and a stale
# package manifest. No write access to the real cache or lock files is needed.
set -Eeuo pipefail
root=$PWD
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
mkdir -p config bin build/packages
cp "$root/config/versions.env" config/
mkdir -p boards/zero3
cp "$root/boards/zero3/"{board.env,installed.lock} boards/zero3/
ln -s "$root/scripts" "$root/platforms" .
export BOARD=zero3
fetch=$root/scripts/fetch-tags.sh
versions=$root/scripts/package-versions.sh
reject() {
  if "$@" >output 2>&1; then
    echo "Unexpected success: $*" >&2
    exit 1
  fi
}

# Stand in for the archive server. Reject ambiguous and non-tag URLs, even
# when the supplied bytes would have the expected digest.
cat > bin/curl <<'STUB'
#!/usr/bin/env bash
set -eu
while [[ $# -gt 0 ]]; do
  case $1 in
    https://*) url=$1 ;;
    -o) shift; dest=$1 ;;
  esac
  shift
done
[[ $url =~ ^https://codeload.github.com/[^/]+/[^/]+/tar.gz/refs/tags/[^/]+$ ]]
echo "$url" >> requests
printf '%s' "$payload" > "$dest"
STUB
chmod +x bin/curl
export PATH="$PWD/bin:$PATH" payload=release
sha=$(printf '%s' "$payload" | sha256sum | cut -d' ' -f1)
sed -Ei "s/^((LT6911C|LIBV4L_RKMPP|V4L_UTILS|RKMPP|USTREAMER)_SHA256)=.*/\\1=$sha/" config/versions.env
reject "$fetch" # No implicit network fallback.
[[ ! -e requests ]]
"$fetch" --vendor-update
[[ $(sort -u requests | wc -l) == 5 ]]
"$fetch" --list | cut -d' ' -f1 | diff -u requests -
# RK628D is built into the Firefly BSP. It must not depend on the LT6911C
# release, and a damaged early DTB must fail before reusing a firmware cache.
(
  export BOARD=station-p2-rk628d
  mkdir -p "boards/$BOARD"
  cp "$root/boards/$BOARD/"{board.env,installed.lock,blobs.sha256} "boards/$BOARD/"
  cp -r "$root/vendor/firmware" vendor/
  "$versions" --installed "boards/$BOARD/installed.lock"
  "$fetch" --list | cut -d' ' -f1 | diff -u <(grep -v lt6911c requests) -
  "$fetch" --check
  source scripts/target.sh
  printf 'bad dtb' > "vendor/firmware/$BLOBS_REF/rk-kernel/rk-kernel.dtb"
  reject "$fetch" --driver-only
  grep -q 'rk-kernel.dtb: FAILED' output
)
payload=changed
"$fetch" # Cached verified inputs still work offline.
[[ $(wc -l < requests) == 5 ]]
reject "$fetch" --vendor-update
grep -q 'FAILED' output
"$fetch" --check # Failed refresh cannot replace the reviewed snapshot.
mpp=(vendor/sources/mpp-*.tar.gz)
[[ ${#mpp[@]} == 1 && -f ${mpp[0]} ]]
printf 'broken' > "${mpp[0]}"
reject "$fetch" --check
reject "$fetch" # The verified build cache must not mask damage.
rm "${mpp[0]}"
reject "$fetch"
[[ $(wc -l < requests) == 6 ]]
for bad in main master latest refs/heads/v1 '../v1' 'v1?branch'; do
  sed "s|^RKMPP_TAG=.*|RKMPP_TAG=$bad|" "$root/config/versions.env" > config/versions.env
  reject "$fetch" --list
done
cp "$root/config/versions.env" config/
reject "$root/scripts/checkout.sh" /nonexistent main bad-revision

# For tagged checkouts, an identically named branch, a missing tag
# with its commit already cached, and a moved release must not be accepted.
checkout=$root/scripts/checkout.sh
git init -q -b main upstream
commit() {
  git -C upstream -c user.name=Test -c user.email=test@example.invalid commit -q --allow-empty -m "$1"
  git -C upstream rev-parse HEAD
}
release=$(commit release)
git -C upstream -c user.name=Test -c user.email=test@example.invalid tag -a v1.0 -m release
other=$(commit branch)
git -C upstream branch v1.0 "$other"
"$checkout" "$PWD/upstream" "$release" loader v1.0
"$checkout" /nonexistent "$release" loader v1.0
reject "$checkout" "$PWD/upstream" "$release" loader v1.1
reject "$checkout" "$PWD/upstream" "$other" loader v1.0
git -C upstream tag -f v1.0 "$other"
reject "$checkout" "$PWD/upstream" "$release" fresh v1.0
grep -q 'does not match pinned commit' output

# The PiKVM loader is pinned to a commit after the upstream release.
"$checkout" "$PWD/upstream" "$other" pinned
commit newer >/dev/null
"$checkout" /nonexistent "$other" pinned
[[ $(git -C pinned rev-parse HEAD) == "$other" ]]
source scripts/target.sh
"$versions" | grep -Fx "uboot-$BOARD $UBOOT_VERSION-$UBOOT_PKGREL $UBOOT_REF"

"$versions" | cut -d' ' -f1,2 > build/packages/packages.txt
"$versions" --check build/packages/packages.txt
"$versions" --installed boards/zero3/installed.lock
sed -i 's/^lt6911c-dkms .*/lt6911c-dkms 0.0-0/' build/packages/packages.txt
reject "$versions" --check build/packages/packages.txt
reject "$versions" --update
cmp "$root/boards/zero3/installed.lock" boards/zero3/installed.lock
"$versions" | cut -d' ' -f1,2 > build/packages/packages.txt
sed -i 's/^rockchip-mpp .*/rockchip-mpp 0.0-0/' boards/zero3/installed.lock
reject "$versions" --installed boards/zero3/installed.lock
"$versions" --update
cmp "$root/boards/zero3/installed.lock" boards/zero3/installed.lock
echo 'Release tag and local version tests passed'
