# Aspire Run and Debug

Launch an Aspire app from its `app/<app>/main.cpp`. **Run** and **Debug** appear
above `main` or SDL's `SDL_AppInit`. Choose a desktop CMake preset to run or
debug the app locally. Choose an Android preset to run any app packaged for
Android on an emulator.

## Install and use

1. Open the Aspire repository root in VS Code with Microsoft's **CMake Tools**
   extension installed. For **Debug**, install a native debug adapter
   supported by CMake Tools, such as Microsoft's **C/C++** extension.
2. Run **Extensions: Install from VSIX…** in the Command Palette and choose
   `vscode-aspire-0.3.0.vsix`. To create it locally, see below.
3. For desktop development, use **CMake: Select Configure Preset** to choose
   a preset for your host, such as `arm64-macos-clang-debug` on Apple Silicon.
   Open an app's `main.cpp` and click **Run** or **Debug**. CMake Tools uses
   the executable for that file and honors `cmake.buildBeforeRun`.

If the links are hidden, check that VS Code's `editor.codeLens` setting is enabled.

## Run an app on Android

1. Set up the [Android build](../../cmake/android/README.md) and
   start a virtual device in Android Studio's Device Manager.
2. In VS Code, run **CMake: Select Configure Preset** and select
   `arm64-android-clang-debug` or `x64-android-clang-debug`.
3. Open an app's `main.cpp`, such as `app/srd-lite/main.cpp`, and click **Run**
   above `SDL_AppInit`, or above `main` in `app/aspire/main.cpp`.

Run works for every app that `aspire_add_executable` packages for Android: it
finds the app that the file belongs to in CMake Tools' code model, and builds
the app's `<app>-run-emulator` target. That builds the debug-signed APK,
installs it on a booted emulator, and starts the app. It picks an available
emulator automatically even if a phone is also connected. To prefer a specific
running emulator, set `ANDROID_SERIAL` in the environment used by CMake Tools.
The APK includes both ARM64 and x86-64.

Every app in `app` is packaged for Android. An app that runs to the end rather
than keeping a window open, such as `aspire`, which loads its plugins and
exits, prints what it wrote in the build's output when it finishes. A `main.cpp`
that isn't part of an app packaged for Android, such as one whose
`CMakeLists.txt` skips Android, shows a message instead. **Debug** launches
desktop debugging sessions; on Android it says how to debug the app from
Android Studio.

## Develop and package

From the repository root, install the development dependencies with Node.js 22
or newer and npm.

```sh
cd tools/vscode-aspire
npm ci
```

In the repository's **Run and Debug** view, select **Develop Aspire VS Code
extension** and press **F5**. This compiles the TypeScript and opens a second
VS Code window with the extension loaded and the Aspire workspace open.

Run the tests and build an installable VSIX from `tools/vscode-aspire`.

```sh
npm test
npm run package
```

The package is written to this directory.
