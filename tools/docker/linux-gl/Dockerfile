# Linux GL test image (T13b): V at the pinned commit, SDL3 built from
# source, Mesa's llvmpipe software renderer and Xvfb. Run commands in it
# with `v run tools/linux.vsh -- <command>`; the repo is mounted at
# /src/volery (the directory must be named volery, docs/modules.md).
FROM ubuntu:24.04

ARG V_COMMIT
ARG SDL3_TAG=release-3.4.20

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential ca-certificates cmake git ninja-build pkg-config \
        libgl-dev libegl-dev libgl1-mesa-dri libglx-mesa0 mesa-utils \
        libx11-dev libxext-dev libxrandr-dev libxcursor-dev libxfixes-dev \
        libxi-dev libxss-dev libxtst-dev libxkbcommon-dev \
        xvfb xauth \
    && rm -rf /var/lib/apt/lists/*

# SDL3, X11 video only (no Wayland, audio or camera backends are needed
# for the GL spike).
RUN git clone --depth 1 --branch "${SDL3_TAG}" https://github.com/libsdl-org/SDL.git /tmp/SDL \
    && cmake -S /tmp/SDL -B /tmp/SDL/build -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DSDL_WAYLAND=OFF -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF \
    && cmake --build /tmp/SDL/build && cmake --install /tmp/SDL/build \
    && ldconfig && rm -rf /tmp/SDL

# V at the pin from .v-version (tools/linux.vsh passes it).
RUN test -n "${V_COMMIT}" \
    && git clone https://github.com/vlang/v /opt/v \
    && git -C /opt/v checkout "${V_COMMIT}" \
    && make -C /opt/v \
    && ln -s /opt/v/v /usr/local/bin/v
ENV LIBGL_ALWAYS_SOFTWARE=1

WORKDIR /src/volery
