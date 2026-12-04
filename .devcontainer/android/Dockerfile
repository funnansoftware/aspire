# Builds aspire's Android APK, and runs it on an emulator in the container where
# the host has KVM. It's linux/amd64 on any host: the Android SDK's build tools,
# the aapt2 that Gradle downloads, and the emulator are only published for
# x86_64 Linux. Docker Desktop on Apple silicon runs it through Rosetta.
FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive

# Base utilities and build tooling, and the JDK that Gradle and SDL's Java
# sources build with. The NDK builds everything for Android; g++ is for vcpkg,
# which needs a compiler for its host triplet's helper ports.
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    file \
    g++ \
    git \
    make \
    ninja-build \
    pkg-config \
    python3 \
    python3-venv \
    zip \
    unzip \
    xz-utils \
    tar \
    libarchive-tools \
    openjdk-17-jdk-headless \
    && rm -rf /var/lib/apt/lists/*

# Ubuntu's fix for CVE-2026-5704 has GNU tar create every file and directory
# through openat2, which Docker Desktop's x86_64 emulation on Apple silicon
# doesn't implement, so it extracts nothing ("Function not implemented"). Where
# that happens, put libarchive's bsdtar ahead of it on PATH, for the CMake
# install below and for the tools vcpkg downloads and unpacks with tar.
RUN mkdir -p /tmp/tar-probe/in /tmp/tar-probe/out \
    && touch /tmp/tar-probe/in/file \
    && bsdtar -czf /tmp/tar-probe/probe.tar.gz -C /tmp/tar-probe in \
    && if ! tar -xzf /tmp/tar-probe/probe.tar.gz -C /tmp/tar-probe/out 2>/dev/null; then \
           ln -s /usr/bin/bsdtar /usr/local/bin/tar; \
       fi \
    && rm -rf /tmp/tar-probe

# Keep this aligned with CMAKE_EXPERIMENTAL_CXX_IMPORT_STD and the other
# devcontainers. Gradle's externalNativeBuild finds this one on PATH.
ARG CMAKE_VERSION=4.4.2
RUN mkdir /tmp/cmake-install \
    && cd /tmp/cmake-install \
    && case "$(uname -m)" in x86_64|aarch64) arch="$(uname -m)" ;; *) exit 1 ;; esac \
    && curl -fsSLO "https://github.com/Kitware/CMake/releases/download/v${CMAKE_VERSION}/cmake-${CMAKE_VERSION}-linux-${arch}.tar.gz" \
    && curl -fsSLO "https://github.com/Kitware/CMake/releases/download/v${CMAKE_VERSION}/cmake-${CMAKE_VERSION}-SHA-256.txt" \
    && sha256sum --check --ignore-missing "cmake-${CMAKE_VERSION}-SHA-256.txt" \
    && tar -xzf "cmake-${CMAKE_VERSION}-linux-${arch}.tar.gz" --strip-components=1 -C /usr/local \
    && cd / \
    && rm -rf /tmp/cmake-install

ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 \
    ANDROID_HOME=/opt/android-sdk
ENV PATH="${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/platform-tools:${ANDROID_HOME}/emulator:${PATH}"

ARG ANDROID_CMDLINE_TOOLS=17093898
ARG ANDROID_CMDLINE_TOOLS_SHA1=004febf4fc1c08a429c3a8bb9811ce5b48c69652
RUN mkdir -p /tmp/cmdline-tools "${ANDROID_HOME}/cmdline-tools" \
    && cd /tmp/cmdline-tools \
    && curl -fsSLo tools.zip "https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_CMDLINE_TOOLS}_latest.zip" \
    && echo "${ANDROID_CMDLINE_TOOLS_SHA1}  tools.zip" | sha1sum --check \
    && unzip -q tools.zip \
    && mv cmdline-tools "${ANDROID_HOME}/cmdline-tools/latest" \
    && cd / \
    && rm -rf /tmp/cmdline-tools

# Keep these aligned with app/evford/android/app/build.gradle: compileSdk,
# buildToolsVersion and ndkVersion. NDK r30 is the first to ship libc++'s std
# module sources; cmake/android-stdlib.cmake makes them build for Android.
#
# sdkmanager leaves the programs it installs executable only by root, and CI
# runs the container as the runner's user, so let everyone run them. Do it in
# the same step as the install, so the files aren't copied into another layer.
ARG ANDROID_PLATFORM=android-36
ARG ANDROID_BUILD_TOOLS=36.0.0
ARG ANDROID_NDK=30.0.16248370
RUN yes | sdkmanager --licenses > /dev/null \
    && sdkmanager --install \
        "platforms;${ANDROID_PLATFORM}" \
        "build-tools;${ANDROID_BUILD_TOOLS}" \
        "platform-tools" \
        "ndk;${ANDROID_NDK}" \
    && chmod -R go+X \
        "${ANDROID_HOME}/platforms" \
        "${ANDROID_HOME}/build-tools" \
        "${ANDROID_HOME}/platform-tools" \
        "${ANDROID_HOME}/ndk" \
    && rm -rf "${ANDROID_HOME}/.temp" /root/.android/cache
ENV ANDROID_NDK_HOME="${ANDROID_HOME}/ndk/${ANDROID_NDK}"

# The emulator and an x86_64 system image, for .devcontainer/android/emulator.sh
# to boot when the container has /dev/kvm. Without KVM, as under Docker Desktop
# on macOS or Windows, the emulator can't run here at all; build with
# --build-arg ANDROID_EMULATOR=false to leave it out, and test on an emulator
# on the host instead (see .devcontainer/android/README.md).
ARG ANDROID_EMULATOR=true
ARG ANDROID_SYSTEM_IMAGE="system-images;android-36;default;x86_64"
ENV ANDROID_SYSTEM_IMAGE="${ANDROID_SYSTEM_IMAGE}"
RUN if [ "${ANDROID_EMULATOR}" = true ]; then \
        apt-get update && apt-get install -y --no-install-recommends \
            libasound2t64 \
            libbsd0 \
            libdbus-1-3 \
            libdrm2 \
            libegl1 \
            libgbm1 \
            libgl1 \
            libnss3 \
            libpulse0 \
            libxcomposite1 \
            libxcursor1 \
            libxdamage1 \
            libxi6 \
            libxkbfile1 \
            libxrandr2 \
            libxtst6 \
        && rm -rf /var/lib/apt/lists/* \
        && sdkmanager --install "emulator" "${ANDROID_SYSTEM_IMAGE}" \
        && chmod -R go+X "${ANDROID_HOME}/emulator" "${ANDROID_HOME}/system-images" \
        && rm -rf "${ANDROID_HOME}/.temp" /root/.android/cache; \
    fi
