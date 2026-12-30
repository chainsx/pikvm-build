# shellcheck shell=bash
# Arch uses /lib -> usr/lib. Keep that symlink intact when the kernel payload
# is overlaid into the Arch rootfs; extracting a real top-level lib directory
# would hide the dynamic loader and make every subsequent command fail.
mkdir -p "$KERNEL_STAGE_DIR/usr/lib"
mv "$KERNEL_STAGE_DIR/lib/modules" "$KERNEL_STAGE_DIR/usr/lib/modules"
rmdir "$KERNEL_STAGE_DIR/lib"
ln -s usr/lib "$KERNEL_STAGE_DIR/lib"

install -Dm0644 "$KERNEL_OBJ_DIR/arch/arm64/boot/Image" \
  "$KERNEL_STAGE_DIR/boot/Image"
install -Dm0644 "$KERNEL_OBJ_DIR/arch/arm64/boot/dts/$BOOT_FDT_FILE" \
  "$KERNEL_STAGE_DIR/boot/dtb/$BOOT_FDT_FILE"
# shellcheck source=/dev/null
source "$ROOT/$BOARD_DIR/stage-boot.sh"

# Ship a compact, self-contained external-module build tree. DKMS needs the
# kernel Makefiles, generated headers, architecture headers and modpost tools;
# it does not need every in-tree driver, documentation file or DTS source.
# Keeping only those inputs also prevents source-control metadata from leaking
# into the target root filesystem.
header_dir="$KERNEL_STAGE_DIR/usr/src/linux-headers-${kernel_release:?}"
mkdir -p "$header_dir"
rsync -a --exclude=.git --exclude=.github "$KERNEL_SOURCE_DIR"/ "$header_dir/"
rsync -a --exclude=source \
  --exclude='vmlinux*' --exclude='.vmlinux*' --exclude='.tmp*' \
  --exclude='.btf*' --exclude='built-in.a*' --exclude='.built-in*' \
  --exclude='System.map' --exclude='modules.*' --exclude='.modules.*' \
  --exclude='*.cmd' "$KERNEL_OBJ_DIR"/ "$header_dir/"
# Only the generic build machinery and architecture/include headers are needed
# for an out-of-tree DKMS module. In-tree implementation sources and generated
# kernel link products add gigabytes but do not participate in the build.
for optional_tree in \
  Documentation block certs crypto drivers fs init io_uring ipc kernel lib mm \
  net rust samples security sound tools usr virt; do
  rm -rf "$header_dir/$optional_tree"
done
find "$header_dir/arch" -mindepth 1 -maxdepth 1 ! -name arm64 -exec rm -rf {} +
find "$header_dir/arch/arm64" -mindepth 1 -maxdepth 1 \
  ! -name Makefile ! -name include -exec rm -rf {} +
rm -rf "$header_dir/source"
# The object-directory Makefile contains the host-only absolute source path;
# use the source tree's relocatable top-level Makefile instead.
install -m 0644 "$KERNEL_SOURCE_DIR/Makefile" "$header_dir/Makefile"
find "$header_dir" -maxdepth 1 -type f \
  \( -name 'vmlinux*' -o -name '.vmlinux*' -o -name '.tmp*' -o -name '.btf*' \
     -o -name 'built-in.a*' -o -name '.built-in*' -o -name 'System.map' \
     -o -name 'modules.*' -o -name '.modules.*' -o -name '*.cmd' \) -delete

# The board image is intentionally independent of the name of the source
# distribution. Replace that branding in the retained build inputs as well as
# in generated metadata; repository URLs in the build scripts remain intact.
while IFS= read -r -d '' text_file; do
  SOURCE_DISTRO="$SOURCE_DISTRO" perl -pi -e 's/\Q$ENV{SOURCE_DISTRO}\E/vendorx/ig' "$text_file"
done < <(grep -rIlZ -iF -- "$SOURCE_DISTRO" "$header_dir" 2>/dev/null || true)

rm -rf "$KERNEL_STAGE_DIR/usr/lib/modules/$kernel_release/build" \
       "$KERNEL_STAGE_DIR/usr/lib/modules/$kernel_release/source"
ln -s "/usr/src/linux-headers-$kernel_release" \
  "$KERNEL_STAGE_DIR/usr/lib/modules/$kernel_release/build"
ln -s "/usr/src/linux-headers-$kernel_release" \
  "$KERNEL_STAGE_DIR/usr/lib/modules/$kernel_release/source"
depmod -b "$KERNEL_STAGE_DIR" "$kernel_release"

rm -f "$ARTIFACT_DIR/kernel-rootfs.tar"
tar --sort=name --mtime='UTC 2024-01-01' --owner=0 --group=0 --numeric-owner \
  -cf "$ARTIFACT_DIR/kernel-rootfs.tar" -C "$KERNEL_STAGE_DIR" boot usr
printf '%s\n' "$kernel_release" > "$ARTIFACT_DIR/kernel-release"
