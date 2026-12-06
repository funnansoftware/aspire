# Aspire apps on Android

Every app added with `aspire_add_executable`, from
[`cmake/aspire-executable.cmake`](../aspire-executable.cmake), is packaged for
Android without any Android files of its own, with the files it reads added by
`aspire_add_assets`:

```cmake
aspire_add_executable(srd-lite main.cpp)
target_link_libraries(srd-lite PRIVATE srd-lite-game aspire-parser aspire-sdl SDL3::SDL3)
aspire_add_assets(srd-lite DIRECTORIES config database)
```

On Android the app is a shared library, `libsrd-lite.so`, which SDL's Java
activity loads and runs from the `SDL_main` that `<SDL3/SDL_main.h>` makes of
the app's `main` or callbacks. The APK includes `arm64-v8a` and `x86_64`
libraries and targets Android 5.0 (API 21) or newer. Every app in `app` is
packaged: evford, srd-lite, scope, scopegpu, scopegpu2d, and aspire, which loads
plugins. An app whose dependencies don't build for Android returns before it
calls `aspire_add_executable`, and isn't packaged.

The application ID, the label the launcher shows and the version default to the
app's name: `org.aspire.evford` and `Evford` for `evford`, or
`org.aspire.srd_lite` and `Srd Lite` for `srd-lite`. Set them with
`ANDROID_PACKAGE`, `ANDROID_LABEL`, `ANDROID_VERSION_CODE` and
`ANDROID_VERSION_NAME`.

Build it on your own machine with Android Studio's SDK and the CMake presets
below. The [Android devcontainer](../../.devcontainer/android/README.md) runs
the same build as the android CI job, for reproducing CI locally.

## How an APK is built

The CMake build builds the native code, and Gradle only packages it, as Qt's
Android tooling does:

1. The build builds each app's library for its own ABI, and stages it, with the
   shared libraries it needs, in `android/libs/<app>/<abi>/` in the build
   directory. [`stage-libraries.cmake`](stage-libraries.cmake) reads the
   library's dependencies with the NDK's `llvm-readelf` and copies those it
   finds in vcpkg's libraries, such as SDL, or the NDK's `libc++_shared.so`.
   The rest, such as libc and liblog, are Android's own.
2. For each other ABI in the `ASPIRE_ANDROID_ABIS` cache variable,
   `arm64-v8a;x86_64` by default, the build configures and builds a build of its
   own in `android/abi/<abi>/`, with the same settings for that ABI's triplet.
   It builds only the apps, and stages them in the same place. It's built only
   for the APK targets, not with the rest of the build. With more apps, it's
   still one build for each ABI.
3. [`stage-assets.cmake`](stage-assets.cmake) stages the app's assets in
   `android/assets/<app>/`, with a list of them, `aspire-assets.txt`.
4. Configuring generates a Gradle project for each app from the templates in
   [`project`](project), into `<app>-android` in the app's build directory,
   such as `build/arm64-android-clang-debug/app/evford/evford-android`. Gradle
   packages what's staged, with SDL's Java classes from the build's vcpkg
   installation, and strips the libraries' debug symbols with the build's NDK.

The libraries in an APK are the build's configuration's, so the debug preset's
release APK has debug libraries. Use the release preset for release APKs, as
`android-apk-release` does.

## Assets

`aspire_add_assets` places files and directories among the app's assets, and
the app finds them under `SDL_GetBasePath()` on every platform: next to the
executable on the desktop, and at the root of the preloaded file system on the
web.

On Android they're in the APK's assets. `SDL_GetBasePath()` is `"./"` there,
and SDL reads a relative path from the assets. Code that reads files itself,
such as aspire's JSON parser with `std::ifstream`, can't read the APK, so
before the app starts, the generated `AspireActivity` copies the assets into
the app's files directory, `files/assets`, whenever the APK has changed, and
[`AssetDirectory.cpp`](AssetDirectory.cpp), which `aspire_add_executable` adds
to every Android app, makes that the working directory as the app's library
loads. This copies them on the UI thread, the first time the app starts after
each install, and keeps a second copy of them on the device.

