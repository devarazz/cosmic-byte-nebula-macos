#!/bin/bash
# wake-gamepad.sh — Wake + pair the Cosmic Byte Nebula (ShanWan) 2.4 GHz dongle on macOS.
#
# Why this exists:
#   The dongle (VID 0x24c6 PID 0x542a) powers up in an unconfigured USB state, so macOS
#   exposes no interfaces and ignores it. This script selects its USB configuration and
#   sends the standard Xbox-style startup packets. Once the pad pairs over the radio, the
#   dongle re-enumerates as "Controller (XBOX 360 For Windows)" (045e:028e) — Microsoft's
#   own controller identity — which macOS binds NATIVELY with its built-in Xbox360Gamepad
#   driver. Result: the pad shows up everywhere (browsers, Steam, games) as an Xbox 360
#   controller.
#
# Safety:
#   Only standard, reversible USB control operations (select configuration, GIP startup
#   packets). No drivers installed, no firmware writes, nothing persistent. Replug resets
#   the wake-up (run again); the pad<->dongle RF pairing persists.
#
# Usage:  ./wake-gamepad.sh [secondsToListen]     (default: 120)

set -u
LISTEN_SECONDS="${1:-120}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL="${SCRIPT_DIR}/tools/gip-read"
TOOL_SRC="${SCRIPT_DIR}/tools/gip-read.swift"

bold() { printf "\033[1m%s\033[0m\n" "$*"; }
ok()   { printf "\033[32mOK  %s\033[0m\n" "$*"; }
warn() { printf "\033[33m!   %s\033[0m\n" "$*"; }

bold "== Cosmic Byte Nebula — gamepad wake-up (macOS) =="

# ---- 0. make sure no other driver app is holding the dongle ------------------
if pgrep -f "OpenJoystickDriver" >/dev/null 2>&1; then
  warn "The OpenJoystickDriver app appears to be running."
  warn "Quit it first — only one program may claim the dongle — then run this again."
  exit 1
fi

usb_state="$(ioreg -p IOUSB -w0 -l 2>/dev/null || true)"

# ---- 1. already done? --------------------------------------------------------
if printf '%s' "$usb_state" | grep -q "XBOX 360 For Windows"; then
  ok "Dongle is already connected as 'XBOX 360 For Windows' (045e:028e)."
  echo "    macOS has bound it natively — just play. Nothing to do."
  exit 0
fi

# ---- 2. D-input face? (works natively without any script) --------------------
if printf '%s' "$usb_state" | grep -q "Wireless Gamepad"; then
  ok "Pad is in D-input mode — macOS uses it natively as 'Wireless Gamepad'."
  echo "    No script needed. For Xbox-style mode (Steam etc.), hold HOME ~5 s"
  echo "    on the pad to switch (LED 2), then run this script."
  exit 0
fi

# ---- 3. cold dongle found? (24c6:542a, decimal VID 9414) ---------------------
if ! printf '%s' "$usb_state" | grep -q '"idVendor" = 9414'; then
  warn "Dongle not found."
  echo "    Plug the 2.4 GHz USB receiver, wait 2 seconds, and run this again."
  exit 1
fi
ok "Dongle found (cold GIP state 24c6:542a — waking it up)."

# ---- 4. tool present? else build from source ---------------------------------
if [ ! -x "${TOOL}" ]; then
  warn "Prebuilt tool missing — building from source (takes ~10 s, needs Command Line Tools)..."
  built=0
  for sdk in "$(xcrun --sdk macosx --show-sdk-path)" \
             /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk; do
    [ -d "$sdk" ] || continue
    if CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/nebula-clang-cache" \
       swiftc -sdk "$sdk" -parse-as-library -O -o "$TOOL" "$TOOL_SRC"; then
      built=1
      break
    fi
  done
  if [ "$built" -ne 1 ]; then
    warn "Build failed. Install Command Line Tools with:  xcode-select --install"
    exit 1
  fi
  ok "Built tools/gip-read from source."
fi

# ---- 5. wake the dongle and listen while the user pairs ---------------------
bold "NOW, on the gamepad:"
echo "    • Press HOME once to wake it (the pad sleeps after ~5 min idle)."
echo "    • If it does not link: hold HOME ~2 s — 4 LEDs blink while pairing,"
echo "       then LED 2 stays solid when linked. Dongle: green = searching, red = power."
echo ""
bold "== listening to the dongle for ${LISTEN_SECONDS} s — press HOME on the pad =="

"${TOOL}" "${LISTEN_SECONDS}"
RC=$?

# ---- 6. result check ---------------------------------------------------------
sleep 5
usb_after="$(ioreg -p IOUSB -w0 -l 2>/dev/null || true)"
if printf '%s' "$usb_after" | grep -q "XBOX 360 For Windows"; then
  ok "Connected! Dongle re-enumerated as 'XBOX 360 For Windows' (045e:028e)."
  echo "    macOS bound it natively — test at https://gamepad-tester.com or any game."
  exit 0
elif printf '%s' "$usb_after" | grep -q "Wireless Gamepad"; then
  ok "Pad linked in D-input mode ('Wireless Gamepad') — also native, also fine."
  exit 0
else
  warn "Not linked yet (tool exit code ${RC})."
  echo "    1. Press HOME once on the pad (wake). 2. If nothing, hold HOME ~2 s (pair)."
  echo "    3. Still nothing: replug the dongle and run this script again."
  exit 2
fi
