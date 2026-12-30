# shellcheck shell=bash
mkdir -p "$KERNEL_STAGE_DIR/boot/overlay-user"
tar -xzOf "${lt_archive:?}" "lt6911c-dkms-${LT6911C_TAG#v}/overlays/radxa-zero3-lt6911c.dts" | \
  dtc -@ -I dts -O dtb -o "$KERNEL_STAGE_DIR/boot/overlay-user/radxa-zero3-lt6911c.dtbo" -
# Check the actual driver/DT combination, not just the input config.
for option in SERIAL_8250_CONSOLE SERIAL_8250_DW VIDEO_ROCKCHIP_CIF ROCKCHIP_IODOMAIN MMC_DW_ROCKCHIP; do
  grep -Fxq "CONFIG_$option=y" "$KERNEL_OBJ_DIR/.config"
done
for handler in query_dv_timings g_dv_timings s_dv_timings hdmi_notify; do
  grep -q " rkcif_${handler}$" "$KERNEL_OBJ_DIR/System.map"
done
merged="$KERNEL_OBJ_DIR/zero3-lt6911c.dtb"
fdtoverlay -i "$KERNEL_STAGE_DIR/boot/dtb/$BOOT_FDT_FILE" -o "$merged" \
  "$KERNEL_STAGE_DIR/boot/overlay-user/radxa-zero3-lt6911c.dtbo"
[[ $(fdtget "$merged" /aliases serial2) == /serial@fe660000 ]]
[[ $(fdtget "$merged" /serial@fe660000 status) == okay ]]
[[ $(fdtget "$merged" /fiq-debugger status) == disabled ]]
[[ $(fdtget "$merged" /rkcif_mipi_lvds status) == okay ]]
fdtget "$merged" /rkcif_mipi_lvds pikvm,lt6911c >/dev/null
[[ $(fdtget "$merged" /i2c@fe5b0000/lt6911c@2b compatible) == lontium,lt6911c ]]
fdtget "$merged" /mipi-csi2 pikvm,continuous-csi >/dev/null
[[ $(fdtget -t u "$merged" /mmc@fe2b0000 max-frequency) == 150000000 ]]
fdtget "$merged" /mmc@fe2b0000 sd-uhs-sdr104 >/dev/null
[[ $(fdtget -t x "$merged" /mmc@fe2b0000 pikvm,sd-io-domain) == "$(fdtget -t x "$merged" /syscon@fdc20000/io-domains phandle)" ]]
if fdtget "$merged" /mmc@fe2b0000 no-1-8-v 2>/dev/null; then exit 1; fi
