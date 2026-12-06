const assert = require("node:assert/strict");
const Module = require("node:module");
const test = require("node:test");

test("Run and Debug route to the clicked app using the selected CMake preset", async t => {
    const builds = [];
    const messages = [];
    const commands = new Map();
    const desktopCommands = [];
    const folder = { uri: { fsPath: "/aspire" } };
    // On Android each app is a shared library with a <app>-run-emulator target, in a model that exists once the
    // project is configured.
    const app = (name, directory) => [
        { name, type: "SHARED_LIBRARY", fileGroups: [{ sources: [`/aspire/app/${directory}/main.cpp`] }] },
        { name: `${name}-run-emulator`, type: "UTILITY" },
    ];
    const androidModel = {
        configurations: [{ name: "Debug", projects: [{ sourceDirectory: "/aspire", targets: [
            ...app("aspire-exe", "aspire"),
            ...app("evford", "evford"),
            ...app("scope", "scope"),
            ...app("scopegpu", "scopegpu"),
            ...app("scopegpu2d", "scopegpu2d"),
            ...app("srd-lite", "srd-lite"),
        ] }] }],
    };
    let configures = 0;
    const project = {
        useCMakePresets: true,
        configurePreset: { name: "x64-android-clang-debug" },
        build: async targets => builds.push(targets),
        configure: async () => {
            configures++;
            project.codeModel = androidModel;
        },
        getActiveBuildType: async () => "Debug",
    };
    const cmake = {
        packageJSON: { version: "1.23.0" },
        activate: async () => ({ getApi: () => ({ getProject: async () => project }) }),
    };
    const vscode = {
        commands: {
            registerCommand: (name, action) => commands.set(name, action),
            executeCommand: async (...args) => desktopCommands.push(args),
        },
        extensions: { getExtension: () => cmake },
        languages: { registerCodeLensProvider() {} },
        window: { showInformationMessage: message => messages.push(message) },
        workspace: {
            getWorkspaceFolder: () => folder,
            asRelativePath: uri => uri.fsPath.slice(folder.uri.fsPath.length + 1),
        },
    };
    // VS Code provides this module at runtime inside the extension host.
    const originalRequire = Module.prototype.require;
    const stub = t.mock.method(Module.prototype, "require", function (id) {
        return id === "vscode" ? vscode : originalRequire.call(this, id);
    });
    const { activate } = require("../out/extension.js");
    stub.mock.restore();
    activate({ subscriptions: [] });

    const evford = { fsPath: "/aspire/app/evford/main.cpp" };
    await commands.get("aspire.runTarget")(evford);
    assert.equal(configures, 1);
    for (const directory of ["srd-lite", "scope", "scopegpu", "scopegpu2d", "aspire"]) {
        await commands.get("aspire.runTarget")({ fsPath: `/aspire/app/${directory}/main.cpp` });
    }
    assert.deepEqual(builds, [
        ["evford-run-emulator"],
        ["srd-lite-run-emulator"],
        ["scope-run-emulator"],
        ["scopegpu-run-emulator"],
        ["scopegpu2d-run-emulator"],
        ["aspire-exe-run-emulator"],
    ]);
    assert.deepEqual(messages, []);

    await commands.get("aspire.debugTarget")(evford);
    assert.match(messages.pop(), /launch evford.*native debugging.*evford-android.*Android Studio/i);
    // An app whose CMakeLists.txt skips Android isn't in the Android build.
    await commands.get("aspire.runTarget")({ fsPath: "/aspire/app/desktop-only/main.cpp" });
    assert.match(messages.pop(), /app\/desktop-only\/main\.cpp isn't part of an app packaged for Android/);
    assert.equal(builds.length, 6);
    assert.equal(configures, 1);
    assert.deepEqual(desktopCommands, []);

    project.configurePreset = { name: "my-desktop" };
    project.buildPreset = { configuration: "Debug" };
    project.codeModel = {
        configurations: [{ name: "Debug", projects: [{ sourceDirectory: "/aspire", targets: [{
            name: "evford", type: "EXECUTABLE", fileGroups: [{ sources: [evford.fsPath] }],
        }] }] }],
    };
    await commands.get("aspire.runTarget")(evford);
    await commands.get("aspire.debugTarget")(evford);
    assert.deepEqual(desktopCommands, [["cmake.launchTarget", folder, "evford"], ["cmake.debugTarget", folder, "evford"]]);
    assert.equal(builds.length, 6);
});
