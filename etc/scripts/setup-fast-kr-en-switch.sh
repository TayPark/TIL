#!/usr/bin/env bash
set -euo pipefail

DRY_RUN=0
UNINSTALL=0
INSTALL_KARABINER=0

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --uninstall) UNINSTALL=1 ;;
    --install-karabiner) INSTALL_KARABINER=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: setup-fast-kr-en-switch.sh [OPTIONS]

Configure macOS + Karabiner-Elements for <100ms Korean/English switching with Caps Lock.

Options:
  --dry-run            Show planned changes without modifying system settings
  --install-karabiner  Install Karabiner-Elements via Homebrew if missing
  --uninstall          Remove LaunchAgent and restore default indicator setting
  -h, --help           Show this help message
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Error: This script supports macOS only." >&2
  exit 1
fi

UID_NUM="$(id -u)"
BACKUP_DIR="$HOME/.config/fast-kr-en-switch"
KARABINER_DIR="$HOME/.config/karabiner"
KARABINER_JSON="$KARABINER_DIR/karabiner.json"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"
PLIST_LABEL="com.user.capslockdelay"
PLIST_PATH="$LAUNCH_AGENTS_DIR/${PLIST_LABEL}.plist"
ACTIVATE_SETTINGS="/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

run() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] $*"
  else
    "$@"
  fi
}

if [[ "$UNINSTALL" -eq 1 ]]; then
  echo "==> Uninstalling fast Korean/English switch overrides..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] launchctl bootout gui/${UID_NUM}/${PLIST_LABEL}"
    echo "[dry-run] rm -f ${PLIST_PATH}"
    echo "[dry-run] defaults delete kCFPreferencesAnyApplication TSMLanguageIndicatorEnabled"
  else
    launchctl bootout "gui/${UID_NUM}/${PLIST_LABEL}" 2>/dev/null || true
    rm -f "$PLIST_PATH"
    defaults delete kCFPreferencesAnyApplication TSMLanguageIndicatorEnabled 2>/dev/null || true
  fi
  echo "Done. To restore previous symbolic hotkeys, import a backup plist from: $BACKUP_DIR"
  exit 0
fi

echo "==> 1/4 Checking Karabiner-Elements and configuring caps_lock -> f19"
if [[ ! -d "/Applications/Karabiner-Elements.app" ]]; then
  if [[ "$INSTALL_KARABINER" -eq 1 ]] && command -v brew >/dev/null 2>&1; then
    run brew install --cask karabiner-elements
  else
    echo "Notice: Karabiner-Elements.app is not installed yet."
    echo "        Install it with: brew install --cask karabiner-elements"
    echo "        (Continuing to write karabiner.json and macOS settings.)"
  fi
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[dry-run] Ensure caps_lock -> f19 simple_modification in $KARABINER_JSON"
else
  mkdir -p "$BACKUP_DIR" "$KARABINER_DIR"
  if [[ -f "$KARABINER_JSON" ]]; then
    cp "$KARABINER_JSON" "$BACKUP_DIR/karabiner.backup.${TIMESTAMP}.json"
  fi
  python3 - "$KARABINER_JSON" <<'PY'
import json
import os
import sys

path = sys.argv[1]
mapping = {
    "from": {"key_code": "caps_lock"},
    "to": [{"key_code": "f19"}],
}

if os.path.exists(path):
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
else:
    data = {
        "global": {"show_in_menu_bar": False},
        "profiles": [
            {
                "name": "Default profile",
                "selected": True,
                "simple_modifications": [],
                "virtual_hid_keyboard": {"keyboard_type_v2": "ansi"},
            }
        ],
    }

profiles = data.setdefault("profiles", [])
if not profiles:
    profiles.append({
        "name": "Default profile",
        "selected": True,
        "simple_modifications": [],
        "virtual_hid_keyboard": {"keyboard_type_v2": "ansi"},
    })

target = next((p for p in profiles if p.get("selected")), profiles[0])
simple = target.setdefault("simple_modifications", [])

updated = False
for item in simple:
    if item.get("from") == {"key_code": "caps_lock"}:
        item["to"] = [{"key_code": "f19"}]
        updated = True
        break
if not updated:
    simple.append(mapping)

with open(path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=4, ensure_ascii=False)
    f.write("\n")
