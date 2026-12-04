import * as path from "node:path";
import type { CodeModel, ConfigurePreset } from "vscode-cmake-tools";

function cacheString(preset: ConfigurePreset, key: string): string | undefined {
    const entry = preset.cacheVariables?.[key];
    const value = entry && typeof entry === "object" ? entry.value : entry;
    return typeof value === "string" ? value.toLowerCase() : undefined;
}

function tripletSystem(preset: ConfigurePreset): string | undefined {
    // Aspire's expanded configure presets identify their target OS with the vcpkg triplet.
    const triplet = cacheString(preset, "VCPKG_TARGET_TRIPLET");
    return (triplet ?? preset.name.toLowerCase()).split("-")[1];
}

export function isAndroidPreset(preset: ConfigurePreset): boolean {
    return (cacheString(preset, "CMAKE_SYSTEM_NAME") || tripletSystem(preset)) === "android";
}

export function isNativePreset(preset: ConfigurePreset, platform = process.platform): boolean {
    const hostSystem = { darwin: "darwin", linux: "linux", win32: "windows" };
    if (platform !== "darwin" && platform !== "linux" && platform !== "win32") {
        return false;
    }

    const system = cacheString(preset, "CMAKE_SYSTEM_NAME");
    if (system) {
        return system === hostSystem[platform];
    }

    switch (tripletSystem(preset)) {
        case "osx":
        case "macos":
            return platform === "darwin";
        case "linux":
        case "steamos":
            return platform === "linux";
        case "windows":
        case "mingw":
            return platform === "win32";
        case "android":
        case "emscripten":
        case "ios":
        case "uwp":
            return false;
        default:
            // Custom native presets need not specify a target system or a standard triplet.
            return true;
    }
}

function ownsSource(target: CodeModel.Target, projectDirectory: string, filePath: string): boolean {
    const directory = target.sourceDirectory ?? projectDirectory;
    return target.fileGroups?.some(group => group.sources.some(source =>
        path.relative(filePath, path.resolve(directory, source)) === ""
    )) ?? false;
}

function findConfiguration(
    model: CodeModel.Content | undefined,
    activeBuildType: string | undefined,
): CodeModel.Configuration | undefined {
    const selected = activeBuildType?.toLowerCase();
    return model?.configurations.find(candidate => {
        // A single-config generator can leave the configuration name empty.
        if (model.configurations.length === 1 && (!candidate.name || !selected)) {
            return true;
        }
        return candidate.name.toLowerCase() === selected;
    });
}

export function findExecutableTargets(
    model: CodeModel.Content | undefined,
    activeBuildType: string | undefined,
    filePath: string,
): string[] {
    const config = findConfiguration(model, activeBuildType);
    const names = new Set<string>();
    for (const project of config?.projects ?? []) {
        for (const target of project.targets) {
            if (target.type !== "EXECUTABLE") {
                continue;
            }
            const output = target.fullName ?? target.artifacts?.[0] ?? "";
            if (!/\.(?:html|m?js|wasm)$/i.test(output) && ownsSource(target, project.sourceDirectory, filePath)) {
                names.add(target.name);
            }
        }
    }
    return [...names].sort();
}

// The Android apps built from a source: on Android, aspire_add_executable makes an app a shared library, and adds
// <app>-run-emulator, which builds its debug APK, installs it on a booted emulator and starts it.
export function findAndroidApps(
    model: CodeModel.Content | undefined,
    activeBuildType: string | undefined,
    filePath: string,
): string[] {
    const config = findConfiguration(model, activeBuildType);
    const targets = (config?.projects ?? []).flatMap(project => project.targets.map(target => ({ project, target })));
    const names = new Set(targets.map(({ target }) => target.name));
    const apps = new Set<string>();
    for (const { project, target } of targets) {
        if (target.type === "SHARED_LIBRARY" && names.has(`${target.name}-run-emulator`)
            && ownsSource(target, project.sourceDirectory, filePath)) {
            apps.add(target.name);
        }
    }
    return [...apps].sort();
}
