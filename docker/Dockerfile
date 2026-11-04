FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive LC_ALL=C

RUN apt-get update && apt-get install -y --no-install-recommends \
    git git-lfs gnupg flex bison build-essential zip unzip curl wget zlib1g-dev \
    gcc-multilib g++-multilib libc6-dev-i386 libncurses5 lib32ncurses-dev x11proto-core-dev \
    libx11-dev lib32z1-dev libgl1-mesa-dev libxml2-utils xsltproc fontconfig \
    python3 python-is-python3 bc ccache rsync lz4 xz-utils zstd cpio libssl-dev \
    openjdk-11-jdk-headless repo ca-certificates openssh-client sudo file tree \
    libtinfo5 libncurses5-dev imagemagick pngcrush schedtool squashfs-tools \
    liblz4-tool libelf-dev dos2unix patchelf \
    && rm -rf /var/lib/apt/lists/*

ARG UID=1000
ARG GID=1000
RUN groupadd -g ${GID} builder && useradd -m -u ${UID} -g ${GID} -s /bin/bash builder \
    && git config --system user.name "builder" \
    && git config --system user.email "builder@localhost" \
    && git config --system color.ui false \
    && git config --system --add safe.directory '*'

USER builder
WORKDIR /work
