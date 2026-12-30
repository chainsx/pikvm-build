# shellcheck shell=bash
if [[ ${mode:?} != --driver-only ]]; then
  fetch rockchip-linux/mpp "$RKMPP_TAG" "$RKMPP_SHA256"
  fetch gjasny/v4l-utils "$V4L_UTILS_TAG" "$V4L_UTILS_SHA256"
  fetch JeffyCN/libv4l-rkmpp "$LIBV4L_RKMPP_TAG" "$LIBV4L_RKMPP_SHA256"
  fetch pikvm/ustreamer "$USTREAMER_TAG" "$USTREAMER_SHA256"
fi
