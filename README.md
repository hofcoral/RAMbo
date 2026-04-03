# RAMbo

RAMbo is a small macOS menu bar app for watching system CPU and RAM usage without opening Activity Monitor. It shows live system totals in the menu bar and lists the top running apps by memory usage in a compact popup.

## Download

[![Download RAMbo](https://img.shields.io/badge/Download-RAMbo-111111?style=for-the-badge)](https://github.com/hofcoral/RAMbo/releases/latest/download/RAMbo.app.zip)

## What it does

- Shows live CPU and RAM usage in the top bar
- Lists running apps sorted by RAM usage
- Updates automatically and resamples on app launches and quits
- Lets you quit apps directly from the list
- Supports right-click on the menu bar icon for `Quit RAMbo`

## Install

1. Download the app bundle or zip from the button above.
2. Unzip it if needed.
3. Drag `RAMbo.app` into `/Applications`.
4. Open it from Launchpad, Spotlight, or Applications.

## Use

- Left-click the menu bar icon to open the popup.
- Right-click the menu bar icon for the app menu.
- Click the `x` button next to any app to quit it.

## Build From Source

Open `RAMbo.xcodeproj` in Xcode and build the `RAMbo` scheme.

## Notes

- This is a lightweight v0 focused on quick visibility, not full system telemetry.
- The app icon is bundled in the project assets and included in the built app.
