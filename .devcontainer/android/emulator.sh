#!/usr/bin/env bash
# Boots a headless Android emulator in this container for the APK smoke test,
# and waits until Android has finished starting. It needs KVM, so it runs only
# where the container is given /dev/kvm on an x86_64 Linux host. Docker Desktop
# can't pass KVM through, so on macOS and Windows run an emulator on the host
# and point adb at the host's adb server instead (see README.md).
#
#   .devcontainer/android/emulator.sh [avd-name]
#
# The AVD is created from ANDROID_SYSTEM_IMAGE the first time. The emulator's
# output goes to /tmp/emulator-<avd-name>.log.
set -euo pipefail

avd="${1:-aspire}"
timeout_seconds="${EMULATOR_BOOT_TIMEOUT:-300}"

if [ ! -c /dev/kvm ] || [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
    cat >&2 <<'EOF'
This container can't use /dev/kvm, so the Android emulator can't run in it.

On an x86_64 Linux host, add "--device=/dev/kvm" to runArgs in
.devcontainer/android/devcontainer.json and rebuild the container.

Under Docker Desktop on macOS or Windows, start an emulator or connect a device
on the host, and use the host's adb server from here:

    export ADB_SERVER_SOCKET=tcp:host.docker.internal:5037
    adb devices
EOF
    exit 1
fi

if [ -z "${ANDROID_SYSTEM_IMAGE:-}" ] || [ ! -d "${ANDROID_HOME}/${ANDROID_SYSTEM_IMAGE//;//}" ]; then
    echo "The emulator isn't installed in this image. Rebuild it without --build-arg ANDROID_EMULATOR=false." >&2
    exit 1
fi

# The emulator registers with the adb server in this container.
unset ADB_SERVER_SOCKET

avds="$(avdmanager list avd -c)"
# A generic phone, not a Pixel: for a Pixel, the emulator turns on an overlay
# that emulates its display cutout some seconds after Android has started. That
# relaunches running activities, and SDL quits when its activity is relaunched.
if ! grep -qx "${avd}" <<< "${avds}"; then
    echo "Creating AVD ${avd} from ${ANDROID_SYSTEM_IMAGE}"
    echo no | avdmanager create avd --name "${avd}" --package "${ANDROID_SYSTEM_IMAGE}" --device medium_phone > /dev/null
fi

log="/tmp/emulator-${avd}.log"
echo "Starting ${avd}; its output is in ${log}"
# -no-metrics answers the emulator's metrics question, which it says will
# become a prompt that blocks.
setsid emulator -avd "${avd}" -no-window -no-audio -no-boot-anim -no-snapshot \
    -no-metrics -gpu swiftshader_indirect -accel on > "${log}" 2>&1 < /dev/null &
emulator_pid=$!

# Shows the end of the emulator's output, which is lost with the container in CI.
fail() {
    echo "$1 The end of ${log}:" >&2
    tail -n 40 "${log}" >&2
    exit 1
}

# Android reports it has started before its package manager can install apps,
# so wait for both.
started() {
    [ "$(adb shell getprop sys.boot_completed 2> /dev/null | tr -d '\r')" = 1 ] \
        && adb shell pm path android > /dev/null 2>&1
}

adb start-server > /dev/null
deadline=$((SECONDS + timeout_seconds))
until started; do
    if ! kill -0 "${emulator_pid}" 2> /dev/null; then
        fail "The emulator exited before Android started."
    fi
    if [ "${SECONDS}" -ge "${deadline}" ]; then
        fail "Android didn't finish starting within ${timeout_seconds} seconds."
    fi
    sleep 2
done
# Some seconds after Android has started, SystemUI applies the wallpaper's
# colours to every app as overlays on the framework's resources. That relaunches
# running activities too, as the cutout overlay above would, so wait for it. An
# image whose SystemUI doesn't theme apps never enables them: give it a minute.
themed() {
    adb shell cmd overlay list android 2> /dev/null | tr -d '\r' | grep -q '^\[x\] com\.android\.systemui:'
}
theme_deadline=$((SECONDS + 60))
until themed || [ "${SECONDS}" -ge "${theme_deadline}" ]; do
    sleep 2
done
if ! themed; then
    echo "SystemUI didn't apply its theme overlays within a minute; an app started now may be relaunched." >&2
fi
echo "${avd} is running: $(adb get-serialno)"
