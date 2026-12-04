# Aspire Run and Debug

Launch an Aspire app from its `app/<app>/main.cpp`. **Run** and **Debug** appear
above `main` or SDL's `SDL_AppInit`. Choose a desktop CMake preset to run or
debug the app locally. Choose an Android preset to run Evford on an emulator.

## Install and use

1. Open the Aspire repository root in VS Code with Microsoft's **CMake Tools**
   extension installed. For **Debug**, install a native debug adapter
   supported by CMake Tools, such as Microsoft's **C/C++** extension.
2. Run **Extensions: Install from VSIX…** in the Command Palette and choose
   `vscode-aspire-0.2.0.vsix`. To create it locally, see below.
3. For desktop development, use **CMake: Select Configure Preset** to choose
   a preset for your host, such as `arm64-macos-clang-debug` on Apple Silicon.
   Open an app's `main.cpp` and click **Run** or **Debug**. CMake Tools uses
   the executable for that file and honors `cmake.buildBeforeRun`.

If the links are hidden, check that VS Code's `editor.codeLens` setting is enabled.

## Run Evford on Android

1. Set up the [Evford Android build](../../app/evford/android/README.md) and
   start a virtual device in Android Studio's Device Manager.
2. In VS Code, run **CMake: Select Configure Preset** and select
   `arm64-android-clang-debug` or `x64-android-clang-debug`.
3. Open `app/evford/main.cpp` and click **Run** above `SDL_AppInit`.

Run builds the debug-signed APK, installs it on a booted emulator, and starts
Evford. It picks an available emulator automatically even if a phone is also
connected. To prefer a specific running emulator, set `ANDROID_SERIAL` in the
environment used by CMake Tools. The APK includes both ARM64 and x86-64.

Evford is currently the Aspire app with an Android package. **Debug** launches
desktop debugging sessions.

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
