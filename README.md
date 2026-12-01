# Cosmic Byte Nebula gamepad on macOS

A small wake tool for the **Cosmic Byte Nebula EG-C3070W** wireless gamepad and its 2.4 GHz USB receiver. Tested on an Apple silicon Mac. This is a community project, not an official Cosmic Byte driver.

## What it does

In Xbox mode, this receiver can appear as USB ID `24c6:542a` without a usable gamepad interface. The included Swift helper selects its USB configuration and sends startup packets. After the pad connects, the receiver reappears as `045e:028e` (`XBOX 360 For Windows`), which macOS handles with its built-in gamepad support. The tool does not install a kernel driver or modify firmware.

The pad also has D-input mode (`2563:0575`, `Wireless Gamepad`), which macOS can recognize without this tool. Hold **HOME for about 5 seconds** to change modes: LED 2 indicates Xbox mode; LED 1 indicates D-input mode.

## Requirements

- macOS on Apple silicon (the tested setup); other Macs are unverified.
- The Cosmic Byte Nebula EG-C3070W pad and its matching 2.4 GHz USB dongle.
- Xcode Command Line Tools for compiling the Swift helper. Run `xcode-select --install` if `swiftc` is missing.
- Quit OpenJoystickDriver before using the manual wake command, because only one program should claim the receiver.

## Connect once

Clone this repository, plug in the dongle, and run from the repository folder:

```bash
bash ./wake-gamepad.sh
```

Run the scripts with `bash` as shown above; the published files do not require executable permissions. The script builds `tools/gip-read` from the included Swift source when needed. Press **HOME** once to wake the pad. If it does not connect, hold **HOME for about 2 seconds** to pair; wait for LED 2 to stay solid. The default listening period is 120 seconds. For more time, run `bash ./wake-gamepad.sh 300`.

To confirm macOS sees the pad, run `hidutil list` and look for `045e:028e` / `Xbox360Gamepad`, or open Steam's controller input test. A dongle replug resets its USB wake state, so without automatic wake you may need to run the command again. Pairing between the pad and dongle normally persists.

## Wake automatically after replug

```bash
bash ./manage-auto-wake.sh install
bash ./manage-auto-wake.sh status
bash ./manage-auto-wake.sh uninstall
```

`install` builds the helper from source, copies it to `~/Library/Application Support/CosmicByteNebula/`, and installs a **per-user LaunchAgent**. While you are logged in, it checks every 15 seconds and wakes the receiver only when it is in the cold `24c6:542a` state. Press HOME if the pad itself is asleep. Logs are written to `~/Library/Logs/CosmicByteNebulaAutoWake.log`. `uninstall` removes the agent and installed copies.

The auto-wake agent and the manual command use the same Swift source. No prebuilt executable is required in the repository.

## Steam games with reversed stick direction

Steam may use a game's built-in controller handling instead of Steam Input. If stick directions are wrong in a game, open that game's **Controller Settings**, enable **Use Steam Input Translation**, and check the layout's stick inversion settings. This fixed both sticks in Life is Strange on the tested Mac while keeping the pad in Xbox mode. Test each affected game separately; this project does not change the device-wide axis mapping.

## Troubleshooting

- **Dongle not found:** Replug the 2.4 GHz receiver and rerun the script. Check that the pad is in Xbox mode (LED 2).
- **Pad does not link:** Press HOME to wake it, then hold HOME for about 2 seconds to pair if needed.
- **Build fails:** Install Xcode Command Line Tools with `xcode-select --install`.
- **Another program owns the receiver:** Quit OpenJoystickDriver, then retry.
- **D-input appears instead:** This mode works natively on macOS. Hold HOME for about 5 seconds to return to Xbox mode if desired.
- **No battery percentage:** The observed macOS HID data does not expose a reliable numerical charge level. The pad's LED behavior is the available indication.

## Project files

| File | Purpose |
|---|---|
| `wake-gamepad.sh` | Manual wake and connection check |
| `tools/gip-read.swift` | Source for the USB wake helper |
| `auto-wake.sh` | Detects a cold receiver for automatic wake |
| `manage-auto-wake.sh` | Installs, checks, and removes the user LaunchAgent |
| `docs/2026-11-20-controller-report.md` | Detailed input and latency observations |
| `docs/00-current-state.md` | Investigation history and current state |

The measured latency in the controller report is HID event delivery to the recorder, **not** physical press-to-game latency. This project has only been verified with the listed Nebula device; other controllers or dongles may behave differently.
