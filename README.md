<table>
  <tr>
    <td align="left">
      <img src="assets/spiced-rum-icon.png" alt="Spiced-Rum logo" width="96">
    </td>
    <td align="right">
      <a href="https://ko-fi.com/laughinginpurgatory"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Support me on Ko-fi"></a><br>
      <strong>Please support me on Kofi, every bit helps!</strong>
    </td>
  </tr>
</table>

# Spiced-Rum

Spiced-Rum keeps Windows games and apps in separate Wine setups on Apple Silicon Macs. I started it as a personal project and released it in case it helps someone else.

It is still highly experimental. Some games will not install, some will look or sound wrong, and some will not run at all. When Spiced-Rum says an engine is ready, it means only that it started a basic Windows environment; it does not mean a particular game works.

[Download the latest release](https://github.com/LaughingInPurgatory/Spiced-Rum/releases/latest)

## What you need

- An Apple Silicon Mac. Hadron and MetalSharp require macOS 27 or later. Mach9 requirements are shown beside each release.
- An internet connection to download engines and Windows installers.
- Enough disk space for each game. You can put shotglasses on an external drive.

Spiced-Rum does not include Windows, Steam, Heroic or games. Installers and account sign-ins are yours to provide.

## A couple of terms

An **engine** is the macOS Wine software that runs Windows programs. You can keep several versions installed and try a different one when a game has trouble.

A **shotglass** is one game's or app's own Windows setup. Its files, settings and shortcuts are kept apart from your other shotglasses.

## Getting started

### Install an engine

Click the gear in the left side of the main window to open **Settings**. Choose **Download engine…**, pick a source and version, and let Spiced-Rum set it up. The first setup can take a while. Spiced-Rum checks that Wine can start a basic Windows environment when it finishes.

You can install more than one version. Keeping an older version around is useful when a game stops working after an engine update.
The download list marks versions that are already installed and lets you remove an unused engine there or in Settings.

### Create a shotglass

Close Settings, or move its window wherever you like. In the main window, click **+** above the shotglass list. Name the shotglass, choose an engine and choose where to keep its files.

### Install a Windows app or game

Select the shotglass and choose **Run installer or executable…**. Open the game's `.exe` or `.msi` installer. When it has finished, choose **Add application…** and select the installed program's `.exe`; Spiced-Rum will add a shortcut to the shotglass.

You can install Windows Steam or Heroic the same way. If Steam's sign-in window is black, or Heroic opens blank or reports that it is already running, see [Fixing common problems](#fixing-common-problems).

## Using the main window

Your shotglasses are listed on the left. The buttons above the list add, import or refresh shotglasses. A green status light means a shotglass is ready; amber means setup is still needed. Use the trash button beside a shotglass to move it to macOS Trash.

Select a shotglass to see its engine, graphics settings and saved shortcuts. From there you can launch an app, run another installer, install Windows components, change engines, view files and logs, or force-stop that shotglass's Wine processes. Force Stop can lose unsaved game progress, but it does not stop other shotglasses.

Use the gear button to open Settings in its own macOS window. You can drag it by its title bar and close it with the standard macOS close button. Settings is where you manage engines, dependency tools and the default location for new shotglasses.
On macOS 26 and later, custom controls and panels use Apple's Liquid Glass appearance; older macOS releases keep the compatible dark style.

## Engines and graphics

Spiced-Rum is moving to native ARM64 engines to reduce our reliance on Rosetta. If Rosetta support becomes limited or goes away on a future macOS release, we want Windows games and apps to remain usable on Apple Silicon.

The available engines are Mach9, Hadron and MetalSharp. They run natively on Apple Silicon and use FEX to translate Windows x86 and x64 programs. This is still experimental, and compatibility varies by game and engine. Download versions in Settings and keep multiple releases installed when needed.

Rosetta-based engines and Apple GPTK setup are no longer offered. Existing legacy shotglasses and engine files are preserved. You can remove unused engines from Settings. To use a native engine, create a new shotglass and reinstall your applications there. We may bring Apple GPTK back if a suitable version no longer needs full Rosetta support.

Graphics choices depend on the engine. The Graphics panel offers the options supplied by that engine, including its bundled Metal and Vulkan backends.

Mach9 is a separate native ARM64 + FEX engine. Older releases need macOS 26.4 or later, and newer releases can require macOS 27. Spiced-Rum shows the required macOS version in the download list. It checks the runtime's SHA-256 and loader signature and keeps the signed loader intact. Mach9's Graphics panel offers its own choices: mtld3d or WineD3D for Direct3D 9, DXMT or WineD3D for Direct3D 10/11, and Zink or Apple OpenGL. Mach9 includes VKD3D-Proton and KosmicKrisp; its D3D12 path is available with DXMT. Other engines' DXVK, D3DMetal and MoltenVK options do not apply to Mach9.

Hadron and MetalSharp are also available as separate native ARM64 engines on macOS 27 or later. Both use FEX for Windows x86 and x64 programs. Download them in Settings under the engine list. Spiced-Rum checks the publisher's SHA-256 and keeps the signed Wine loader intact. Installation tests both x64 and 32-bit Windows programs in a temporary shotglass.

Hadron includes mtld3d, DXMT, VKD3D-Proton, KosmicKrisp and Zink. Its Graphics panel lets you choose the D3D9 and D3D12 paths. MetalSharp offers its own graphics modes, including Mullion, VKD3D-Proton/DXVK, D3DMetal and WineD3D. Its Vulkan and OpenGL switches select the bundled drivers. D3DMetal is for 64-bit programs. These settings apply to each shotglass separately.

These engines run Windows applications from Spiced-Rum. Hadron's integration with the native Mac Steam client is not configured by Spiced-Rum. Existing Rosetta-based shotglasses cannot be switched in place to a native ARM64 engine because their Windows environments use different architectures.

Native engines use their bundled graphics components. Choose the supported options in each shotglass’s Graphics panel.

## Changing an engine

Close the shotglass's Windows apps and save your game before changing its engine. Spiced-Rum backs up the **Wine environment** so you can restore it if the change causes trouble. The backup does not contain installed games, apps or personal files. Once you have checked that the new engine works, delete the backup to free its space.

Duplicating a shotglass copies its Windows environment, installed apps and games, settings and shortcuts. It does not copy engine-change backups, and it can take about as much space as the original.

## Fixing common problems

- **Steam's sign-in window is black:** open the Steam shortcut's menu and choose **Fix Steam's black login window…**. This changes how Steam draws its sign-in page. You can undo it from the same menu. Steam client updates are paused while the fix is enabled.
- **Heroic opens blank:** choose **Repair Heroic blank window…** from its shortcut menu. This clears Heroic's temporary graphics cache and changes how its window is drawn. It is available for the installed and portable Windows versions. It does not change the graphics settings of games launched through Heroic.
- **Heroic's installer says Heroic is already running:** use the option to extract the installer files directly, then add Heroic's executable to the shotglass.
- **A game asks for a Windows component:** open the shotglass and choose **Install components…**. Search for the component's name. It is installed in that shotglass only; some component installers need you to make a choice.
- **Video does not play:** check the shotglass logs and the engine publisher's compatibility notes. Native engines supply their own media support.
- **A game still will not start:** try another engine or graphics option, then check that shotglass's **Logs**. Passing the basic setup check does not guarantee that a specific game is compatible.

Some helper tools need Homebrew, a macOS package manager. Spiced-Rum can guide you through installing it; macOS may ask you to approve the installer.

Shotglasses keep their files separate, but they are not security sandboxes. Only run Windows programs you trust.

## Installing Spiced-Rum

Download the latest `.zip` from [Releases](https://github.com/LaughingInPurgatory/Spiced-Rum/releases/latest), expand it and move **Spiced-Rum.app** to Applications.

The release app is ad-hoc signed, not signed with an Apple Developer ID, and not notarized. macOS may ask you to approve it the first time you open it. [Apple's instructions](https://support.apple.com/en-gb/guide/mac-help/mh40617/27/mac/27) explain how to open an app that macOS cannot verify.

## Reporting a problem

Please include the engine, macOS version, game or app, graphics choice and relevant shotglass log. Remove account names, access tokens and other private details before posting a log publicly.

Spiced-Rum is developed by **Laughing In Purgatory**. It is not affiliated with Apple, CodeWeavers, Valve, Heroic Games Launcher or the engine publishers.

## Building from source

Spiced-Rum is a SwiftUI macOS app. On an Apple Silicon Mac with Xcode or the Swift command-line tools installed:

```sh
bash scripts/test.sh
bash scripts/build-app.sh
open dist/Spiced-Rum.app
```

Release builds are ad-hoc signed and are not notarized. The build script also supports signing with a keychain identity if you explicitly set `SPICED_RUM_SIGNING_IDENTITY`. The app supports macOS 14 and later; game compatibility depends on the game, engine and Mac.
