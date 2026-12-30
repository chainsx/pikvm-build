# shellcheck shell=bash
kernel=$(cat kernel-release)
source /soc-tests/verify.sh
[[ $kernel == "$FIREFLY_KERNEL_VERSION-firefly-rk35xx" ]]
for port in eth0 eth1; do
  profile="/etc/systemd/network/$port.network"
  grep -Fxq "Name=$port" "$profile"
  grep -Fxq 'DHCP=yes' "$profile"
  grep -Fxq 'ClientIdentifier=mac' "$profile"
done
grep -Fxq 'RouteMetric=10' /etc/systemd/network/eth0.network
grep -Fxq 'RouteMetric=20' /etc/systemd/network/eth1.network
pacman -Qo /boot/{Image,rk-kernel.dtb,boot.cmd,boot.scr,bootEnv.txt} "/boot/dtb/$BOOT_FDT_FILE" \
  /usr/lib/firmware/ap6275s/{config.txt,nvram_ap6275s.txt,clm_bcm43752a2_ag.blob,fw_bcm43752a2_ag.bin}
[[ ! -e /boot/extlinux/extlinux.conf && ! -e /boot/overlay-user ]]
if pacman -Q lt6911c-dkms 2>/dev/null || grep -q lt6911c /usr/lib/modules-load.d/kvmd.conf; then exit 1; fi
grep -Fxq 'serialcon=ttyS2' /boot/bootEnv.txt
grep -Fxq 'verbosity=7' /boot/bootEnv.txt
grep -Fq 'extraargs=cma=256M coherent_pool=1m systemd.gpt_auto=0 ' /boot/bootEnv.txt
grep -Fxq "setenv fdtfile $BOOT_FDT_FILE" /boot/boot.cmd
grep -Fq 'env import -t -r ${load_addr} ${filesize} || exit 1' /boot/boot.cmd
grep -Fxq 'part uuid ${devtype} ${devnum}:3 rootuuid || exit 1' /boot/boot.cmd
grep -Fxq 'test -n "${rootuuid}" || exit 1' /boot/boot.cmd
grep -Fq 'root=PARTUUID=${rootuuid} ro rootwait rootfstype=ext4' /boot/boot.cmd
grep -Fq 'earlycon=uart8250,mmio32,0xfe660000 console=tty1 console=${serialcon},1500000n8' /boot/boot.cmd
grep -Fxq 'setenv kernel_addr_r 0x02000000' /boot/boot.cmd
grep -Fxq 'setenv fdt_addr_r 0x08000000' /boot/boot.cmd
grep -Fxq 'booti ${kernel_addr_r} - ${fdt_addr_r}' /boot/boot.cmd
# Firefly's legacy script image: 64-byte header, length, 0xffffffff, commands.
[[ $(od -An -tx4 -j68 -N4 /boot/boot.scr) == *ffffffff ]]
cmp /boot/boot.cmd /boot/boot.scr 0 72
grep -azFxq 'bootdelay=2' "${loader:?}"
grep -aFq "U-Boot SPL $FIREFLY_UBOOT_VERSION(u-boot commit id: $FIREFLY_UBOOT_REF)" "$loader"
grep -aFq "U-Boot $FIREFLY_UBOOT_VERSION(u-boot commit id: $FIREFLY_UBOOT_REF)" "$loader"
grep -aFq 'load ${devtype} ${devnum}:${distro_bootpart} ${scriptaddr} boot.scr && source ${scriptaddr}' "${loader:?}"
# The ARM64 Image must boot in place at 0x02000000 and end below the boot environment buffer.
[[ $(od -An -tx4 -j56 -N4 /boot/Image) == *644d5241 ]]
[[ $(od -An -tu8 -j8 -N8 /boot/Image) -eq 0 ]]
(( $(od -An -tu8 -j24 -N8 /boot/Image) & 8 ))
image_size=$(od -An -tu8 -j16 -N8 /boot/Image)
(( image_size > 0 && 0x02000000 + image_size <= 0x07000000 ))
grep -aFq "${FIREFLY_KERNEL_REF:0:12}/" /boot/Image
grep -aFq 'rockchip,rk628-csi-v4l2' /boot/Image
grep -aFq 'pikvm,rk628' /boot/Image
grep -Fq 'stream_cif_mipi_id0' /usr/lib/udev/rules.d/99-kvmd.rules
grep -Fq 'KERNEL=="fcc00000.dwc3", ATTR{power/control}="on"' /usr/lib/udev/rules.d/99-kvmd.rules
udevadm verify /usr/lib/udev/rules.d/99-kvmd.rules
grep -Fxq 'kernel/drivers/media/i2c/rk628/rk628-csi.ko' "/usr/lib/modules/$kernel/modules.builtin"
for mod in libcomposite usb_f_hid usb_f_mass_storage nbd bcmdhd; do
  [[ $(modinfo -k "$kernel" -F vermagic "$mod") == "$kernel "* ]]
done
# kvmd-otg chowns this configfs attribute before it binds any HID or MSD function.
grep -azFxq forced_eject "$(modinfo -k "$kernel" -n usb_f_mass_storage)"
