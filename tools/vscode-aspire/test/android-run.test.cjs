const assert = require("node:assert/strict");
const Module = require("node:module");
const test = require("node:test");

test("Run and Debug route to the clicked app using the selected CMake preset", async t => {
    const builds = [];
    const messages = [];
    const commands = new Map();
    const desktopCommands = [];
    const folder = { uri: { fsPath: "/aspire" } };
    const project = {
        useCMakePresets: true,
        configurePreset: { name: "x64-android-clang-debug" },
        build: async targets => builds.push(targets),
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
    assert.deepEqual(builds, [["evford-run-emulator"]]);
    assert.deepEqual(messages, []);

    await commands.get("aspire.debugTarget")(evford);
    assert.match(messages.pop(), /native debugging.*Android Studio/i);
    await commands.get("aspire.runTarget")({ fsPath: "/aspire/app/scope/main.cpp" });
    assert.match(messages.pop(), /only Aspire app packaged for Android/);
    assert.equal(builds.length, 1);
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
    assert.equal(builds.length, 1);
});
