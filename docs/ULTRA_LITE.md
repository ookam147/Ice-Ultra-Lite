# How Ice Ultra Lite stays small

This document explains the design decisions behind Ice Ultra Lite. For what the build does and how to install it, see the [README](../README.md).

## Goals

1. As little memory as possible, especially while idle.
2. No loss of behavior or responsiveness for the features that remain.
3. No dead code. A feature this build does not have is deleted, not switched off.

## Nothing runs while idle

A menu bar manager spends nearly all of its life waiting for the user, so the cheapest work is the work that is never scheduled.

- **No timers.** Upstream Ice refreshed its cache of menu bar items every five seconds. Ice Ultra Lite has no cache. Menu bar items are read from the window list only when search is opened or an item is temporarily shown.
- **No mouse or scroll monitoring.** Only two global event monitors exist: right mouse down (for the context menu) and left mouse dragged (for ⌘-drag). Hover and scroll to show are not part of this build, so there is nothing to track.
- **No observation while idle.** Fullscreen state and system menu bar hiding are computed when an event arrives, rather than observed through KVO.
- **Status items are the only windows.** The app has no settings window and no panel until search is opened.

## Search runs in its own process

The search panel looks small, but the first time it is used, macOS loads the frameworks behind text input (input methods, autocomplete), app icons (IconServices) and GPU-backed window drawing (Metal) into the process. None of these are ever unloaded, so after one search the main app used to sit at 27–38 MB instead of 12 MB.

Ice Ultra Lite therefore starts the search panel as a short-lived child process, by relaunching its own executable with `--menu-bar-search`:

1. Ice collects the searchable menu bar items and writes them to the child's standard input as one JSON line.
2. The child shows the panel. It only displays what it was given, so it needs no Accessibility permission.
3. When an item is selected, the child writes the choice to its standard output and quits. Ice validates that the item still exists and temporarily shows it.
4. When Ice closes the pipe or quits, the child quits as well.

Everything the first search loaded leaves with the child, and Ice is back at its idle footprint.

## Status items

Ice hides a section of the menu bar by placing an invisible status item at its edge and stretching that item to a very large width, which pushes everything to its left off screen. Two details keep this cheap:

- While stretched, the item's button is hidden. It shows nothing anyway, and a visible button thousands of points wide makes the window server allocate a backing store of that size.
- The hidden-section divider is collapsed to a width of 1 point instead of removed, so the item keeps its place as a section boundary.

Ice Ultra Lite creates two status items (`SItem`, the chevron, and `HItem`, the hidden-section divider) and reuses Ice's autosave names, so existing item positions carry over.

## Logging

Info and debug log messages are compiled out: the message strings are never built. Only warnings and errors reach the unified log.

## Build

`Scripts/build-native.py` compiles every source file in one whole-module optimization pass, strips the binary, generates the icon with `iconutil` and signs the bundle. It needs only the Command Line Tools.

## What cannot be reduced

- The first time a menu or window is drawn, macOS loads the Metal driver and window server plumbing into the process, which costs a few megabytes that stay.
- Memory reported by Activity Monitor includes compressed pages, so the effective cost under memory pressure is lower than the number suggests.

## Verified behavior

- 23 search policy regression checks (`Scripts/test-search.sh`).
- Type-check of all sources with no warnings.
- On-device measurement on one machine (Apple Silicon, macOS 15): launch 12 MB; toggling the hidden section repeatedly stays at 15 MB; 22 searches in a row settle at about 20 MB with no search sessions or pipes left behind.
- Manually checked: click to toggle, ⌘-drag, right-click menu, search and launch at login.

## Not yet verified

- Memory after weeks of continuous running.
- Multi-display setups and automatically hidden menu bars.
- Building the Xcode project with `xcodebuild`; only the command line build in `Scripts/build-native.py` has been run.
