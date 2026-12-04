# Aspire apps on Android

Every app added with `aspire_add_executable`, from
[`cmake/aspire-executable.cmake`](../aspire-executable.cmake), is packaged for
Android without any Android files of its own:

```cmake
aspire_add_executable(evford main.cpp)
target_link_libraries(evford PRIVATE evford-world aspire-core aspire-graphics aspire-sdl SDL3::SDL3)
```

On Android the app is a shared library, `libevford.so`, which SDL's Java
activity loads and runs from the `SDL_main` that `<SDL3/SDL_main.h>` makes of
the app's `main` or callbacks. Configuring the build generates a Gradle project
that packages it, from the templates in [`project`](project), into
`<name>-android` in the app's build directory, such as
`build/arm64-android-clang-debug/app/evford/evford-android`. The APK includes
`arm64-v8a` and `x86_64` libraries and targets Android 5.0 (API 21) or newer.
An app whose dependencies don't build for Android, such as `scope` with SDL_ttf,
returns before it calls `aspire_add_executable`.

The application ID, the label the launcher shows and the version default to the
app's name: `org.aspire.evford` and `Evford` for `evford`, or
`org.aspire.srd_lite` and `Srd Lite` for `srd-lite`. Set them with
`ANDROID_PACKAGE`, `ANDROID_LABEL`, `ANDROID_VERSION_CODE` and
`ANDROID_VERSION_NAME`.

Build it on your own machine with Android Studio's SDK and the CMake presets
below. The [Android devcontainer](../../.devcontainer/android/README.md) runs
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
a warning. [`cmake/android-toolchain.cmake`](../android-toolchain.cmake) does
this, and the APK targets pass what it found on to Gradle.

Start an emulator from Android Studio's Device Manager, or connect a device with
USB debugging on. Then, from the repository root:

```sh
cmake --preset arm64-android-clang-debug
cmake --build --preset android-apk-run    # build evford's debug APK, install it, and start evford
ctest --preset android-apk-debug          # check that each app starts and keeps running
```

Each app has its own targets, named after it:

| Target | What it does |
| --- | --- |
| `<name>-apk-debug` | Builds the debug APK, `<name>-debug.apk`. |
| `<name>-apk-release` | Builds the unsigned release APK, `<name>-release-unsigned.apk`. |
| `<name>-apk` | Builds both. |
| `<name>-apk-run` | Builds the debug APK, installs it, and starts the app, as Android Studio's **Run** does. |
| `<name>-run-emulator` | The same, on a booted emulator even when a device is connected too. |

`apk-debug`, `apk-release` and `apk` build every app's. The APKs are written to
`app/build/outputs/apk/` in the app's Gradle project.