PY
fi

echo "==> 2/4 Switching macOS Input Source shortcut: 60 (OFF) -> 61 (F19 ON)"
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[dry-run] Backup com.apple.symbolichotkeys to $BACKUP_DIR/symbolichotkeys.backup.${TIMESTAMP}.plist"
  echo "[dry-run] Disable hotkey 60, bind hotkey 61 to F19 ([65535, 80, 8388608]), and run activateSettings -u"
else
  HOTKEY_BACKUP="$BACKUP_DIR/symbolichotkeys.backup.${TIMESTAMP}.plist"
  HOTKEY_NEW="$BACKUP_DIR/symbolichotkeys.new.${TIMESTAMP}.plist"
  defaults export com.apple.symbolichotkeys "$HOTKEY_BACKUP"
  python3 - "$HOTKEY_BACKUP" "$HOTKEY_NEW" <<'PY'
import plistlib
import sys

src, dst = sys.argv[1], sys.argv[2]
with open(src, "rb") as f:
    data = plistlib.load(f)

hotkeys = data.setdefault("AppleSymbolicHotKeys", {})
hotkeys["60"] = {
    "enabled": False,
    "value": {"parameters": [32, 49, 262144], "type": "standard"},
}
hotkeys["61"] = {
    "enabled": True,
    "value": {"parameters": [65535, 80, 8388608], "type": "standard"},
}

with open(dst, "wb") as f:
    plistlib.dump(data, f, fmt=plistlib.FMT_BINARY)
PY
  defaults import com.apple.symbolichotkeys "$HOTKEY_NEW"
  rm -f "$HOTKEY_NEW"
  if [[ -x "$ACTIVATE_SETTINGS" ]]; then
    "$ACTIVATE_SETTINGS" -u
  fi
fi

echo "==> 3/4 Removing Caps Lock HID delay (CapsLockDelayOverride=0) and registering LaunchAgent"
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[dry-run] hidutil property --set '{\"CapsLockDelayOverride\":0}'"
  echo "[dry-run] Write $PLIST_PATH and bootstrap into gui/${UID_NUM}"
else
  hidutil property --set '{"CapsLockDelayOverride":0}' >/dev/null
  mkdir -p "$LAUNCH_AGENTS_DIR"
  cat >"$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${PLIST_LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/hidutil</string>
        <string>property</string>
        <string>--set</string>
        <string>{"CapsLockDelayOverride":0}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
EOF
  plutil -lint "$PLIST_PATH" >/dev/null
  launchctl bootout "gui/${UID_NUM}/${PLIST_LABEL}" 2>/dev/null || true
  launchctl bootstrap "gui/${UID_NUM}" "$PLIST_PATH"
fi

echo "==> 4/4 Disabling floating inline language indicator (TSMLanguageIndicatorEnabled=false)"
run defaults write kCFPreferencesAnyApplication TSMLanguageIndicatorEnabled -bool false

echo ""
echo "Setup complete."
if [[ "$DRY_RUN" -eq 0 ]]; then
  echo "Verification:"
  python3 - <<'PY'
import plistlib
import subprocess

raw = subprocess.check_output(["defaults", "export", "com.apple.symbolichotkeys", "-"])
data = plistlib.loads(raw).get("AppleSymbolicHotKeys", {})
print("  Hotkey 60 (previous):", data.get("60"))
print("  Hotkey 61 (next/F19):", data.get("61"))
PY
  echo "  TSMLanguageIndicatorEnabled: $(defaults read kCFPreferencesAnyApplication TSMLanguageIndicatorEnabled 2>/dev/null || echo unset)"
  echo "  CapsLockDelayOverride=0 devices: $(hidutil property --get CapsLockDelayOverride | awk 'NR>1 && $3==0 {c++} END {print c+0}')"
  echo "  Backups saved in: $BACKUP_DIR"
  echo ""
  echo "Next steps on a fresh Mac:"
  echo "  1. Open Karabiner-Elements and grant Input Monitoring / Driver permissions."
  echo "  2. Keep only 2 input sources (e.g. ABC + 2-Set Korean) and turn OFF 'Use Caps Lock to switch to and from ABC'."
  echo "  3. Log out and back in (or reboot) to fully apply TSMLanguageIndicatorEnabled=false."
fi
