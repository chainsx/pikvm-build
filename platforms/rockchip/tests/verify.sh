# shellcheck shell=bash
loader=/usr/lib/u-boot/$BOARD/u-boot-rockchip.bin
grep -Fxq "PIKVM_BOARD=$BOARD" /usr/lib/kvmd/platform
pacman -Qo "$loader" /usr/lib/kvmd/{main.yaml,platform} \
  /etc/sudoers.d/kvmd /usr/lib/pikvm/lowlatency/{health.py,server.py,stream.js,stream_media.js,stream_janus.js,mouse.js} \
  /usr/lib/systemd/system/{kvmd,kvmd-media,kvmd-nginx}.service.d/lowlatency.conf \
  /usr/lib/pikvm/{ustreamer,ustreamer-encoder,bootconfig,bootconfig.patch,grow-msd,otg-start,otg-start.yaml} \
  /usr/lib/pikvm/kvmd-start /usr/lib/systemd/system/kvmd.service.d/parallel.conf \
  /usr/lib/pikvm/libjanus_ustreamer.so /usr/lib/systemd/system/kvmd-janus-static.service.d/playout.conf \
  /usr/lib/systemd/system/kvmd-otg.service.d/otg-start.conf \
  /usr/lib/systemd/system/serial-getty@ttyS2.service.d/uart2.conf \
  /usr/lib/systemd/system/getty.target.wants/serial-getty@ttyS2.service \
  /usr/lib/systemd/system/kvmd-bootconfig.service.d/"$BOARD".conf /opt/rkmpp/lib/librockchip_mpp.so \
  /opt/rkmpp/lib/libv4l/{v4l2convert.so,plugins/libv4l-rkmpp.so}
grep -aFq PIKVM_ZERO_PLAYOUT /usr/lib/pikvm/libjanus_ustreamer.so
ldd /usr/lib/pikvm/libjanus_ustreamer.so > /tmp/plugin-libs
! grep -q 'not found' /tmp/plugin-libs || exit 1
for label in PIBOOT PIROOT PIPST PIMSD; do grep -q "^LABEL=$label " /etc/fstab; done
grep -Fxq FIRST_BOOT=1 /boot/pikvm.txt
grep -Fq 'console=tty1 console=ttyS2,1500000n8' /boot/cmdline.txt
echo "$(awk '$2=="u-boot-rockchip.bin" {print $1}' firmware.sha256)  $loader" | sha256sum -c -
grep -azFxq 'bootdelay=0' "$loader"
for unit in serial-getty@ttyS2 kvmd-bootconfig kvmd-otg kvmd kvmd-media kvmd-nginx kvmd-janus-static kvmd-pst systemd-networkd systemd-timesyncd; do
  systemctl is-enabled --quiet "$unit.service"
done
[[ $(systemctl is-enabled systemd-networkd-wait-online.service) == disabled ]]
[[ $(systemctl is-enabled kvmd-janus.service) == disabled ]]
systemd-analyze verify serial-getty@ttyS2.service kvmd-bootconfig.service kvmd-otg.service \
  kvmd.service kvmd-media.service kvmd-nginx.service kvmd-janus-static.service
visudo -cf /etc/sudoers
[[ $(stat -c '%U:%G:%a' /etc/sudoers.d/kvmd) == root:root:440 ]]
python3 /soc-tests/test-stream.py
python3 /soc-tests/test-serial.py
python3 /soc-tests/test-otg.py
kvmd-otg -m | grep -Fx '    init_delay: 3.0'
/usr/lib/pikvm/bootconfig --check
id -nG kvmd | grep -w video
for hook in 21-systemd-tmpfiles 36-systemd-modules-load; do
  [[ -f /usr/share/libalpm/hooks/$hook.hook && ! -e /etc/pacman.d/hooks/$hook.hook ]]
done
udevadm verify /usr/lib/udev/rules.d/99-kvmd-rkmpp.rules
systemd-tmpfiles --create --prefix=/dev /usr/lib/tmpfiles.d/pikvm-rkmpp.conf
for device in /dev/video-enc-{mjpeg,h264}; do runuser -u kvmd -- test -r "$device"; done
kvmd -m | grep -F /usr/lib/pikvm/ustreamer-encoder
# Resolve all symbols through the private ABI and check the software fallback
# forwards non-H.264 arguments even on a build host without a VPU.
export LD_LIBRARY_PATH=/opt/rkmpp/lib
[[ ! -e /opt/rkmpp/lib/libv4l/plugins/libv4l-mplane.so ]]
ldd -r /opt/rkmpp/lib/libv4l/{plugins/libv4l-rkmpp.so,v4l2convert.so} > /tmp/linkage
cat /tmp/linkage
if grep -Eq 'not found|undefined symbol' /tmp/linkage; then exit 1; fi
grep -q '=> /opt/rkmpp/lib/librockchip_mpp.so' /tmp/linkage
grep -q '=> /opt/rkmpp/lib/libv4l2.so' /tmp/linkage
LD_PRELOAD=/opt/rkmpp/lib/libv4l/v4l2convert.so /usr/lib/pikvm/ustreamer --version | grep -Fx "$USTREAMER_VERSION"
/usr/lib/pikvm/ustreamer-encoder --h264-unsupported --version