In VS Code with the [Aspire extension](../../tools/vscode-aspire/README.md#run-evford-on-android),
select an Android configure preset and click **Run** above `SDL_AppInit` in
`app/evford/main.cpp`. It installs and launches evford's debug APK on an
available emulator.

`<name>-apk-run` leaves the app running on the device. Set `ANDROID_SERIAL` when
more than one device is connected. Each app's smoke test, `<name>-apk-smoke`,
installs its debug APK, starts it, and checks that the app's native main is
still running 10 seconds later without a crash. It saves the device log and a
screenshot to `build/arm64-android-clang-debug/<name>-apk-smoke/`, and is
skipped when adb has no device. The apps' tests share the device, so they run
one at a time.

`cmake --workflow --preset android-apk-debug` configures, builds the debug APKs
and runs the smoke tests in one go, and `cmake --workflow --preset
android-apk-release` builds the unsigned release APKs. Every APK packages both
ABIs, whichever preset configured the build.

To build only the native libraries, with the presets' warnings as errors:

```sh
cmake --preset arm64-android-clang-debug
cmake --build --preset arm64-android-clang-debug
```

Use `x64-android-clang-debug` for x86_64, or the corresponding `release`
preset. These use the same custom vcpkg triplets and API 21 minimum as Gradle.

## Build with Gradle or Android Studio

Configure an Android preset first: it generates the Gradle projects. Then, from
an app's project:

```sh
cd build/arm64-android-clang-debug/app/evford/evford-android
./gradlew assembleDebug
./gradlew installDebug
adb shell am start -n org.aspire.evford/.AspireActivity
```

Use `gradlew.bat` on Windows. You can also open the app's project in Android
Studio and run the `app` configuration. `assembleRelease` creates an unsigned
release APK; configure signing before distributing it.

Gradle doesn't use the presets' toolchain file. The generated project's
`local.properties` gives it the SDK and the CMake that configured the build,
so Android Studio finds both even when it's started from the Dock, without a
shell's `PATH`. It still needs a JDK 17 or newer, through `JAVA_HOME` or `PATH`;
Android Studio uses its own.

The project is generated again each time the build is configured, so change the
templates in [`project`](project), or the options to `aspire_add_executable`,
rather than the generated files. Every app's project builds its library for both
ABIs and both build types itself, through
[`CMakeLists.txt`](CMakeLists.txt) in this directory, which configures the
repository again for each.

## `import std` on Android

The NDK ships the `std` module sources but not the `modules.json` CMake needs
to find them for Android targets, and Bionic's headers don't build as part of
a module without changes.
[`cmake/android-stdlib.cmake`](../android-stdlib.cmake) supplies both before
CMake detects the compiler; the presets include it with
`CMAKE_PROJECT_TOP_LEVEL_INCLUDES`, and Gradle's entry point,
[`CMakeLists.txt`](CMakeLists.txt) in this directory, includes it directly. The
[devcontainer README](../../.devcontainer/android/README.md#why-ndk-r30)
describes what it changes.

## SDL dependency

Each project's `installSdl` task invokes the repository's vcpkg executable and
root manifest. SDL's version, source checksum, patches, and binary cache are
managed by the pinned vcpkg checkout, just as on desktop and WebAssembly. There
is no separate SDL archive download or SDL version pin in Gradle.

The overlay triplets in `cmake/triplets` build shared libraries for
`arm64-v8a` and `x86_64` at API 21, and enable SDL's Java JAR. Gradle passes its
selected SDK, NDK, and JDK to vcpkg. Each triplet has a separate installation
root under `android/vcpkg_installed` in the CMake build directory, which every
app's project shares, since manifest installs remove unrequested triplets. The
generated Java JAR is copied to `app/build/dependencies/SDL3.jar` for Java
compilation. CMake resolves `SDL3::SDL3` from the matching triplet, and Gradle
packages the linked shared libraries in the APK. Both Debug and Release use
their corresponding vcpkg libraries.

The task runs before Java compilation and native configuration; repeated builds
let vcpkg check its cache. SDL's Java and native integration is described in
its [Android documentation](https://wiki.libsdl.org/SDL3/README-android).

## Validation

When evford's Gradle project was still kept in the source tree, in
`app/evford/android`, it was checked as follows. In the Android devcontainer,
with NDK r30 and CMake 4.4.2, evford's debug and unsigned release APKs were
built for both ABIs. Every library in them needs only
libraries the APK packages or Android provides. The debug APK passed the smoke
test on an arm64 Android 14 (API 34) emulator on a Mac host, and in CI on an
x86_64 Android 16 (API 36) emulator in the container: on both, SDL started
evford's native main, and it was drawing its particle field 10 seconds later.
The native presets build every target for both ABIs. Physical devices and other
Android versions have not been run yet.

With the generated projects, on a Mac host with NDK r30 and CMake 4.4.3, two
apps configured in one build, evford and a copy of it named `evford-two`, each
got their own package and library, and both debug APKs passed the smoke test on
an arm64 Android 14 (API 34) emulator. evford's unsigned release APK was built
too.
