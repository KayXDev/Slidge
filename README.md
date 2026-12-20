<p align="center"><img src="Assets/icon.png" width="160" alt="Slidge icon"></p>
<h1 align="center">Slidge</h1>
<p align="center">The edges of your Mac trackpad are now sliders.</p>

Slide one finger up or down the **left edge** to change the brightness, or the **right edge** to change the volume. The level flows out of the notch while you slide and tucks back in when you let go.

## Features

- Continuous control that follows your finger, not 16 fixed steps
- Two notch animations, with optional glow and percentage
- A light haptic tick every 10 % and at both ends
- The cursor stays where it was while you slide
- Two-finger scrolling, clicking, dragging and typing are left alone
- Choose what each edge does, its width and its speed, with a live view of your fingers
- Works without a notch too. English and Spanish

## Install

<p><a href="https://github.com/KayXDev/Slidge/releases/latest/download/Slidge.dmg"><b>⬇ Download Slidge.dmg</b></a> (Apple silicon, macOS 14 or later)</p>

1. Open `Slidge.dmg` and drag **Slidge** onto **Applications**.
2. Open Slidge. The app is not notarized by Apple, so macOS blocks it the first time: close the warning, go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. This is only needed once.

Slidge asks for no permissions and never connects to the internet.

### Intel Macs, or if you prefer to build it

```bash
git clone https://github.com/KayXDev/Slidge.git && ./Slidge/scripts/install.sh
```

This needs Apple's command line developer tools. If macOS offers to install them, accept, wait for it to finish and run the command again. An app built this way opens without the warning.

## Development

```bash
./scripts/build.sh   # creates a universal dist/Slidge.app and dist/Slidge.dmg
swift test           # runs the gesture tests (needs Xcode)
```

## How it works

macOS has no public API for raw trackpad contacts or for the built-in display's brightness, so Slidge uses two private frameworks, `MultitouchSupport` (which also drives the haptic motor) and `DisplayServices`. That means it cannot go on the App Store, and a future macOS could break it. Volume uses Core Audio.

Brightness control applies to the built-in display. Outputs with no software volume, such as many HDMI monitors, show a dash instead of a level.
