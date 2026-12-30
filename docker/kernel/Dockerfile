ARG DEBIAN_IMAGE
FROM ${DEBIAN_IMAGE}

ENV DEBIAN_FRONTEND=noninteractive \
    LC_ALL=C \
    LANG=C

ARG DEBIAN_SNAPSHOT
ARG UPDATE_LOCK=0
COPY config/toolchain.lock config/debian-packages.lock docker/kernel/install.sh /tmp/
RUN bash /tmp/install.sh && rm /tmp/toolchain.lock /tmp/debian-packages.lock /tmp/install.sh

WORKDIR /work
ENTRYPOINT ["/bin/bash"]
