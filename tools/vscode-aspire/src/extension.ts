import * as vscode from 'vscode';
import { setTimeout as delay } from 'node:timers/promises';
import type { CMakeToolsExtensionExports, Project } from 'vscode-cmake-tools';
import { findAndroidApps, findExecutableTargets, isAndroidPreset, isNativePreset } from './targets';

const entryPoint = /^[ \t]*(?:auto|int|SDL_AppResult)\s+(?:SDLCALL\s+)?(?:main|SDL_AppInit)\s*\([^;{}]*\)\s*(?:->\s*(?:int|SDL_AppResult)\s*)?(?:try\s*)?\{/m;
const run = 'aspire.runTarget';
const debug = 'aspire.debugTarget';

const provider: vscode.CodeLensProvider = {
    async provideCodeLenses(document) {
        const folder = vscode.workspace.getWorkspaceFolder(document.uri);
        if (!folder || !/^app\/[^/]+\/main\.cpp$/.test(vscode.workspace.asRelativePath(document.uri, false))) {
            return [];
        }
        // In a multi-root workspace, only contribute links inside an Aspire checkout.
        try {
            await vscode.workspace.fs.stat(vscode.Uri.joinPath(folder.uri, 'app/aspire/main.cpp'));
        } catch {
            return [];
        }
        const match = entryPoint.exec(document.getText());
        if (!match) {
            return [];
        }
        const start = document.positionAt(match.index);
        const range = new vscode.Range(start, start);
        return [
            new vscode.CodeLens(range, { title: 'Run', command: run, arguments: [document.uri] }),
            new vscode.CodeLens(range, { title: 'Debug', command: debug, arguments: [document.uri] }),
        ];
    },
};

async function prepareCurrentExecutable(folder: vscode.WorkspaceFolder, targetName: string) {
    const args = { folder, targetName };
    // CMake Tools 1.24/1.25 caches prepared executables by name for ten seconds,
    // even when the preset changes. Its getLaunchTargetPath query bypasses that cache.
    for (let attempt = 0; attempt < 2; attempt++) {
        const prepared = await vscode.commands.executeCommand<string | null>('cmake.launchTargetPath', args);
        if (!prepared) {
            return false;
        }
        const current = await vscode.commands.executeCommand<string | null>('cmake.getLaunchTargetPath', args);
        if (prepared === current) {
            return true;
        }
        if (!current) {
            return false;
        }
        if (attempt === 0) {
            await vscode.window.withProgress({
                location: vscode.ProgressLocation.Window,
                title: 'Waiting for CMake Tools to refresh the executable for the selected preset',
            }, () => delay(10_100));
        }
    }
    void vscode.window.showWarningMessage('CMake Tools still has a different executable prepared. Select the intended preset and try again.');
    return false;
}

// Every app aspire_add_executable packages for Android has <app>-run-emulator, which builds its debug APK, installs it
// on a booted emulator and starts it. The debugger attaches to it from Android Studio instead.
async function launchOnAndroid(
    project: Project,
    presetName: string,
    configuration: string | undefined,
    uri: vscode.Uri,
    command: 'cmake.launchTarget' | 'cmake.debugTarget',
) {
    const apps = findAndroidApps(project.codeModel, configuration, uri.fsPath);
    if (!apps.length) {
        void vscode.window.showInformationMessage(`${vscode.workspace.asRelativePath(uri, false)} isn't part of an app packaged for Android in ${presetName}. Choose a desktop preset for this app, or configure the project again if it was just added for Android.`);
        return;
    }
    const app = apps.length === 1 ? apps[0] : await vscode.window.showQuickPick(apps, {
        placeHolder: 'Select the app to launch',
    });
    if (!app) {
        return;
    }
    if (command === 'cmake.debugTarget') {
        void vscode.window.showInformationMessage(`Use Run to launch ${app} on an Android emulator. For native debugging, open its generated Gradle project, ${app}-android in its build directory, in Android Studio, with its staged libraries, android/libs/${app} in the build directory, as symbol directories.`);
        return;
    }
    await project.build([`${app}-run-emulator`]);
}

async function launch(uri: vscode.Uri, command: 'cmake.launchTarget' | 'cmake.debugTarget') {
    const folder = vscode.workspace.getWorkspaceFolder(uri);
    if (!folder) {
        return;
    }
    const cmake = vscode.extensions.getExtension<CMakeToolsExtensionExports>('ms-vscode.cmake-tools');
    const api = (await cmake?.activate())?.getApi(5);
    const project = await api?.getProject(folder.uri);
    if (!project) {
        void vscode.window.showErrorMessage('Open the Aspire repository root as a CMake Tools project to launch this app.');
        return;
    }
    if (!project.useCMakePresets) {
        void vscode.window.showErrorMessage('Enable CMake presets in CMake Tools to launch Aspire apps.');
        return;
    }
    if (!project.configurePreset) {
        await vscode.commands.executeCommand('cmake.selectConfigurePreset', folder, false);
    }
    const preset = project.configurePreset;
    if (!preset) {
        return;
    }
    const android = isAndroidPreset(preset);
    if (!android && !isNativePreset(preset)) {
        void vscode.window.showInformationMessage(`Select a native desktop CMake preset to launch this app. The selected preset is ${preset.name}.`);
        return;
    }

    if (!project.codeModel?.configurations.length) {
        await project.configure();
    }
    const configuration = project.buildPreset?.configuration || await project.getActiveBuildType();
    if (android) {
        await launchOnAndroid(project, preset.name, configuration, uri, command);
        return;
    }
    const targets = findExecutableTargets(project.codeModel, configuration, uri.fsPath);
    if (!targets.length) {
        void vscode.window.showWarningMessage(`The configured project has no executable for ${vscode.workspace.asRelativePath(uri, false)} in ${preset.name}. Check the preset and configure the project again.`);
        return;
    }
    const target = targets.length === 1 ? targets[0] : await vscode.window.showQuickPick(targets, {
        placeHolder: 'Select the executable to launch',
    });
    if (!target) {
        return;
    }
    if (/^1\.(24|25)\./.test(cmake?.packageJSON.version) && !await prepareCurrentExecutable(folder, target)) {
        return;
    }
    if (project.configurePreset?.name !== preset.name || !isNativePreset(project.configurePreset)) {
        void vscode.window.showInformationMessage('The CMake preset changed during launch. Click the link again to use the new preset.');
        return;
    }
    await vscode.commands.executeCommand(command, folder, target);
}

export function activate(context: vscode.ExtensionContext) {
    context.subscriptions.push(
        vscode.languages.registerCodeLensProvider({ language: 'cpp', pattern: '**/app/*/main.cpp' }, provider),
        vscode.commands.registerCommand(run, (uri: vscode.Uri) => launch(uri, 'cmake.launchTarget')),
        vscode.commands.registerCommand(debug, (uri: vscode.Uri) => launch(uri, 'cmake.debugTarget')),
    );
}
