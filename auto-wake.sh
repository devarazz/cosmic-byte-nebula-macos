#!/bin/bash
# User-session launchd helper: wake a cold Nebula receiver after USB replug.
# Only the local, reversible USB operations in gip-read.swift are used.

set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL="${SCRIPT_DIR}/tools/gip-read-autowake"

# The official app and this raw USB helper must not claim the receiver together.
if pgrep -f '[O]penJoystickDriver' >/dev/null 2>&1; then
  exit 0
fi

# Match vendor, product, and location within the same USB device record. The
# receiver's serial is corrupt, and its location can change with the USB port.
usb_state="$(ioreg -p IOUSB -c IOUSBHostDevice -r -w0 -l 2>/dev/null)" || exit 0
cold_location="$(printf '%s\n' "$usb_state" | awk '
  /^\+-o / {
    if (vendor == 9414 && product == 21546 && location != "") found = location
    vendor = 0; product = 0; location = ""
  }
  /"idVendor" = / { vendor = $3 + 0 }
  /"idProduct" = / { product = $3 + 0 }
  /"locationID" = / { location = $3 }
  END {
    if (vendor == 9414 && product == 21546 && location != "") found = location
    if (found != "") print found
  }
')"
[ -n "$cold_location" ] || exit 0
[ -x "$TOOL" ] || { echo "$(date): wake tool missing: $TOOL"; exit 1; }

echo "$(date): cold Nebula receiver at location $cold_location; sending wake sequence"
"$TOOL" 8
tool_rc=$?

usb_after="$(ioreg -p IOUSB -c IOUSBHostDevice -r -w0 -l 2>/dev/null)" || exit 0
if printf '%s\n' "$usb_after" | grep -q '"idVendor" = 1118' &&
   printf '%s\n' "$usb_after" | grep -q '"idProduct" = 654'; then
  echo "$(date): receiver connected as Xbox 360 (045e:028e)"
else
  echo "$(date): wake sent (tool exit $tool_rc); waiting for pad HOME/pairing"
fi
exit 0
