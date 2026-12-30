# shellcheck shell=bash
source "$SOC_DIR/tags.sh"
[[ $BLOBS_REF =~ ^[0-9a-f]{40}$ ]]
if [[ ${mode:?} != --list ]]; then
  (cd "vendor/firmware/$BLOBS_REF" && sha256sum -c "$OLDPWD/$BOARD_DIR/blobs.sha256")
fi
