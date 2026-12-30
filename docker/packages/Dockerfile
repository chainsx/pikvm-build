# Native Arch Linux ARM makepkg environment, not part of the installed image.
ARG ARCH_IMAGE
FROM ${ARCH_IMAGE}
RUN bash /locked/targets.sh makepkg \
    && useradd -m -s /bin/bash pkgbuild \
    && rm -rf /locked
