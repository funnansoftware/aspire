# Aspire Run and Debug

Launch an Aspire desktop app from its `app/<app>/main.cpp`. **Run** and
**Debug** appear above `main` or SDL's `SDL_AppInit`. The active CMake preset
determines the build configuration. The source file determines the executable,
so clicking **Debug** in Evford launches `evford` even if you last ran Scope.

## Install and use

1. Open the Aspire repository root in VS Code with Microsoft's **CMake Tools**
   extension installed. For **Debug**, install a native debug adapter
   supported by CMake Tools, such as Microsoft's **C/C++** extension.
2. Run **Extensions: Install from VSIX…** in the Command Palette and choose
   the `vscode-aspire-0.1.0.vsix` package. To create it locally, see below.
3. Use **CMake: Select Configure Preset** to choose a desktop preset for your
   host, such as `arm64-macos-clang-debug` on Apple Silicon.
4. Open an app's `main.cpp` and click **Run** or **Debug**. On a fresh
   checkout the extension asks CMake Tools to configure the project first.
   CMake Tools handles the build and launch using its usual settings,
   including `cmake.buildBeforeRun`.

The links launch native executables. WebAssembly and Android use their own
deployment workflows. If the links are hidden, check that VS Code's
`editor.codeLens` setting is enabled.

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
