# Evford on Android

This Gradle project packages the same C++ example as the desktop and WebAssembly
builds. Its CMake entry point adds the repository's project, builds `evford` as
`libmain.so`, and launches it through `EvfordActivity`, a small `SDLActivity`
subclass. The APK includes `arm64-v8a` and `x86_64` libraries and targets
Android 5.0 (API 21) or newer.

Build it on your own machine with Android Studio's SDK and the CMake presets
below. The [Android devcontainer](../../../.devcontainer/android/README.md) runs
the same build as the android CI job, for reproducing CI locally.

## Prerequisites

- Android Studio, or the SDK's command-line tools. From its SDK Manager, install
  SDK platform 36, build tools 36.0.0, platform tools, and NDK 30.0.16248370
  (under **SDK Tools**, with **Show Package Details** checked). NDK r30 is the
  first NDK with libc++'s `std` module sources, which `import std;` needs.
- JDK 17 or newer. Android Studio comes with one.
- CMake 4.4.2 or newer, and Ninja, as for the other platforms. The SDK has no
  CMake new enough for `import std;`.
- The repository's initialized and bootstrapped vcpkg submodule.
- Network access on the first build for Gradle, its plugins, and SDL.

Without Android Studio, install the SDK packages with:

```sh
sdkmanager "platforms;android-36" "build-tools;36.0.0" "platform-tools" \
  "ndk;30.0.16248370"
```

## Build, run and test with the presets

The presets find the SDK where Android Studio installs it
(`~/Library/Android/sdk` on macOS, `~/Android/Sdk` on Linux,
`%LOCALAPPDATA%\Android\Sdk` on Windows), NDK 30.0.16248370 in it, and Android
Studio's JDK. `ANDROID_HOME`, `ANDROID_NDK_HOME` and `JAVA_HOME` override them
when they're set; one that doesn't point at an SDK, NDK or JDK is ignored, with
a warning. [`cmake/android-toolchain.cmake`](../../../cmake/android-toolchain.cmake)
does this, and the APK targets pass what it found on to Gradle.

Start an emulator from Android Studio's Device Manager, or connect a device with
USB debugging on. Then, from the repository root:

```sh
cmake --preset arm64-android-clang-debug
cmake --build --preset android-apk-run    # build the debug APK, install it, and start evford
ctest --preset android-apk-debug          # check that evford starts and keeps running
```

In VS Code with the [Aspire extension](../../../tools/vscode-aspire/README.md#run-evford-on-android),
select an Android configure preset and click **Run** above `SDL_AppInit` in
`app/evford/main.cpp`. It installs and launches the debug APK on an available
emulator.

`android-apk-run` works like Android Studio's **Run**: it leaves evford running
on the device. Set `ANDROID_SERIAL` when more than one device is connected. The
smoke test installs the debug APK, starts it, and checks that evford's native
main is still running 10 seconds later without a crash. It saves the device log
and a screenshot to `build/arm64-android-clang-debug/evford-apk-smoke/`, and is
skipped when adb has no device.

`cmake --workflow --preset android-apk-debug` configures, builds the debug APK
and runs the smoke test in one go, and `cmake --workflow --preset
android-apk-release` builds the unsigned release APK. Either APK packages both
ABIs, whichever preset configured the build. They are written to
`app/build/outputs/apk/` in this directory.

To build only the native libraries, with the presets' warnings as errors:

```sh
cmake --preset arm64-android-clang-debug
cmake --build --preset arm64-android-clang-debug
```

Use `x64-android-clang-debug` for x86_64, or the corresponding `release`
preset. These use the same custom vcpkg triplets and API 21 minimum as Gradle.

## Build with Gradle or Android Studio

From the repository root:

```sh
git submodule update --init --recursive
./vcpkg/bootstrap-vcpkg.sh
cd app/evford/android
./gradlew assembleDebug
./gradlew installDebug
adb shell am start -n org.aspire.evford/.EvfordActivity
```

Use `bootstrap-vcpkg.bat` and `gradlew.bat` on Windows. You can also open this
directory in Android Studio and run the `app` configuration. `assembleRelease`
creates an unsigned release APK; configure signing before distributing it.

Gradle doesn't use the presets' toolchain file, so it needs the SDK through
`ANDROID_HOME` or `sdk.dir=/absolute/path/to/sdk` in an untracked
`local.properties` in this directory, a JDK 17 or newer through `JAVA_HOME` or
`PATH`, and CMake 4.4.2 or newer on `PATH`. Android Studio launched from the
Dock doesn't see your shell's `PATH`, so add `cmake.dir=/absolute/path/to/cmake`
to `local.properties` for it; the directory is the one that contains
`bin/cmake`.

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
test on an arm64 Android 14 (API 34) emulator on a Mac host, and in CI on an
x86_64 Android 16 (API 36) emulator in the container: on both, SDL started
evford's native main, and it was drawing its particle field 10 seconds later.
The native presets build every target for both ABIs. Physical devices and other
Android versions have not been run yet.
