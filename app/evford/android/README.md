# Evford on Android

This Gradle project packages the same C++ example as the desktop and WebAssembly
builds. Its CMake entry point adds the repository's project, builds `evford` as
`libmain.so`, and launches it through `EvfordActivity`, a small `SDLActivity`
subclass. The APK includes `arm64-v8a` and `x86_64` libraries and targets
Android 5.0 (API 21) or newer.

The [Android devcontainer](../../../.devcontainer/android/README.md) has
everything below installed, and CMake presets that build the APK and test it on
an emulator. Use it unless you already have the Android tools.

## Prerequisites

- JDK 17.
- Android SDK platform 36, build tools 36.0.0, and platform tools.
- Android NDK r30 (30.0.16248370). It is the first NDK with libc++'s `std`
  module sources, which `import std;` needs.
- CMake 4.4.2 or newer on `PATH`. The SDK has no CMake new enough for
  `import std;`.
- The repository's initialized and bootstrapped vcpkg submodule.
- Network access on the first build for Gradle, its plugins, and SDL.

Install the Android packages with Android Studio's SDK Manager, or use:

```sh
sdkmanager "platforms;android-36" "build-tools;36.0.0" "platform-tools" \
  "ndk;30.0.16248370"
```

Set `ANDROID_HOME` to your SDK directory, or add `sdk.dir=/absolute/path/to/sdk`
to an untracked `local.properties` in this directory. Set `JAVA_HOME` to JDK 17
if another Java version is the system default. If CMake 4.4.2 or newer isn't on `PATH`
where Gradle runs, as in Android Studio launched from the Dock, add
`cmake.dir=/absolute/path/to/cmake` to `local.properties`; the directory is the
one that contains `bin/cmake`.

## Build and run

From the repository root:

```sh
git submodule update --init --recursive
./vcpkg/bootstrap-vcpkg.sh
cd app/evford/android
./gradlew assembleDebug
./gradlew installDebug
adb shell am start -n org.aspire.evford/.EvfordActivity
```

Use `bootstrap-vcpkg.bat` and `gradlew.bat` on Windows. `installDebug` requires
an emulator or a device connected with USB debugging enabled. The APK is written
to `app/build/outputs/apk/debug/app-debug.apk`. You can also open this directory
in Android Studio and run the `app` configuration. `assembleRelease` creates an
unsigned release APK; configure signing before distributing it.

## CMake presets

The root presets are named for the Android target architecture, and can run
on Windows, Linux, or macOS. Set `ANDROID_HOME`, `ANDROID_NDK_HOME` (the NDK
30.0.16248370 directory), and `JAVA_HOME` (JDK 17). To build the debug APK and
run the smoke test on the device or emulator adb is connected to:

```sh
cmake --workflow --preset android-apk-debug
```

The workflow configures `arm64-android-clang-debug`, builds its `apk-debug`
target, which runs Gradle, and runs `ctest --preset android-apk-debug`. The
smoke test installs the debug APK, starts it, and checks that evford's native
main is still running 10 seconds later without a crash. It is skipped when adb
has no device. `cmake --workflow --preset android-apk-release` builds the
unsigned release APK. Either APK target packages both ABIs, whichever preset
configured the build.

To build only the native libraries, with the presets' warnings as errors:

```sh
cmake --preset arm64-android-clang-debug
cmake --build --preset arm64-android-clang-debug
```

Use `x64-android-clang-debug` for x86_64, or the corresponding `release`
preset. These use the same custom vcpkg triplets and API 21 minimum as Gradle.

## `import std` on Android

The NDK ships the `std` module sources but not the `modules.json` CMake needs
to find them for Android targets, and Bionic's headers don't build as part of
a module without changes.
[`cmake/android-stdlib.cmake`](../../../cmake/android-stdlib.cmake) supplies
both before CMake detects the compiler; the presets include it with
`CMAKE_PROJECT_TOP_LEVEL_INCLUDES`, and this directory's `CMakeLists.txt`
includes it directly. The [devcontainer README](../../../.devcontainer/android/README.md#why-ndk-r30)
describes what it changes.

## SDL dependency

The `installSdl` task invokes the repository's vcpkg executable and root
manifest. SDL's version, source checksum, patches, and binary cache are managed
by the pinned vcpkg checkout, just as on desktop and WebAssembly. There is no
separate SDL archive download or SDL version pin in Gradle.

The overlay triplets in `cmake/triplets` build shared libraries for
`arm64-v8a` and `x86_64` at API 21, and enable SDL's Java JAR. Gradle passes its
selected SDK, NDK, and JDK to vcpkg. Each triplet has a separate installation
root under `app/build/vcpkg_installed`, since manifest installs remove
unrequested triplets. The generated Java JAR is copied to
`app/build/dependencies/SDL3.jar` for Java compilation. CMake resolves
`SDL3::SDL3` from the matching triplet, and Gradle packages the linked shared
libraries in the APK. Both Debug and Release use their corresponding vcpkg
libraries.

The task runs before Java compilation and native configuration; repeated builds
let vcpkg check its cache. SDL's Java and native integration is described in
its [Android documentation](https://wiki.libsdl.org/SDL3/README-android).

## Validation

In the Android devcontainer, with NDK r30 and CMake 4.4.2, the debug and
unsigned release APKs were built for both ABIs. Every library in them needs only
libraries the APK packages or Android provides. The debug APK passed the smoke
test on an arm64 Android 14 (API 34) emulator on the host: SDL started evford's
native main, and it was drawing its particle field 10 seconds later. The native
presets build every target for both ABIs. The `x86_64` libraries, physical
devices, and Android versions other than 14 have not been run yet; neither has
the in-container emulator, which needs a Linux host with KVM.
