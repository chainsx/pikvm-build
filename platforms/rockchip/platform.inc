# Shared makepkg recipe, sourced after the board-specific variables.
arch=(aarch64)
license=(GPL-3.0-or-later)
depends+=(kvmd "kvmd-lowlatency=$KVMD_VERSION-$LATENCY_PKGREL" sudo ustreamer
          "ustreamer-lowlatency=$USTREAMER_VERSION-$USTREAMER_PKGREL" python patch util-linux e2fsprogs
          "libv4l-rkmpp=$LIBV4L_RKMPP_VERSION-$LIBV4L_RKMPP_PKGREL")
backup=(etc/kvmd/switch-edid.hex)
source+=(main.yaml common.rules 99-kvmd-rkmpp.rules
         ustreamer-encoder rkmpp-mjpeg-encoder rkmpp-h264-encoder pikvm-rkmpp.conf
         99-kvmd-sysctl.conf switch-edid.hex bootconfig bootconfig.patch grow-msd
         bootconfig.conf otg-start.conf otg-start uart2.conf kvmd.sudoers playout.conf
         kvmd-start parallel.conf)
sha256sums+=(
  ded428caecebfefbad790bdd4dfdcb5da1ea48f382b144ed35bae768508b623b
  1682f8422d21a38338b96c9c48b45920338d5cd2f24ad42f9a731d9e82e11862
  644cc360b2c391f504e74f9dade08653675d0a2247139d8cb00e75a1d9852cb5
  2b2cf81056507702d9d6cfc32855ef06168ab23bf7ee89259d3ed17e72fd51af
  b752e296f976d1e6a07490231cb3d082447a8f5bcb06b5aef60a36c4c4e06ad1
  bd7712b74102542a60e3a032892b7ad8db0290f9515af1f8ae67716d750c37ad
  d7bfd06b70e54a02ce4ec4f1f955c26fcef3d519020f8ab5cc47f71a212ccf44
  6ef16809cc54b2ff53efcbb03d421a5a373d9d129edf3ca2d32b68a557645b92
  f102de708c413d5b02ed90f713d9ce54a1a00b3fd35be615cce55ec9d27b02cb
  2544b1014c317d212f2fbc18168436d16104ac8e9ad7126871171b091782c5aa
  35075b0d1284b46108d382133c7947a0f13b5313bb5480877549e056dc8f6260
  ba1f247ae393e023d633bd889145b239637ec18797576c7f8ceddb64fee48a02
  cd2601673e970958100b040959198574de370c254a2dcb8ab3f140080b21affd
  da81bdba4004c99ef638f2fe15247142999efecce3f10560485be4560a4741c6
  e9589367f8fc62c693b12bcce4754c0e35c7c51b5b2ba0e68fb4642e4f78065b
  549699feb964152e24cdf0ca4d511e0fde77d3f01ebc86bc5ee98e5d31d3d0f2
  f38a067602440c79da5ef63d08916926324c0a7440f0d56ce431a7f53bea86a7
  37ef285cc6f39eed893475edc7c8432548ae8da27172d36ad24ac3b228d1a4dd
  ad9571474540040363bb95301bed53b7f61ff0c2689e4907a696d0ef3b9900dd
  b8c65484e935a590c46544d4831a06c3a0fabd20ac5156bbb80a77422361c89c
)

prepare() {
  # Keep exact per-board partition checks in the installed first-boot script.
  sed -i "s/@MODEL@/$_model/;s/@PST@/$_pst_mib/;s/@ROOT@/$_root_mib/" grow-msd
}

package() {
  local lib="$pkgdir/usr/lib"
  install -Dm755 -t "$lib/pikvm" kvmd-start
  install -Dm644 -t "$lib/systemd/system/kvmd.service.d" parallel.conf
  install -Dm644 -t "$lib/systemd/system/kvmd-janus-static.service.d" playout.conf
  install -dm750 "$pkgdir/etc/sudoers.d"
  install -Dm440 kvmd.sudoers "$pkgdir/etc/sudoers.d/kvmd"
  install -Dm444 -t "$lib/kvmd" main.yaml platform
  install -Dm644 common.rules "$lib/udev/rules.d/99-kvmd-common.rules"
  install -Dm644 -t "$lib/udev/rules.d" 99-kvmd{,-rkmpp}.rules
  install -Dm755 -t "$lib/pikvm" ustreamer-encoder bootconfig grow-msd otg-start
  install -Dm644 -t "$lib/pikvm" bootconfig.patch
  install -Dm644 bootconfig.conf "$lib/systemd/system/kvmd-bootconfig.service.d/${pkgname#kvmd-platform-}.conf"
  # Enable login on package upgrade too, without relying on a generator.
  install -Dm644 -t "$lib/systemd/system/serial-getty@ttyS2.service.d" uart2.conf
  install -dm755 "$lib/systemd/system/getty.target.wants"
  ln -s ../serial-getty@.service "$lib/systemd/system/getty.target.wants/serial-getty@ttyS2.service"
  # Keep the regular config (including the live otgconf delay) unchanged.
  # The startup profile still accepts the user's /etc/kvmd overrides.
  install -Dm644 main.yaml "$lib/pikvm/otg-start.yaml"
  printf '\notg:\n    init_delay: 0.1\n    remote_wakeup: false\n' >> "$lib/pikvm/otg-start.yaml"
  install -Dm644 -t "$lib/systemd/system/kvmd-otg.service.d" otg-start.conf
  install -Dm644 -t "$lib/pikvm" rkmpp-{mjpeg,h264}-encoder
  install -Dm644 pikvm-rkmpp.conf "$lib/tmpfiles.d/pikvm-rkmpp.conf"
  install -Dm644 99-kvmd-sysctl.conf "$lib/sysctl.d/99-kvmd.conf"
  install -Dm644 modules-load.conf "$lib/modules-load.d/kvmd.conf"
  install -Dm644 switch-edid.hex "$pkgdir/etc/kvmd/switch-edid.hex"
}
