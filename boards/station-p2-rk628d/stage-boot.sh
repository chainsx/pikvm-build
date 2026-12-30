# shellcheck shell=bash
# Inspect the compiled tree, not a different ROC-PC-SE camera variant.
dtb=$KERNEL_OBJ_DIR/arch/arm64/boot/dts/$BOOT_FDT_FILE
bridge=/i2c@fe5d0000/rk628_csi_v4l2@50
[[ $(fdtget -t s "$dtb" "$bridge" compatible) == rockchip,rk628-csi-v4l2 ]]
[[ $(fdtget -t s "$dtb" /aliases mmc1) == /dwmmc@fe2b0000 ]]
[[ $(fdtget -t s "$dtb" /fiq-debugger status) == disabled ]]
[[ $(fdtget -t s "$dtb" /rkisp-vir0 status) == disabled ]]
[[ $(fdtget -t s "$dtb" /usbdrd/dwc3@fcc00000 dr_mode) == otg ]]
fdtget "$dtb" /rkcif_mipi_lvds pikvm,rk628
fdtget "$dtb" "$bridge" rockchip,rgb-to-yuv-full-range
fdtget "$dtb" "$bridge" rockchip,low-latency
[[ $(fdtget -t x "$dtb" /reserved-memory/optee@8400000 reg) == '0 8400000 0 1000000' ]]
fdtget "$dtb" /reserved-memory/optee@8400000 no-map
# Keep SDR104 and verify that CMD11 is ordered after the VCCIO3 notifier.
sd=/dwmmc@fe2b0000
iod=/syscon@fdc20000/io-domains
fdtget "$dtb" "$sd" sd-uhs-sdr104
[[ $(fdtget "$dtb" "$sd" max-frequency) == 150000000 ]]
[[ $(fdtget "$dtb" "$iod" status) == okay ]]
[[ $(fdtget "$dtb" "$sd" rockchip,io-domain) == "$(fdtget "$dtb" "$iod" phandle)" ]]
[[ $(fdtget "$dtb" "$sd" vqmmc-supply) == "$(fdtget "$dtb" "$iod" vccio3-supply)" ]]
for node in /serial@fe660000 /dwmmc@fe2b0000 /i2c@fe5d0000 /csi2-dphy0 /mipi-csi2 \
    /rkcif_mipi_lvds /rkcif@fdfe0000 /mpp-srv /rkvenc@fdf40000 /vepu@fdee0000 \
    /usbdrd /usbdrd/dwc3@fcc00000; do
  [[ $(fdtget -t s "$dtb" "$node" status) == okay ]] || { echo "Disabled: $node" >&2; exit 1; }
done
check_link() {
  local a b
  a=$(fdtget "$dtb" "$1" phandle)
  b=$(fdtget "$dtb" "$2" phandle)
  [[ $(fdtget "$dtb" "$1" data-lanes) == '1 2 3 4' ]]
  [[ $(fdtget "$dtb" "$2" data-lanes) == '1 2 3 4' ]]
  [[ $(fdtget "$dtb" "$1" remote-endpoint) == "$b" ]]
  [[ $(fdtget "$dtb" "$2" remote-endpoint) == "$a" ]]
}
check_link "$bridge/port/endpoint" /csi2-dphy0/ports/port@0/endpoint@0
check_link /csi2-dphy0/ports/port@1/endpoint@0 /mipi-csi2/ports/port@0/endpoint@1
check_link /mipi-csi2/ports/port@1/endpoint@0 /rkcif_mipi_lvds/port/endpoint

blobs=$ROOT/vendor/firmware/$BLOBS_REF
(cd "$blobs" && sha256sum -c "$ROOT/$BOARD_DIR/blobs.sha256")
[[ $(fdtget -t s "$blobs/rk-kernel/rk-kernel.dtb" / model) == "$(fdtget -t s "$dtb" / model)" ]]
install -m644 "$blobs/rk-kernel/rk-kernel.dtb" "$KERNEL_STAGE_DIR/boot/"
install -Dm644 -t "$KERNEL_STAGE_DIR/usr/lib/firmware/ap6275s" \
  "$blobs"/bcmdhd/ap6275s/{config.txt,nvram_ap6275s.txt,clm_bcm43752a2_ag.blob,fw_bcm43752a2_ag.bin}
grep -Fxq "setenv fdtfile $BOOT_FDT_FILE" "$ROOT/$BOARD_DIR/boot/boot.cmd"
install -m644 -t "$KERNEL_STAGE_DIR/boot" "$ROOT/$BOARD_DIR/boot/"{boot.cmd,bootEnv.txt}
# Firefly's source command expects 0xffffffff, not mainline's 0, to end the
# script length table. Use the mkimage from the same vendor U-Boot tree.
"${UBOOT_SOURCE_DIR:?}/tools/mkimage" -A arm64 -T script -C none \
  -d "$KERNEL_STAGE_DIR/boot/boot.cmd" "$KERNEL_STAGE_DIR/boot/boot.scr"
