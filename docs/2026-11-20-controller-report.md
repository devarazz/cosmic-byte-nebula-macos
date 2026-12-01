# Cosmic Byte Nebula controller diagnostic report — 2026-11-20

## Verdict

The dongle is connected and macOS exposes it as `045e:028e` “Controller(XBOX 360 For Windows” through its native `Xbox360Gamepad` HID driver. A two-minute active HID capture recorded 4,546 input changes without a disconnect. Both sticks, both triggers, the face-button group, D-pad, shoulders, stick clicks, and HOME produced input. A separate 10-second hands-off capture recorded zero input changes. These observations support a working USB and input path. They do not establish the controller's physical wear, battery health, radio range, rumble operation, or complete press-to-game latency.

## Connection path

The 2.4 GHz receiver initially appeared as an unconfigured ShanWan `24c6:542a` USB device. The local wake tool selected USB configuration 1 and sent five benign startup packets through OUT endpoint `0x02`. It received a GIP announce frame through IN endpoint `0x81`. After radio pairing, the receiver re-enumerated at the same USB location (`0x02100000`) as `045e:028e`. macOS bound its built-in `Xbox360Gamepad` HID driver. No third-party driver or firmware change was involved in this connection.

Current USB presentation: full-speed 12 Mb/s link, product version `0x0110`, 500 mA **allocated USB power** (not a measured power draw), 20-byte maximum HID input report, and `ReportInterval = 4000` in the HID registry (consistent with a nominal 4 ms interval). The connection remained present after all captures.

## Controls observed

The HID device advertises 15 button bits, four signed 16-bit stick axes, and two 8-bit trigger axes. The button names below use the Xbox-style descriptor layout and the user's directed presses. The individually isolated L3, R3, and HOME mappings are especially well supported.

| Physical control | HID output | Active capture result |
|---|---|---|
| A, B, X, Y | Button IDs 1–4 | All four IDs produced press and release events (14, 20, 22, and 17 presses respectively). Exact physical-to-ID mapping was not isolated one button at a time. |
| D-pad up/down/left/right | Button IDs 12–15 | All four IDs produced press and release events (7, 4, 2, and 7 presses respectively). Direction-to-ID mapping follows descriptor order and was not isolated. |
| Left/right shoulder | Button IDs 5–6 | Both IDs produced many press and release events (57 and 50 presses in the active capture). |
| Left/right trigger | Axes 50 and 53 | Both varied over the full advertised 0–255 range and returned to 0. |
| Left stick | Axes 48 and 49 | Both varied over nearly the full signed range. X: −32768 to +32512; Y: −32768 to +32512. |
| Right stick | Axes 51 and 52 | Both varied over nearly the full signed range. X: −32768 to +32512; Y: −32768 to +32512. |
| L3 (left stick click) | Button ID 7 | Isolated 12-second test: 29 clean press/release pairs. |
| R3 (right stick click) | Button ID 8 | Isolated 12-second test: 23 clean press/release pairs. |
| HOME | Button ID 11 | Isolated 10-second test: 11 clean press/release pairs; connection stayed up. |
| START and SELECT/BACK | Button IDs 9–10 | Both IDs produced events in dedicated tests, but START-only and SELECT-only attempts overlapped. Their individual physical mapping and whether each independently behaves correctly remain unresolved. |

All stick axes ended at 0 or −256 in the two-minute capture, within 0.8% of the signed range's center. The later 10-second hands-off capture emitted **zero events**, so there was no obvious spontaneous button activity or moving-stick chatter during that interval. This is a short idle observation, not a calibrated dead-zone or long-term drift test.

## Timing and performance

The recorder read the HID event timestamp and compared it with its own callback time. This measures **macOS HID event-to-recorder delivery**, after the receiver has already reported the event. It does not include finger actuation, the radio link, USB wait, game engine processing, or display response.

| Sample | Median | 95th percentile | 99th percentile | Maximum |
|---|---:|---:|---:|---:|
| Button events (572) | 0.313 ms | 2.626 ms | 4.469 ms | 6.863 ms |
| Axis events (3,974) | 0.254 ms | 2.271 ms | 4.849 ms | 24.001 ms |
| All events (4,546) | 0.260 ms | 2.342 ms | 4.746 ms | 24.001 ms |

During stick motion, successive *changed values* on each stick axis were typically about 8.0 ms apart (median 8.02–8.03 ms). This is an observed change cadence, not a definitive USB polling rate: unchanged reports do not create value-change callbacks. The HID registry's `ReportInterval = 4000` suggests a nominal 4 ms report interval, but that alone does not prove every key press reaches the game within 4 ms. True press-to-game or press-to-photon latency requires a synchronized physical stimulus and output recording, such as a high-speed camera or electrical trigger.

## Condition and limits

- The receiver stayed enumerated for the two-minute active test and the later tests; no disconnect was observed.
- The tested controls generated input. The main capture had many repeated presses because the user exercised controls repeatedly; those counts are not an electrical bounce measurement.
- The pad's battery percentage and health were unavailable from the inspected macOS HID properties. The receiver's 500 mA allocation is not a battery reading.
- Rumble, wireless range, missed-packet rate, and physical wear were not measured. No forced rumble or destructive device tests were performed.
- GameController.framework returned zero controllers to the command-line probe in this session, even though `hidutil` and IOHIDManager saw the native HID device. This report therefore uses HID input evidence rather than a live GameController API test. Historical GameController input was verified on 2026-10-18.
- The prebuilt `gip-read` process was killed in the agent environment, so a freshly compiled copy with direct USB access was used to wake the receiver. The repository's cold-start script reliability was not re-tested after that change.

## Method

Read-only USB/HID inspection used `system_profiler SPUSBHostDataType`, `ioreg`, and `hidutil list`. A local IOHIDManager recorder matched `045e:028e`, enumerated its elements, and logged value changes and HID timestamps. Captures were one two-minute active run, targeted 10–12 second button runs, and one 10-second hands-off run. Raw temporary logs were written under `/tmp/nebula-*-2026-11-20.csv`; the summary above preserves the relevant results in the project.

## Later replug test, same day

A per-user auto-wake LaunchAgent was installed after this diagnostic capture. The user
unplugged and replugged the receiver and pressed HOME. The agent detected cold
`24c6:542a` at 20:42:19 IST, sent the wake sequence, and the receiver appeared again
as `045e:028e` by 20:42:24. `hidutil list` showed `AppleUserHIDDevice` /
`Xbox360Gamepad` afterward. This verifies automatic reconnection in the logged-in
Mac session. Live button input was not repeated after that replug.

## Battery inquiry, same day

The live `045e:028e` device's macOS HID and USB properties contained no battery
percentage, voltage, or charging state. The receiver's 500 mA USB power allocation
describes the USB port budget, not the gamepad battery. The archived C3070W manual
specifies a 600 mAh design capacity (not current charge) and says the mode indicator
blinks quickly when the battery is low, slowly while charging in connected mode,
and stops blinking when fully charged. The current USB presentation cannot supply
a trustworthy numerical percentage.
