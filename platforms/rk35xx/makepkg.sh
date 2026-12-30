# shellcheck shell=bash
cp "/tags/lt6911c-dkms-$LT6911C_TAG.tar.gz" lt6911c-dkms/
source /soc/makepkg.sh linux-rk35xx
build lt6911c-dkms
