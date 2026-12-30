# PiKVM Station P2 (RK3568 + RK628D), direct kernel boot without an initramfs.
test -n "${distro_bootpart}" || setenv distro_bootpart 1
echo "PiKVM: Station P2 boot script on ${devtype} ${devnum}:${distro_bootpart}"

setenv fdtfile rockchip/rk3568-firefly-roc-pc-se_tf-hdmi-mipi-rk628.dtb
setenv serialcon ttyS2
setenv verbosity 7
setenv extraargs cma=256M
setenv load_addr 0x07000000
if load ${devtype} ${devnum}:${distro_bootpart} ${load_addr} bootEnv.txt; then
    echo "Importing Station P2 boot environment"
    env import -t -r ${load_addr} ${filesize} || exit 1
fi

# Resolve PIROOT here, even when a resident U-Boot bypasses our bootcmd.
setenv rootuuid
part uuid ${devtype} ${devnum}:3 rootuuid || exit 1
test -n "${rootuuid}" || exit 1
setenv bootargs "root=PARTUUID=${rootuuid} ro rootwait rootfstype=ext4 earlycon=uart8250,mmio32,0xfe660000 console=tty1 console=${serialcon},1500000n8 consoleblank=0 loglevel=${verbosity} ${extraargs}"

# Leave the vendor loader's live rk-kernel.dtb at 0x08300000 intact.
setenv kernel_addr_r 0x02000000
setenv fdt_addr_r 0x08000000
echo "PiKVM: loading Image and ${fdtfile}, root=PARTUUID=${rootuuid}"
load ${devtype} ${devnum}:${distro_bootpart} ${kernel_addr_r} Image || exit 1
load ${devtype} ${devnum}:${distro_bootpart} ${fdt_addr_r} dtb/${fdtfile} || exit 1
booti ${kernel_addr_r} - ${fdt_addr_r}
