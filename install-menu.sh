#!/bin/bash
set -eu
cd "$(dirname "$0")"
profile="${1:-}"
if [ -n "$profile" ]; then
    case "$profile" in /*) ;; *) profile="$PWD/$profile" ;; esac
    test -f "$profile"
fi
app="$HOME/Applications/Fluent Cursor.app"
label="local.fluent-cursor"
plist="$HOME/Library/LaunchAgents/$label.plist"
exe="$app/Contents/MacOS/fluent-cursor"
info="$app/Contents/Info.plist"
if [ -e "$app" ] && [ "$(plutil -extract CFBundleIdentifier raw "$info")" != "$label" ]; then
    echo "Another application uses $app" >&2
    exit 1
fi
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
ditto ".build/native/Fluent Cursor.app" "$app"
codesign --verify --strict "$app"
plutil -create xml1 "$plist"
plutil -insert Label -string "$label" "$plist"
plutil -insert ProgramArguments -json '[]' "$plist"
plutil -insert ProgramArguments.0 -string "$exe" "$plist"
if [ -n "$profile" ]; then
    plutil -insert ProgramArguments.1 -string menu "$plist"
    plutil -insert ProgramArguments.2 -string "$profile" "$plist"
fi
plutil -insert RunAtLoad -bool true "$plist"
plutil -insert LimitLoadToSessionType -string Aqua "$plist"
plutil -insert StandardErrorPath -string "$HOME/Library/Logs/FluentCursor.log" "$plist"
plutil -lint "$info" "$plist"
echo "Installed Fluent Cursor for the next login."
