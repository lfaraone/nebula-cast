# Nebula manual focus

Use the keyboard to adjust the Anker Nebula Cosmos 4K SE's manual focus over ADB.

## CLI requirements

- Python 3.10 or newer
- Android Debug Bridge (`adb`) on your `PATH`
- An authorized ADB connection to the projector

## Run

```sh
./nebula-focus
```

The command simulates a long press of the remote's Focus button to open the compact shortcut panel, checks that **Manual Focus** is selected at its center, and forwards **left/right arrow** keys to the projector. Press `q` to quit, or leave the keyboard idle for five seconds. On exit, it closes the focus overlay if it is still visible.

If more than one ADB device is connected, pass `--serial SERIAL` (find it with `adb devices`). Use `--adb PATH` to select a different ADB executable.

The Focus button uses vendor keycode `194` on the Cosmos 4K SE tested here. If the center shortcut has been customized, the program stops without selecting it.

## macOS app

The app requires macOS 13 or newer, Xcode Command Line Tools to build, and an authorized ADB connection to the projector. Build and launch it with:

```sh
./build-macos-app
open "build/Nebula Focus.app"
```

While the app is running, press **Cmd+Opt+F** from any app (or choose **Open Focus** from its menu bar item). A small window says **Opening Focus** while it connects, then accepts **left/right arrow** keys to adjust focus. Press `q`, click the window's close button, or leave the keyboard idle for five seconds to close the window and focus overlay. Press **Cmd+Opt+H** (or choose **Switch to Mac**) to switch the projector to HDMI 2, where the Mac is connected. The menu bar app stays available for the next shortcut; choose **Quit Nebula Focus** from its menu to stop it.

The app finds `adb` on `PATH` or in `/opt/homebrew/bin` or `/usr/local/bin`. To select a different executable or one projector among multiple ADB devices, pass launch variables with `open`:

```sh
open --env NEBULA_FOCUS_ADB=/path/to/adb --env NEBULA_FOCUS_SERIAL=SERIAL "build/Nebula Focus.app"
```
