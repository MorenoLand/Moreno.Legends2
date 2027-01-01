## Requirements

| Platform | Runtime | What is needed |
| --- | --- | --- |
| Windows, Linux | OpenXR | An active OpenXR runtime with the headset connected |
| Android | OpenXR | A standalone headset with an arm64 system, and a build made with the vendor plugin (see [Android build](#android-build)) |
| Browser | WebXR | A browser with `immersive-vr` support, and the page served over HTTPS or from `localhost`; browsers hide WebXR on any other address |
| macOS | none | There is no OpenXR runtime for macOS, so the game runs on the flat screen |

The `VR` entries appear in the options only when a headset can be used. Without one, the game and its menus are the same as before.

## Starting

- **Options**: open `Options`, go to the `VR` section and set `VR` to `On`. The setting is stored and OpenXR then loads with the game, so every later start goes straight to the headset; if no headset is connected at that moment, the game runs on the flat screen. Only when it is switched on in the title menu does the game restart once to load the headset runtime. Chosen during play or in a run from the editor, VR begins with the next start instead. If the session ends by itself, the entry goes back to `Off`.
- **Command line**: start the game with `--vr`.
- **Browser**: always start it from the options. A browser only opens a headset session from a key press, click or button press, so neither the stored setting nor a command line applies there.

## Options

Stored in the `vr` section of `settings.cfg` in the user data folder; changes apply at once.

| Entry | Key | Values |
| --- | --- | --- |
| VR | `vr_enabled` | Off, On |
| View size | `world_scale` | 0.5 to 2.0 in steps of 0.1, 1.0 by default; higher makes the world look smaller |
| Turning | `snap_turn` | Smooth (default) or Steps |
| Recentre | - | Makes the current viewing direction the forward direction |

## Controllers

In play:

| Control | Left hand | Right hand |
| --- | --- | --- |
| Stick | Move | Left and right turn, up opens the map, down switches the first person view |
| Stick press | Slow walk, skating (hold) | Change the special weapon |
| Trigger | Special weapon | Fire |
| Grip (hold) | Lock on | Aim with the right hand |
| Lower face button (X / A) | Kick | Jump |
| Upper face button (Y / B) | Inventory, held for half a second the pause menu | Interact |
| Menu button | Pause menu | - |

In menus and scenes either stick moves the selection, `A` confirms and `B` goes back or skips. The grips change the page. The triggers page through lists and rewind or fast-forward scenes, `X` pauses a scene.

Trackpads stand in for the sticks on controllers without them, with their halves as face buttons. Controllers that only have a trigger and a menu button cannot play the game.

First person is also an entry of its own in `Options` under `Display`, and the switch is stored there. In first person the left stick walks where you look and the Buster arm sits on the right controller.

## Export presets

`Windows`, `Linux`, `macOS` and `Android` write to `bin/windows`, `bin/linux`, `bin/macos` and `bin/android`. Create the target folder first, then export from the editor or with `<redot-editor> --headless --path . --export-release "Windows" bin/windows/Legends.exe`. They need the export templates of the same editor version.

All presets leave out the same asset folders as the Web presets, so an export does not start gameplay on its own. Run `python tools/export_web.py` as described in [tools.md](tools.md) and copy `bin/web/packs` next to the exported program as `packs`; start the program with that folder as the working directory. What remains in an export still comes from your own disc, so keep these builds to yourself.

### Android build

1. Set up the Android SDK, JDK and debug keystore in the editor settings. Signing data belongs there or in the local export credentials, not in `export_presets.cfg`.
2. Choose `Project > Install Android Build Template...`.
3. Install the "OpenXR Vendors" plugin from the editor's asset library, or copy `addons/godotopenxrvendors` from its release archive to `addons/` in this project. It contains the OpenXR loaders and the manifest entries of each headset maker; they are not part of this repository.
4. Open `Project > Export...`, select `Android` and turn on the one vendor that matches the headset under `XR Features`. `XR Mode` is already `OpenXR`.
5. Copy `bin/web/packs` to `packs` in the project folder before the export; the preset includes `packs/*`. Move the folder away again afterwards, because the editor also reads it when it is there.

### Browser build

The Web presets need no extra setting. The engine draws through WebXR projection layers, which not every browser has, so `tools/export_web.py` downloads `webxr-layers-polyfill` 1.1.0 into `build/web`, checks its SHA-256 and places it next to `index.html`. The page loads it only when the browser offers WebXR without projection layers. Exporting a Web preset straight from the editor leaves this file out.
