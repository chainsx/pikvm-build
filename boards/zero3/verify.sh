# shellcheck shell=bash
kernel=$(cat kernel-release)
source /soc-tests/verify.sh
[[ $kernel == "$KERNEL_VERSION-vendor-rk35xx" ]]
pacman -Qo /boot/{Image.lz4,boot.scr,bootEnv.txt,overlay-user/radxa-zero3-lt6911c.dtbo} \
  "/usr/src/lt6911c-$LT6911C_VERSION/dkms.conf"
dkms status -m lt6911c -v "$LT6911C_VERSION" -k "$kernel" | grep -F ': installed'
[[ $(modinfo -k "$kernel" -F vermagic lt6911c) == "$kernel "* ]]
[[ $(find /boot -maxdepth 1 -iname '*env.txt') == /boot/bootEnv.txt ]]
grep -Fxq 'use_initrd=no' /boot/bootEnv.txt
grep -Fxq 'serialcon=ttyS2' /boot/bootEnv.txt
lz4 -dc /boot/Image.lz4 > /tmp/Image
grep -aFq 'keeping async notifier for LT6911C' /tmp/Image
grep -aFq 'No CSI blanking interval at stream start' /tmp/Image
grep -aFq 'HDMI dummy buffer too small for active pipeline' /tmp/Image
grep -Fxq lt6911c /usr/lib/modules-load.d/kvmd.conf
for script in /boot/boot.{cmd,scr}; do
  grep -aFq ' bootEnv.txt;' "$script"
  grep -aFq 'setenv kernel_addr_r 0x02000000' "$script"
  grep -aFq 'earlycon=uart8250,mmio32,0xfe660000 console=tty1 console=${serialcon},1500000n8' "$script"
  grep -aFq 'setenv fdtfile rockchip/rk3566-radxa-zero3.dtb' "$script"
done
# booti can use this address in place only with zero text_offset and flag 3.
[[ $(od -An -tu8 -j8 -N8 /tmp/Image) -eq 0 ]]
(( $(od -An -tu8 -j24 -N8 /tmp/Image) & 8 ))
rm /tmp/Image
grep -azFxq 'bootdelay=0' "${loader:?}"
grep -aFq "U-Boot SPL $UBOOT_VERSION-pikvm" "${loader:?}"
grep -aFq "U-Boot $UBOOT_VERSION-pikvm" "${loader:?}"
grep -aFq 'mmc dev 1 && load mmc 1:1 ${scriptaddr} boot.scr' "${loader:?}"
modinfo -k "$kernel" -F parm lt6911c | grep '^kvm_edid:'
python3 /board-tests/test-edid.py