Android leaves assets whose names start with `.`, or that are in directories
whose names start with `_` or `.`, out of the APK, so `aspire_add_assets`
refuses them.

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
| `<name>-apk-stage` | Stages the app's libraries for every ABI, and its assets, without running Gradle. |
| `<name>-apk-run` | Builds the debug APK, installs it, and starts the app, as Android Studio's **Run** does. |
| `<name>-run-emulator` | The same, on a booted emulator even when a device is connected too. |

`apk-debug`, `apk-release` and `apk` build every app's. The APKs are written to
`app/build/outputs/apk/` in the app's Gradle project.

In VS Code with the [Aspire extension](../../tools/vscode-aspire/README.md#run-an-app-on-android),
select an Android configure preset and click **Run** above `SDL_AppInit` in an
app's `main.cpp`. It builds the app's `<name>-run-emulator` target, which
installs and launches its debug APK on an available emulator.

`<name>-apk-run` leaves the app running on the device. Set `ANDROID_SERIAL` when
more than one device is connected. Each app's smoke test, `<name>-apk-smoke`,
installs its debug APK, starts it, and checks that the app's native main is
still running 10 seconds later without a crash, or, for an app that runs to the
end, such as aspire, that it wrote what it should and finished; see
[Apps that run to the end](#apps-that-run-to-the-end). It saves the device log and a
screenshot to `build/arm64-android-clang-debug/<name>-apk-smoke/`, and is
skipped when adb has no device. The apps' tests share the device, so they run
one at a time.

`cmake --workflow --preset android-apk-debug` configures, builds the debug APKs
and runs the smoke tests in one go, and `cmake --workflow --preset
android-apk-release` builds the unsigned release APKs. Every APK packages both
ABIs, whichever preset configured the build.

To build only the native libraries for the preset's ABI, with the presets'
warnings as errors:

```sh
cmake --preset arm64-android-clang-debug
cmake --build --preset arm64-android-clang-debug
```

Use `x64-android-clang-debug` for x86_64, or the corresponding `release`
preset.

## Build with Gradle or Android Studio

Gradle packages what the CMake build has staged, so build the app's
`<name>-apk-stage` target first. Then, from the app's Gradle project:

```sh
cmake --build build/arm64-android-clang-debug --target evford-apk-stage
cd build/arm64-android-clang-debug/app/evford/evford-android
./gradlew assembleDebug
./gradlew installDebug
adb shell am start -n org.aspire.evford/.AspireActivity
```

Use `gradlew.bat` on Windows. Gradle stops with an error naming that target when
a library isn't staged for an ABI. You can also open the app's project in
Android Studio and run the `app` configuration. The project's `local.properties`
gives Android Studio the SDK even when it's started from the Dock, without a
shell's environment. Android Studio doesn't build the native code, so stage it
again after changing it. To debug it, add the staged libraries' directory,
`android/libs/<app>/<abi>` in the build directory, to the run configuration's
symbol directories: the staged copies keep their debug symbols.

`assembleRelease` creates an unsigned release APK; configure signing before
distributing it. The project is generated again each time the build is
configured, so change the templates in [`project`](project), or the options to
`aspire_add_executable`, rather than the generated files.

## Apps that run to the end

Most apps keep a window open until they're closed. An app that does its work
and exits, such as `aspire`, which loads its plugins and reports how many it
loaded, says what it writes when it succeeds with `ANDROID_EXIT_MESSAGE`, a
regular expression:

```cmake
aspire_add_executable(aspire-exe ANDROID_PLUGINS ANDROID_EXIT_MESSAGE "Loaded [1-9][0-9]* plugin" main.cpp)
```

Its smoke test passes when the app writes a line matching it and its native
main finishes without a crash, within 10 seconds. `<name>-apk-run` and
`<name>-run-emulator`, which VS Code's **Run** builds, wait for it to finish and
print what it wrote.

## Standard output and errors

Android sends a native app's standard output and standard error nowhere, so
[`StandardStreams.cpp`](StandardStreams.cpp), which `aspire_add_executable`
adds to every Android app, sends them to the device log as the app's library
loads, a line at a time, tagged with the app's name: standard output as
information, and standard error as warnings. See an app's with:

```sh
adb logcat -s srd-lite
```

## Plugins

`ANDROID_PLUGINS` packages every plugin added with `aspire_add_plugin` in the
app's APK, staged with its library for every ABI. Android installs an APK's
libraries only when their names start with `lib`, so on Android a plugin is
named `libaspire.plugin.<name>.so`, and `aspire::core::PluginLoader` looks for
that name there. The APK installs its libraries as files, and
`AspireActivity` names their directory, the app's native library directory, in
`ASPIRE_ANDROID_LIBRARY_DIRECTORY`; aspire loads its plugins from there.

## GPU apps

scopegpu and scopegpu2d draw with SDL's GPU API, which uses Vulkan on Android,
so they need a device or emulator with Vulkan. Their shaders are compiled to
SPIR-V at build time by glslang and SPIRV-Cross, which vcpkg builds for the
machine running the build. vcpkg only finds tools it built for that machine when
the build names its triplet, so
[`cmake/android-toolchain.cmake`](../android-toolchain.cmake) sets
`VCPKG_HOST_TRIPLET` to the one vcpkg chooses by default, such as `arm64-osx` or
`x64-linux`, unless it's already set.

## `import std` on Android

The NDK ships the `std` module sources but not the `modules.json` CMake needs
to find them for Android targets, and Bionic's headers don't build as part of
a module without changes.
[`cmake/android-stdlib.cmake`](../android-stdlib.cmake) supplies both before
CMake detects the compiler; the presets include it with
`CMAKE_PROJECT_TOP_LEVEL_INCLUDES`, as do the builds of other ABIs. The
[devcontainer README](../../.devcontainer/android/README.md#why-ndk-r30)
describes what it changes.

## SDL dependency

vcpkg installs SDL, and SDL_ttf with FreeType and HarfBuzz for the scope apps'
text, for each ABI's build from the repository's manifest, as it does on desktop
and WebAssembly: SDL's version, source checksum, patches, and
binary cache are managed by the pinned vcpkg checkout. The overlay triplets in
`cmake/triplets` build shared libraries for `arm64-v8a` and `x86_64` at API 21,
and SDL's Java JAR, which the APK's Java code is compiled against. SDL's Java
and native integration is described in its
[Android documentation](https://wiki.libsdl.org/SDL3/README-android).

## Validation

When evford's Gradle project was still kept in the source tree, in
`app/evford/android`, it was checked as follows. In the Android devcontainer,
with NDK r30 and CMake 4.4.2, evford's debug and unsigned release APKs were
built for both ABIs. Every library in them needs only
libraries the APK packages or Android provides. The debug APK passed the smoke
test on an arm64 Android 14 (API 34) emulator on a Mac host, and in CI on an
x86_64 Android 16 (API 36) emulator in the container: on both, SDL started
evford's native main, and it was drawing its particle field 10 seconds later.

With the CMake build staging the libraries, on a Mac host with NDK r30 and
CMake 4.4.3, the debug APKs of evford and srd-lite passed the smoke test on an
arm64 Android 14 (API 34) emulator, and srd-lite drew its level from its
assets. srd-lite read its assets again when it was started without being
reinstalled, and changed assets reached the device when it was reinstalled.
evford's APK built by the `x64-android-clang-debug` preset, whose `arm64-v8a`
library came from the build of the other ABI, passed the smoke test too. The
`android-apk-release` workflow built evford's and srd-lite's unsigned release
APKs, with both ABIs, in a new build directory. x86_64 devices, physical devices
and other Android versions haven't been run with this build yet.

With every app packaged, on a Mac host with NDK r30 and CMake 4.4.3, the debug
APKs of all six apps passed the smoke test on an arm64 Android 14 (API 34)
emulator. scope, scopegpu and scopegpu2d drew the scope with its text and glow,
scopegpu on Vulkan, and aspire loaded the demo plugin from the app's native
library directory and wrote how many it loaded. Every library in the scope apps'
APKs needs only libraries the APK packages or Android provides. In CI, on an
x86_64 Android 16 (API 36) emulator in the devcontainer, all six passed too:
scopegpu and scopegpu2d drew with Vulkan on the emulator's SwiftShader, and
aspire loaded the demo plugin from the `x86_64` libraries.
