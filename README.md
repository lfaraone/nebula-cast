# Nebula manual focus

Adjust the Anker Nebula Cosmos 4K SE's manual focus and wake it from standby over ADB.

## CLI requirements

- Python 3.10 or newer
- Android Debug Bridge (`adb`) on your `PATH`
- An authorized ADB connection to the projector

## Run

```sh
./nebula-focus
```

The command simulates a long press of the remote's Focus button to open the compact shortcut panel, checks that **Manual Focus** is selected at its center, and forwards **left/right arrow** keys to the projector. Press `q` to quit, or leave the keyboard idle for five seconds. On exit, it closes the focus overlay if it is still visible.

If exactly one ADB device is connected and authorised, the CLI targets it by serial. If several are authorised, find the projector with `adb devices -l` and pass `--serial SERIAL`. Use `--adb PATH` to select a different ADB executable.

The Focus button uses vendor keycode `194` on the Cosmos 4K SE tested here. If the center shortcut has been customized, the program stops without selecting it.

To wake the projector from standby, run `./nebula-focus --power-on`. The projector must remain reachable over authorised ADB in standby. The wake command has no effect if the projector is already awake.

## macOS app

The app requires macOS 26 or newer, a full Xcode installation to build the Control Center extension, and an authorized ADB connection to the projector. Build and launch it with:

```sh
./build-macos-app
./install-macos-app
```

The install script puts the app in your personal Applications folder, registers its control extension, and launches it. On first launch, the **Projector** chooser offers **Power On**, **Open Focus**, and **Switch to Mac**. **Power On** sends the same wake command as `--power-on`. To add the launcher to Control Center, open Control Center, choose **Edit Controls**, find **Projector** under Nebula Focus, and drag it into Control Center. Clicking it opens the same chooser. macOS only lets third-party Control Center controls act as a button or toggle, so the choices appear in the app's small window rather than a built-in Control Center submenu.

Closing the chooser leaves the app running for its global shortcuts. Open the app again to bring back the chooser.

If you already use a copy in `/Applications`, update that copy with
`NEBULA_INSTALLED_APP='/Applications/Nebula Focus.app' ./install-macos-app`.

See [Control Center checks](tests/README.md) for the registration and activation checks and the interactive gallery test.

To skip the chooser, create a shortcut in Apple's Shortcuts app with the **Open URLs** action set to `nebula-focus://focus`. Name it **Open Focus** and optionally assign a keyboard shortcut. The URL launches the app if needed and opens the focus controls directly; it also works when the app is already running.

For a script or launcher, start the app directly in focus mode:

```sh
open "$HOME/Applications/Nebula Focus.app" --args --open-focus
```

Launch arguments apply when the app starts; use the URL shortcut or **Cmd+Opt+F** when it is already running.

**Open Focus** shows **Opening Focus** while it connects, then accepts **left/right arrow** keys to adjust focus. Press `q`, click the window's close button, or leave the keyboard idle for five seconds to close the window and focus overlay. **Switch to Mac** changes the projector to HDMI 2, where the Mac is connected. The global shortcuts **Cmd+Opt+F** and **Cmd+Opt+H** remain available while the app runs. Open the Control Center control again and choose **Quit Nebula Focus** to stop it.

The app finds `adb` on `PATH` or in `/opt/homebrew/bin` or `/usr/local/bin`. If exactly one ADB device is connected and authorised, the app targets it by serial, even when offline or unauthorised devices are listed. If several are authorised, run `adb devices -l` to find the projector’s serial. Quit Nebula Focus, then relaunch it with:

```sh
open --env NEBULA_FOCUS_SERIAL=SERIAL "$HOME/Applications/Nebula Focus.app"
```

Add `--env NEBULA_FOCUS_ADB=/path/to/adb` to use a different ADB executable.
