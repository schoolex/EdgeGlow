<p align="center"><img src="Assets/EdgeGlow.png" width="132" alt="EdgeGlow icon"></p>

# EdgeGlow

**An open-source macOS alternative to Robobloq’s SyncLight app.** Match the lights behind your monitor to the colours along the screen edges, pick a steady colour for your desk, or create a moving pattern.

EdgeGlow runs in the menu bar. It talks directly to the strip over USB. It needs no account, cloud service or manufacturer software.

<p align="center"><img src="Assets/Patterns.gif" width="360" alt="The EdgeGlow panel playing Rainbow Wave, Light Trail and Custom Wave around a monitor"></p>

## Is my strip supported?

Tested with a **Robobloq SyncLight USB HID controller** on a 27-inch, 16:9 display with 92 LEDs and firmware 1.9.6. The controller identifies itself as ROBOBLOQ USBHID with vendor ID `0x1A86` and product ID `0xFE07`.

To check your strip, open **System Information → USB** and look for those IDs. Strips that only get power from USB, Bluetooth strips and USB serial controllers are unsupported. Other firmware and LED counts are unverified.

## Download

**[Download EdgeGlow 1.7.2 for macOS](https://github.com/schoolex/EdgeGlow/releases/download/v1.7.2/EdgeGlow-1.7.2-macOS.zip)** · macOS 14+ · Apple silicon and Intel

Open the ZIP, drag EdgeGlow to Applications, quit Robobloq SyncLight and launch EdgeGlow. Look for its icon in the menu bar. The Intel build has not been tested on an Intel Mac.

This build is ad hoc signed. Apple has not notarized it. If macOS blocks the first launch and you trust the download, use **System Settings → Privacy & Security → Open Anyway**. See the [release notes and checksum](https://github.com/schoolex/EdgeGlow/releases/tag/v1.7.2).

## Install from source

You need macOS 14 or later, a recent Swift compiler and write access to Applications. Development and hardware tests ran on an Apple silicon Mac. This repository provides source builds. There is no notarized installer.

1. Quit the manufacturer's SyncLight app. Disable its login item if it starts automatically. Only one app should control the strip.
2. Install Apple's Command Line Tools with `xcode-select --install` if needed.
3. In Terminal, run the following commands. The script runs the hardware-free tests, builds the app, replaces any existing copy in Applications and starts EdgeGlow.

```sh
git clone https://github.com/schoolex/EdgeGlow.git
cd EdgeGlow
./script/build_and_run.sh --verify
```

4. Click the light icon in the menu bar. Choose **Screen**, **Colour** or **Pattern**.
5. For automatic startup, open **Strip Setup…** and turn on **Open at login**.

## The panel

<img src="Assets/Panel.png" width="320" alt="The EdgeGlow panel with a live light preview, mode buttons, colour field, presets and brightness">

The picture at the top shows the colours EdgeGlow is sending to the strip, as they fall around your monitor. The switch turns the lights off and on. If something needs attention, the panel says what is wrong and how to fix it, and the menu bar icon becomes a warning triangle. Right-click the icon to turn the lights off or quit.

## Screen Sync

Allow EdgeGlow under **System Settings → Privacy & Security → Screen & System Audio Recording** (called **Screen Recording** on some versions). Quit and reopen EdgeGlow if macOS asks.

Choose **Screen**, then pick the monitor if you have more than one. Open **Strip Setup…** and click the corner where the USB cable joins the strip, **as you face the screen**. The dots show the strip’s route and fade towards its far end. Set **Direction from USB** if they run the wrong way. For a strip that covers only the left, top and right edges, choose **3 sides** and click the starting corner.

On a four-sided 92-LED strip starting at the bottom left and running clockwise, the mapping is:

| Edge | LEDs | Direction |
| --- | --- | --- |
| Left | 1–17 | Up |
| Top | 18–46 | Right |
| Right | 47–63 | Down |
| Bottom | 64–92 | Left |

EdgeGlow reads a 192 × 108 image at least 30 times per second while the screen is changing. Each LED takes its colour from the nearest quarter of the screen, favouring bright, vivid areas near the edge, so a video in a window still lights the wall. Changes are smoothed and sent up to 30 times per second. Neighbouring LEDs with similar colours share a command, with up to 24 sections per update, because longer, faster messages can freeze the controller. Actual speed depends on screen changes and USB throughput.

<img src="Assets/Setup.png" width="320" alt="Strip Setup, with the USB corner, sides, direction, display power and login settings">

## Colour

Choose **Colour** to stop screen capture and set the whole strip to one colour. Drag in the colour field, choose one of eight presets, or use the eyedropper button for the full Mac colour picker. EdgeGlow remembers the mode, colour and brightness across launches.

Choose **Screen** to follow the display again. Turning the lights off stops capture and patterns, then powers the LEDs off. EdgeGlow retries until the controller accepts the command, and turns the strip off again if you reconnect it while EdgeGlow is off. It also powers the LEDs off when the app quits.

The lights turn off automatically when all your Mac’s displays sleep or the Mac itself sleeps, in every mode. They come back when a display wakes, unless you turned the lights off.

To change this, open **Strip Setup…** and use **Turn off when**. With several displays you can pick one, so the lights go off with your monitor while your laptop stays on. This works when macOS stops seeing the monitor or puts it to sleep; some monitors stay connected after you press their power button, and EdgeGlow cannot tell that they are off. **Never** keeps Colour and Pattern lit while the displays sleep. The lights still go off when the Mac itself sleeps.

## Patterns

Choose **Pattern** in the panel. Moving effects use 11 groups across the strip at up to 30 updates per second, so each update fits in one USB message. Choose **Rainbow Wave** for a moving spectrum, **Breathe** for a gentle fade, or **Light Trail** for a moving point with a fading tail. Breathe and Light Trail use the colour you pick below them.

### Make a custom wave

1. Choose **Custom Wave**. It starts with your current colour and its opposite.
2. Click a colour, then drag in the field to change it.
3. Use **+** to add up to eight colours, or the bin to remove the selected one. A wave needs at least two.
4. Drag the speed slider for a cycle of 12 seconds (**Slow**) to 2.5 seconds (**Fast**). Use **Reverse direction** to run it the other way.

EdgeGlow blends between the colours in sequence and loops back to the first. The pattern, speed, direction and palette persist after you quit. Patterns work without screen capture.

## Schedule

<img src="Assets/Schedule.png" width="320" alt="Three schedules: turn on at 8:00, dim to a warm colour at 21:00 and turn off at 23:00"> <img src="Assets/ScheduleEditor.png" width="320" alt="Editing a schedule: time, days, action, colour and brightness">

Click **Schedule…** in the panel, then **Add Schedule**. Pick a time, the days of the week and what should happen:

- **Turn on** — lights on, with an optional mode, colour and brightness.
- **Adjust** — change the mode, colour or brightness without turning the lights on or off, such as dimming them at 21:00.
- **Turn off** — lights off.

Add as many as you need, and use the switch beside each one to pause it. The panel shows what happens next. Changes you make yourself last until the next scheduled time.

Schedules run while EdgeGlow is open, so turn on **Open at login** in Strip Setup. If your Mac was asleep or EdgeGlow was closed at the scheduled time, the change happens when it is back. A schedule does not wake your Mac or light the strip while the displays sleep.

## Privacy

Screen Sync processes the selected display in memory. EdgeGlow does not record audio, save screenshots or send screen contents over a network. The strip receives colour commands over USB. Colour and Pattern work without screen recording access. On first launch you can decline the prompt and choose either.

## Troubleshooting

- **No light strip found** — Quit any other light controller, check the USB IDs and reconnect the strip to a data-capable port.
- **The strip stopped responding** — The controller has stopped accepting USB commands, so the lights can stay on after you turn them off. Unplug the strip, wait a few seconds and plug it back in.
- **Colours appear on the wrong edge** — Check the selected display, starting corner, direction and number of sides. Edge lengths are estimated for a 16:9 display.
- **Screen access is on but sync does not start** — Quit EdgeGlow, remove its old entry from Screen Recording settings, then reopen the app and approve the new request. A rebuild with a different signature can require fresh approval.
- **No window appeared** — EdgeGlow lives in the menu bar. Click its light icon to open the panel.

## Updates, signing and removal

Run `git pull --ff-only` followed by `./script/build_and_run.sh --verify` to update. Local builds use ad hoc signing by default. To reuse a signing identity already in your Keychain, set `EDGEGLOW_SIGN_IDENTITY` to its name before building.

To uninstall, turn off Open at login, quit EdgeGlow and move EdgeGlow from Applications to the Trash. You can also remove its screen recording permission.

## Development

Run `./build.sh --check` to test and compile without installing or stopping the running app. The build uses Swift, AppKit, SwiftUI, ScreenCaptureKit, IOKit and ServiceManagement. No external package dependencies are required.

Run `./script/screenshots.sh` to redraw the panel images in this README. It uses a simulated strip and needs `ffmpeg`.

Optional hardware tests change the lights. Quit EdgeGlow and SyncLight before running them. They assume a 92-LED controller.

```sh
swiftc Tests/Manual/main.swift Glow.swift Sample.swift Strip.swift Panel.swift Preview.swift Schedule.swift SchedulePage.swift -o /tmp/edge-manual
/tmp/edge-manual
swiftc -O Tests/Integration/main.swift Glow.swift Sample.swift Strip.swift Panel.swift Preview.swift Schedule.swift SchedulePage.swift -o /tmp/edge-integration
/tmp/edge-integration
swiftc -O Tests/Speed/main.swift Strip.swift -o /tmp/edge-speed
/tmp/edge-speed
```

The speed test measures completed USB writes. It cannot measure visible LED refresh. To test live capture, run EdgeGlow and use `swift Tests/Live/main.swift` to show moving colour bands on the primary display for 22 seconds.

Bug reports and pull requests are welcome. Include macOS version, USB IDs, LED count, mounting direction and steps to reproduce. Omit serial numbers and private screen content.

## Credits and licence

Independent project. Robobloq does not sponsor or endorse EdgeGlow. SyncLight and Robobloq belong to their respective owners.

USB protocol references include the [OpenDX protocol notes](https://github.com/ayhamo/OpenDX/blob/main/DX-Light-protocol.md) and [Jake Build's SyncLight driver](https://github.com/jakebuild/synclight).

[MIT licence](LICENSE)
