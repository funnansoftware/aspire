const assert = require("node:assert/strict");
const path = require("node:path");
const test = require("node:test");
const { findAndroidApps, findExecutableTargets, isAndroidPreset, isNativePreset } = require("../out/targets.js");

const root = path.resolve("aspire-fixture");
const appDirectory = path.join(root, "app", "aspire");
const source = path.join(appDirectory, "main.cpp");

function executable(name, directory = appDirectory, sources = ["main.cpp"]) {
    return { type: "EXECUTABLE", name, sourceDirectory: directory, fileGroups: [{ sources }] };
}

function configuration(name, targets) {
    return { name, projects: [{ sourceDirectory: root, targets }] };
}

test("maps a source to its logical executable names in the active configuration", () => {
    const model = { configurations: [
        configuration("Debug", [
            executable("aspire-exe"),
            executable("evford", path.join(root, "app", "evford")),
            { ...executable("library"), type: "STATIC_LIBRARY" },
            executable("another-entry", root, [source]),
        ]),
        configuration("Release", [executable("release-only")]),
    ] };
    assert.deepEqual(findExecutableTargets(model, "Debug", source), ["another-entry", "aspire-exe"]);
    assert.deepEqual(findExecutableTargets(model, "Release", source), ["release-only"]);
    assert.deepEqual(findExecutableTargets(model, undefined, source), []);
    assert.deepEqual(findExecutableTargets(model, "Profile", source), []);
});

test("resolves single-config models and excludes browser artifacts", () => {
    const model = { configurations: [configuration("", [
        executable("desktop"),
        { ...executable("web"), fullName: "app.html" },
        { ...executable("wasm"), artifacts: ["app.wasm"] },
    ])] };
    assert.deepEqual(findExecutableTargets(model, "Debug", source), ["desktop"]);
    assert.deepEqual(findExecutableTargets(undefined, undefined, source), []);
});

test("handles inherited custom presets, native host selection and cross builds", () => {
    const fromTriplet = value => ({ name: "personal-debug", cacheVariables: { VCPKG_TARGET_TRIPLET: value } });
    assert.equal(isNativePreset(fromTriplet("arm64-osx"), "darwin"), true);
    assert.equal(isNativePreset(fromTriplet("x64-linux-libcxx-release"), "darwin"), false);
    assert.equal(isNativePreset(fromTriplet("x64-linux-libcxx-release"), "linux"), true);
    assert.equal(isNativePreset(fromTriplet("x64-windows"), "win32"), true);
    assert.equal(isNativePreset(fromTriplet("arm64-android-sdl"), "linux"), false);
    assert.equal(isNativePreset(fromTriplet({ type: "STRING", value: "wasm32-emscripten" }), "darwin"), false);
    assert.equal(isNativePreset({ name: "custom", cacheVariables: { CMAKE_SYSTEM_NAME: "iOS" } }, "darwin"), false);
    assert.equal(isNativePreset({ name: "local-debug" }, "linux"), true);
});

test("recognizes Android configure presets by target system, triplet or repository preset name", () => {
    assert.equal(isAndroidPreset({ name: "x64-android-clang-debug" }), true);
    assert.equal(isAndroidPreset({ name: "my-release", cacheVariables: { VCPKG_TARGET_TRIPLET: "arm64-android-sdl" } }), true);
    assert.equal(isAndroidPreset({ name: "custom", cacheVariables: { CMAKE_SYSTEM_NAME: { type: "STRING", value: "Android" } } }), true);
    assert.equal(isAndroidPreset({ name: "x64-android-clang-debug", cacheVariables: { CMAKE_SYSTEM_NAME: "Linux" } }), false);
    assert.equal(isAndroidPreset({ name: "arm64-macos-clang-debug" }), false);
});

test("maps a source to the Android apps that have a run target, by their libraries", () => {
    const evford = path.join(root, "app", "evford");
    const library = (name, directory = evford, sources = ["main.cpp"]) =>
        ({ ...executable(name, directory, sources), type: "SHARED_LIBRARY" });
    const utility = name => ({ type: "UTILITY", name });
    const model = { configurations: [configuration("Debug", [
        library("evford"),
        utility("evford-run-emulator"),
        library("evford-copy"),
        utility("evford-copy-run-emulator"),
        // A shared library without a run target isn't an app.
        library("plugin"),
        // Nor is an executable, even one with a run target of the same name.
        executable("tool", evford),
        utility("tool-run-emulator"),
        library("srd-lite", path.join(root, "app", "srd-lite")),
        utility("srd-lite-run-emulator"),
    ])] };
    const evfordSource = path.join(evford, "main.cpp");
    assert.deepEqual(findAndroidApps(model, "Debug", evfordSource), ["evford", "evford-copy"]);
    assert.deepEqual(findAndroidApps(model, "Debug", path.join(root, "app", "srd-lite", "main.cpp")), ["srd-lite"]);
    assert.deepEqual(findAndroidApps(model, "Debug", path.join(root, "app", "desktop-only", "main.cpp")), []);
    assert.deepEqual(findAndroidApps(model, "Release", evfordSource), []);
    assert.deepEqual(findAndroidApps(undefined, "Debug", evfordSource), []);
});
