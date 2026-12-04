# Android build container

A devcontainer for reproducing the android CI job locally: it builds the apps'
APKs and runs smoke tests that install and start them on an emulator or device,
as CI does. Day-to-day Android builds run on your own machine with Android
Studio's SDK; see [Aspire apps on Android](../../cmake/android/README.md). The
image has everything the build needs, so the host needs only Docker:

- JDK 17, CMake 4.4.2 and Ninja.
- Android SDK platform 36, build tools 36.0.0 and platform tools.
- NDK r30 (30.0.16248370).
- The Android emulator and an x86_64 Android 16 (API 36) system image.

## Why NDK r30

aspire requires `import std;`. NDK r30 is the first NDK to ship libc++'s `std`
and `std.compat` module sources, but CMake can't use them for Android as they
are:

- The NDK ships no `libc++.modules.json` for Android targets, so CMake can't
  find the module sources by asking the compiler.
- Bionic's `<ctype.h>` functions are `static inline`, and with `_FORTIFY_SOURCE`
  so are its fortified `<string.h>` and `<stdio.h>` wrappers. A module can't
  export functions with internal linkage.

[`cmake/android-stdlib.cmake`](../../cmake/android-stdlib.cmake) fixes both
before CMake detects the compiler. It writes a `modules.json` for the NDK's
sources, and builds patched copies of them in the build directory. The copies
undefine `_FORTIFY_SOURCE`, so calls made through `import std` aren't fortified,
and every C++ file gets Bionic's `<ctype.h>` functions as `inline` instead of
`static inline`. The Android presets include it with
`CMAKE_PROJECT_TOP_LEVEL_INCLUDES`, as do the builds of the APKs' other ABIs
that they configure. It compiles for API 21, so the APK keeps its Android 5.0
minimum.

## Why linux/amd64

The image is `linux/amd64` on every host. Google publishes the SDK's build tools,
the `aapt2` Gradle downloads and the emulator only for x86_64 Linux. Docker
Desktop on Apple silicon runs the image through Rosetta, so builds there are
slower than native ones.

Rosetta doesn't implement the `openat2` system call. Ubuntu's fix for
CVE-2026-5704 makes GNU tar use it, so the image's tar can't extract anything
under Rosetta. The Dockerfile checks for that while it builds and, if tar fails,
puts libarchive's `bsdtar` first on `PATH` as `tar`.

## CI

The android workflow, [`.github/workflows/android.yml`](../../.github/workflows/android.yml),
uses this image on GitHub's `ubuntu-24.04` runners, which have KVM. It keeps the
image in GHCR as `ghcr.io/funnansoftware/aspire/android-devcontainer`, tagged
with a hash of the Dockerfile, like the other devcontainers: a run pulls the
image for the current Dockerfile, and only a Dockerfile change builds and pushes
a new one. The image is large, so the job first deletes the runner's own
Android SDK and other unused toolchains.

The job gives the container `/dev/kvm` and runs it as the runner's user. It
builds every native target with `arm64-android-clang-debug`, builds every
app's debug and unsigned release APKs, boots the emulator with `emulator.sh`,
and runs the smoke tests on it, which fails the job if evford's was skipped. It
uploads the APKs, and the smoke tests' device logs and screenshots even when the
job fails.
Gradle's downloads are cached between runs, like vcpkg's binaries.

## Open it

VS Code → **Dev Containers: Reopen in Container** → pick **aspire-android**.
(With multiple `.devcontainer/*/devcontainer.json` files, VS Code prompts for
which configuration to use.) The image is about 10 GB, about 6 GB of it the
Android SDK packages: the NDK is about 2.3 GB, and the emulator and its system
image about 2.9 GB. The emulator can't run under Docker Desktop (see below), so
there you can leave it out by adding `"args": { "ANDROID_EMULATOR": "false" }`
to `build` in [`devcontainer.json`](devcontainer.json).

## Build and test

```sh
./vcpkg/bootstrap-vcpkg.sh -disableMetrics
cmake --workflow --preset android-apk-debug
```

The container shares the checkout with the host, so bootstrapping vcpkg here
replaces the host's `vcpkg/vcpkg` executable with a Linux one. Bootstrap again
on the host before building there.

The workflow configures `arm64-android-clang-debug`, builds each app's debug APK
with libraries for `arm64-v8a` and `x86_64`, and runs the smoke tests. The
x86_64 libraries are built in a build of their own, in
`build/arm64-android-clang-debug/android/abi/x86_64`; see
[How an APK is built](../../cmake/android/README.md#how-an-apk-is-built). The
steps on their own are:

```sh
cmake --preset arm64-android-clang-debug
cmake --build --preset android-apk-debug
ctest --preset android-apk-debug
```

evford's APK is
`build/arm64-android-clang-debug/app/evford/evford-android/app/build/outputs/apk/debug/evford-debug.apk`.
`cmake --workflow --preset android-apk-release` builds the release APKs, which
are unsigned, so they can't be installed until you sign them.

`cmake --build --preset arm64-android-clang-debug` (or `x64-android-clang-debug`)
builds only the native libraries for the preset's ABI, with the presets'
`-Werror` warnings, without Gradle.

## The smoke test

`ctest --preset android-apk-debug` installs each app's debug APK on the device
or emulator adb is connected to, and starts it. An app's test passes if SDL
starts its native main, the app is still running 10 seconds later, and the
app's own log lines show no crash, failed library load or SDL error dialog. It
saves the whole device log and a screenshot to
`build/arm64-android-clang-debug/<name>-apk-smoke/`. When adb has no device,
CTest reports the tests as skipped, not failed.

### On a Linux host with KVM

The emulator needs KVM, and only an x86_64 Linux host can pass it to the
container. Add `"--device=/dev/kvm"` to `runArgs` in
[`devcontainer.json`](devcontainer.json), rebuild the container, then start a
headless emulator and run the test:

```sh
.devcontainer/android/emulator.sh
ctest --preset android-apk-debug
```

This is how [CI](#ci) runs the test. `emulator.sh` waits up to 300 seconds
for Android to start; set `EMULATOR_BOOT_TIMEOUT` to change that. It then waits
up to a minute more for SystemUI to apply its theme colours, which relaunches
running activities, and SDL quits when its activity is relaunched.

### Under Docker Desktop on macOS or Windows

Docker Desktop can't pass KVM through, so the emulator can't run in the
container. Run one on the host instead, from Android Studio's Device Manager or
with `emulator -avd <name>`, or connect a device with USB debugging on. Then point
the container's adb at the host's adb server:

```sh
export ADB_SERVER_SOCKET=tcp:host.docker.internal:5037
adb devices
ctest --preset android-apk-debug
```

The APK has `arm64-v8a` libraries, so an Apple silicon Mac's arm64 emulator
runs it. To have VS Code's test explorer use the host's adb too, add
`ADB_SERVER_SOCKET` to `containerEnv` in `devcontainer.json`.
