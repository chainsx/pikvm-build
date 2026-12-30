#!/usr/bin/env bash
set -Eeuo pipefail
docker=${DOCKER:-docker}
ctx=build/arch-context
ln ".pi-builder/base/arch-$BOARD-$ARCH.tar" "$ctx/base.tar"
cp docker/arch/{prepare.sh,targets.sh,pikvm.asc} "$ctx/"
"$docker" build --network=none --tag "$ARCH_IMAGE" --file docker/arch/Dockerfile "$ctx"
