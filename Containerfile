# The recorded toolchain for the tactical QEMU build (plan/0010, call/0021).
#
# One distribution image with the QEMU build inputs the rig's target needs: the C toolchain and the
# base-devel group, glib and pixman (QEMU's required libraries), the per-target libraries the
# x86_64 softmmu build links when present, system meson and ninja (so the configure step never needs a
# pip bootstrap), and git/curl/xz/tar for the pinned tarball. Nothing in the image is version-pinned by
# hand: the image digest recorded in .host-software is the pin.
FROM docker.io/library/archlinux:base-devel

RUN pacman -Syu --noconfirm --needed \
        glib2 pixman dtc libslirp libcap-ng libseccomp libaio liburing numactl \
        snappy lzo zstd libpng libjpeg-turbo \
        meson ninja git curl xz tar python \
    && pacman -Scc --noconfirm

WORKDIR /src
