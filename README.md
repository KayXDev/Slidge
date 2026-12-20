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

Paste this in Terminal. It builds Slidge on your Mac, puts it in Applications and opens it:

```bash
git clone https://github.com/KayXDev/Slidge.git && ./Slidge/scripts/install.sh
```

If macOS offers to install the command line developer tools, accept, wait for it to finish and run the command again.

Needs macOS 14 or later. Slidge asks for no permissions and never connects to the internet.

## Development

```bash
./scripts/build.sh   # creates a universal dist/Slidge.app and dist/Slidge.dmg
swift test           # runs the gesture tests (needs Xcode)
```

## How it works

macOS has no public API for raw trackpad contacts or for the built-in display's brightness, so Slidge uses two private frameworks, `MultitouchSupport` (which also drives the haptic motor) and `DisplayServices`. That means it cannot go on the App Store, and a future macOS could break it. Volume uses Core Audio.

Brightness control applies to the built-in display. Outputs with no software volume, such as many HDMI monitors, show a dash instead of a level.
