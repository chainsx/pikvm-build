# shellcheck shell=bash
kernel=$(cat kernel-release)
source /soc-tests/verify.sh
[[ $kernel == "$FIREFLY_KERNEL_VERSION-firefly-rk35xx" ]]
pacman -Qo /boot/{Image,rk-kernel.dtb,extlinux/extlinux.conf} "/boot/dtb/$BOOT_FDT_FILE" \
  /usr/lib/firmware/ap6275s/{config.txt,nvram_ap6275s.txt,clm_bcm43752a2_ag.blob,fw_bcm43752a2_ag.bin}
[[ ! -e /boot/boot.scr && ! -e /boot/bootEnv.txt && ! -e /boot/overlay-user ]]
if pacman -Q lt6911c-dkms 2>/dev/null || grep -q lt6911c /usr/lib/modules-load.d/kvmd.conf; then exit 1; fi
grep -Fxq '    kernel /Image' /boot/extlinux/extlinux.conf
grep -Fxq "    fdt /dtb/$BOOT_FDT_FILE" /boot/extlinux/extlinux.conf
grep -Fq 'root=PARTUUID=${rootuuid} ro rootwait rootfstype=ext4' /boot/extlinux/extlinux.conf
grep -Fq 'console=tty1 console=ttyS2,1500000n8' /boot/extlinux/extlinux.conf
grep -Fq 'earlycon=uart8250,mmio32,0xfe660000' /boot/extlinux/extlinux.conf
grep -Fq 'loglevel=7' /boot/extlinux/extlinux.conf
grep -azFxq 'bootdelay=2' "${loader:?}"
grep -aFq "U-Boot SPL $FIREFLY_UBOOT_VERSION" "${loader:?}"
grep -aFq 'sysboot mmc 1:1 fat ${pxefile_addr_r} /extlinux/extlinux.conf' "${loader:?}"
# The ARM64 Image must boot in place at 0x02000000 and end below pxefile_addr_r.
[[ $(od -An -tx4 -j56 -N4 /boot/Image) == *644d5241 ]]
[[ $(od -An -tu8 -j8 -N8 /boot/Image) -eq 0 ]]
(( $(od -An -tu8 -j24 -N8 /boot/Image) & 8 ))
image_size=$(od -An -tu8 -j16 -N8 /boot/Image)
(( image_size > 0 && 0x02000000 + image_size <= 0x07000000 ))
grep -aFq "${FIREFLY_KERNEL_REF:0:12}/" /boot/Image
grep -aFq 'rockchip,rk628-csi-v4l2' /boot/Image
grep -aFq 'pikvm,rk628' /boot/Image
grep -Fq 'stream_cif_mipi_id0' /usr/lib/udev/rules.d/99-kvmd.rules
grep -Fxq 'kernel/drivers/media/i2c/rk628/rk628-csi.ko' "/usr/lib/modules/$kernel/modules.builtin"
for mod in libcomposite usb_f_hid usb_f_mass_storage nbd bcmdhd; do
  [[ $(modinfo -k "$kernel" -F vermagic "$mod") == "$kernel "* ]]
done
