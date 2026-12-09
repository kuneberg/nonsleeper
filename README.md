# NonSleeper

A macOS app that controls `caffeinate` sessions from a menu bar icon, a desktop widget and a main window.

## Build

```sh
xcodegen generate
xcodebuild -project NonSleeper.xcodeproj -scheme NonSleeper -derivedDataPath build -allowProvisioningUpdates build
open build/Build/Products/Debug/NonSleeper.app
```

`NonSleeper.xcodeproj` is generated from `project.yml` and is not checked in.
The signing team lives in `Config/Signing.xcconfig`; the app group ID is derived from it.

## Layout

- `NonSleeper/` – the app: `SessionManager` runs `/usr/bin/caffeinate`, `StatusItemController` is the menu bar icon, `MainWindowController` toggles the Dock icon with the window.
- `NonSleeperWidget/` – the WidgetKit extension: the desktop widget and the Control Center controls (macOS 26+). Their buttons send a `SessionCommand` to the app, launching it in the background if needed.
- `Scripts/` – generators for the app icon and the Control Center symbols. Bump `CURRENT_PROJECT_VERSION` in `project.yml` when widgets or controls change, or macOS keeps the cached ones.
- `Shared/` – the session model, the command format and the snapshot file in the app group container that the widget reads.
