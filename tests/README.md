# Control Center checks

Run the fast checks after installing the app:

```sh
./install-macos-app
./test-macos-control
```

The fast checks rebuild the app, verify both signed bundles and their App Intents metadata, confirm the installed extension is the only registered copy, and call the control's intent to check that it requests the actions chooser. They don't change Control Center's layout or contact the projector.

The interactive UI test searches the Edit Controls gallery for Nebula Focus, drags **Projector** into Control Center, activates it, and checks that the app opens the chooser with **Power On**, **Open Focus**, and **Switch to Mac**. Run it from a logged-in desktop in a test macOS account because it changes that account's Control Center layout:

```sh
xcodebuild -project NebulaFocus.xcodeproj -scheme NebulaFocus \
  -configuration Release -derivedDataPath build/UITestDerivedData \
  -destination 'platform=macOS' CODE_SIGN_IDENTITY=- test
```

The gallery UI test uses the installed app at `~/Applications/Nebula Focus.app`. Set `NEBULA_INSTALLED_APP` to test another installation path. macOS must allow Xcode's UI test runner to control the desktop. The test only opens the chooser.

To check the Open Focus crash regression without changing Control Center's layout
or contacting the projector, run only the window lifecycle test:

```sh
xcodebuild -project NebulaFocus.xcodeproj -scheme NebulaFocus \
  -configuration Release -derivedDataPath build/FocusRegressionDerivedData \
  -destination 'platform=macOS' CODE_SIGN_IDENTITY=- \
  -only-testing:NebulaControlUITests/ControlCenterUITests/testOpenFocusAndCloseWindowsKeepsAppRunning test
```

This test launches the newly built app with a deliberately failing ADB executable,
clicks **Open Focus**, and closes and reopens the focus window three times. It
checks that failures remain visible and closing either window leaves the app running.

To verify that direct startup skips the chooser, run the same command with
`-only-testing:NebulaControlUITests/ControlCenterUITests/testDirectFocusLaunchSkipsChooser`.
This uses `--open-focus` and a failing ADB executable, so it does not contact the projector.

To check that reopening the running app restores the chooser after closing it,
use `-only-testing:NebulaControlUITests/ControlCenterUITests/testReopeningRunningAppRestoresChooser`.
This closes and reopens the chooser three times through Launch Services and checks
that the same process displays all three projector actions each time.
