<div align="center">

<img src="Assets/icon.png" width="128" alt="">

# Slidge

**Brightness, volume and quick actions on your Mac trackpad.**

[![Release](https://img.shields.io/github/v/release/KayXDev/Slidge?label=release&color=5B6CFF)](https://github.com/KayXDev/Slidge/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-1C1D24)
![Apple silicon](https://img.shields.io/badge/Apple%20silicon-M1%20or%20later-1C1D24)
![Swift](https://img.shields.io/badge/Swift-native-FF8A3D)

[Download](https://github.com/KayXDev/Slidge/releases/latest) · [Features](#features) · [Installation](#installation) · [FAQ](#faq)

<img src="Assets/overview.png" width="820" alt="Illustration: sliding up the left edge of the trackpad raises the brightness, resting a finger at the top shows five buttons in the notch, and sliding up the right edge raises the volume">

</div>

## Overview

Slide one finger up or down the edge of the trackpad to adjust brightness or volume. The level flows out of the notch while you slide and disappears when you lift your finger.

Rest a finger at the top instead and five buttons appear, to copy, paste, undo and more without reaching for the keyboard.

Slidge is a small native app that lives in the menu bar. Brightness and volume need no permissions, and there is no account. Its only connection is a daily check on GitHub for a newer version, which sends nothing but the request itself.

## Features

| | |
|---|---|
| **Continuous control** | The level follows your finger instead of jumping through 16 steps. |
| **Trackpad buttons** | Optional. Five buttons along the top for copy, paste, undo, screenshots, music and more. You choose what each one does. |
| **Notch animation** | Two styles, Drop and Wings, with optional glow and percentage. Macs without a notch are supported too. |
| **Haptic feedback** | A light tick every 10 % and a stronger one at both ends. |
| **No accidental changes** | Two-finger scrolling, clicking, dragging and typing are ignored, and the cursor stays still while you slide. |
| **Configurable edges** | Choose what each edge does, how wide it is and how fast it responds, with a live view of your fingers. |
| **External monitors** | Brightness also moves monitors that support DDC/CI, and Apple displays on Macs without a built-in screen. |
| **Your colors** | Pick a preset or any color you like, separately for brightness and volume. |
| **Two languages** | English and Spanish, following your system language. |

## Installation

1. Download `Slidge.dmg` from the [latest release](https://github.com/KayXDev/Slidge/releases/latest).
2. Open it and drag **Slidge** onto **Applications**.
3. Open Slidge. macOS blocks Slidge the first time because it is not notarized by Apple. Go to **System Settings → Privacy & Security**, **scroll almost all the way to the bottom** and click **Open Anyway**. You only need to do this once.

**Requirements:** a Mac with Apple silicon and macOS 14 Sonoma or later. For Intel Macs, see [Building from source](#building-from-source).

## Usage

| Gesture | Default action |
|---|---|
| Slide along the **left** edge | Brightness |
| Slide along the **right** edge | Volume |
| Rest a finger at the **top**, slide to choose and lift | Copy, paste, undo, screenshot, play or pause |

| Shortcut | Action |
|---|---|
| **Control + Option + S** | Pause or resume Slidge |
| **Control + Option + M** | Mute or unmute the volume |

Open the settings from the menu bar icon. If you have hidden the icon, open Slidge again from Applications.

### Trackpad buttons

<div align="center">
<img src="Assets/buttons.png" width="820" alt="Illustration in three steps: rest a finger at the top of the trackpad and the buttons drop from the notch, slide sideways to choose one, and lift to run it">
</div>

1. Open the settings and turn on **Buttons at the top**. macOS asks for the Accessibility permission the first time.
2. Rest one finger at the top of the trackpad until the buttons appear, slide to the one you want and lift. To leave without choosing, move your finger down.
3. To change what a button does, click it in the picture of the trackpad in the settings.

| | Actions you can choose |
|---|---|
| **Editing** | Copy, paste, cut, select all, undo, redo |
| **Tabs** | New tab, close tab |
| **System** | Screenshot, Mission Control, lock screen, mute |
| **Media** | Previous, play or pause, next |

## FAQ

<details>
<summary><b>Why do the buttons need the Accessibility permission?</b></summary>
<br>
macOS asks for it before an app may press keys for you, and Copy is Slidge pressing ⌘C. Screenshot, Mission Control and Mute work without it, and so do the slides. Slidge does not read what you type.
</details>

<details>
<summary><b>The buttons stopped working after an update</b></summary>
<br>
Slidge is not signed with an Apple developer certificate, so macOS forgets the permission when the app changes. Open the settings, click <b>Allow…</b> and turn Slidge on again in System Settings → Privacy & Security → Accessibility.
</details>

<details>
<summary><b>I don't feel any vibration</b></summary>
<br>
Check that <b>Force Click and haptic feedback</b> is on in System Settings → Trackpad, and that <b>Haptic ticks</b> is on in Slidge.
</details>

<details>
<summary><b>The level shows a dash</b></summary>
<br>
The current output has no software volume, as with many HDMI monitors, so it cannot be adjusted from the Mac.
</details>

<details>
<summary><b>Does it work with external displays?</b></summary>
<br>
Yes. Brightness moves the built-in display and, by the same amount, every external monitor that answers DDC/CI (most monitors connected over USB-C, DisplayPort or HDMI to a Mac with Apple silicon). On a Mac without a built-in display, Apple displays are supported too. Volume applies to whichever output is selected.
</details>

<details>
<summary><b>Why isn't it on the App Store?</b></summary>
<br>
macOS has no public API for raw trackpad contacts or for the built-in display's brightness. Slidge relies on private Apple frameworks, which the App Store does not allow and which a future macOS update could change.
</details>

## Building from source

This builds Slidge for your Mac, installs it in Applications and opens it:

```bash
git clone https://github.com/KayXDev/Slidge.git
./Slidge/scripts/install.sh
```

It needs Apple's command line developer tools. If macOS offers to install them, accept and run the script again when it finishes.

| Command | Result |
|---|---|
| `./scripts/build.sh` | Universal `Slidge.app` and `Slidge.dmg` in `dist/` |
| `swift test` | Runs the gesture tests (needs Xcode) |

### Project structure

| Path | Contents |
|---|---|
| `Sources/SlidgeCore` | Gesture recognition, with no system dependencies |
| `Sources/Slidge` | App, notch animation, settings, brightness and volume |
| `Sources/CPrivate` | Bridge to Apple's `MultitouchSupport` and `DisplayServices` |

## Feedback

Found a bug or have an idea? [Open an issue](https://github.com/KayXDev/Slidge/issues) and include your Mac model and macOS version.
