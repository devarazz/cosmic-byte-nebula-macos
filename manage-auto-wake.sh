#!/bin/bash
# Install, inspect, or remove the per-user Nebula auto-wake LaunchAgent.
set -euo pipefail

LABEL="com.cosmicbyte.nebula.autowake"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${HOME}/Library/Application Support/CosmicByteNebula"
AGENT_DIR="${HOME}/Library/LaunchAgents"
AGENT_PATH="${AGENT_DIR}/${LABEL}.plist"
LOG_DIR="${HOME}/Library/Logs"
LOG_PATH="${LOG_DIR}/CosmicByteNebulaAutoWake.log"
DOMAIN="gui/$(id -u)"
TOOL="${SCRIPT_DIR}/tools/gip-read-autowake"

case "${1:-}" in
  install)
    if [ ! -x "$TOOL" ]; then
      echo "Building local wake tool from tools/gip-read.swift..."
      built=0
      for sdk in "$(xcrun --sdk macosx --show-sdk-path)" \
                 /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk; do
        [ -d "$sdk" ] || continue
        if CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/nebula-clang-cache" \
           swiftc -sdk "$sdk" -parse-as-library -O \
             -o "$TOOL" "${SCRIPT_DIR}/tools/gip-read.swift"; then
          built=1
          break
        fi
      done
      [ "$built" -eq 1 ] || { echo "Could not build the wake tool." >&2; exit 1; }
    fi
    mkdir -p "$AGENT_DIR" "$LOG_DIR" "$INSTALL_DIR/tools"
    install -m 755 "${SCRIPT_DIR}/auto-wake.sh" "${INSTALL_DIR}/auto-wake.sh"
    install -m 755 "$TOOL" "${INSTALL_DIR}/tools/gip-read-autowake"
    /usr/bin/python3 - "$AGENT_PATH" "$INSTALL_DIR/auto-wake.sh" "$LOG_PATH" "$LABEL" <<'PY'
import plistlib
import sys

path, script, log, label = sys.argv[1:]
with open(path, "wb") as output:
    plistlib.dump({
        "Label": label,
        "ProgramArguments": ["/bin/bash", script],
        "RunAtLoad": True,
        "StartInterval": 15,
        "StandardOutPath": log,
        "StandardErrorPath": log,
    }, output)
PY
    launchctl bootout "$DOMAIN" "$AGENT_PATH" >/dev/null 2>&1 || true
    launchctl bootstrap "$DOMAIN" "$AGENT_PATH"
    echo "Installed $LABEL (checks every 15 seconds while logged in)."
    echo "Log: $LOG_PATH"
    ;;
  status)
    launchctl print "$DOMAIN/$LABEL"
    ;;
  uninstall)
    launchctl bootout "$DOMAIN" "$AGENT_PATH" >/dev/null 2>&1 || true
    rm -f "$AGENT_PATH"
    rm -f "${INSTALL_DIR}/auto-wake.sh" "${INSTALL_DIR}/tools/gip-read-autowake"
    rmdir "${INSTALL_DIR}/tools" "$INSTALL_DIR" 2>/dev/null || true
    echo "Removed $LABEL."
    ;;
  *)
    echo "Usage: $0 install|status|uninstall" >&2
    exit 2
    ;;
esac
