# A shared, network-isolated Arch base for makepkg, pi-builder and the OS.
FROM scratch
ADD base.tar /
COPY repo/ /locked/repo/
COPY arch-packages.lock pikvm.asc targets.sh prepare.sh /locked/
RUN bash /locked/prepare.sh
