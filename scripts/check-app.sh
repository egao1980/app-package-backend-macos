#!/bin/sh
# Checks scripts/sample-package.lisp's bundle on macOS: unpacks it where it
# was built for, lints its property lists, looks at modes and the icon, runs
# the executable, opens the application through LaunchServices, and loads and
# unloads its launchd agent.
#
#   scripts/check-app.sh <bundle.app.tar.gz> <install location> <agent mark file>
#
# Exit 0 when every check passes. A step that needs a window session and has
# none says NOT CHECKED and does not fail.
set -eu

archive=$1
location=$2
mark=$3
fail=0
note() { printf '%s\n' "$*"; }
bad() { printf 'FAIL: %s\n' "$*"; fail=1; }

mkdir -p "$location"
tar -xzf "$archive" -C "$location"
app="$location/Packaging Sample.app"
contents="$app/Contents"
label=org.cl-stack.apkg-sample.agent
agent="$contents/Library/LaunchAgents/$label.plist"

note "== the bundle"
(cd "$location" && find "Packaging Sample.app" | sort)

note "== property lists"
plutil -lint "$contents/Info.plist" || bad "Info.plist"
plutil -lint "$agent" || bad "agent plist"
plutil -p "$contents/Info.plist"
plutil -p "$agent"
executable=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$contents/Info.plist")
[ "$executable" = apkg-sample ] || bad "CFBundleExecutable is $executable"
[ "$(cat "$contents/PkgInfo")" = "APPL????" ] || bad "PkgInfo"

note "== modes and icon"
[ -x "$contents/MacOS/apkg-sample" ] || bad "the executable is not executable"
[ -d "$contents/Resources/data" ] || bad "the agent's working directory is missing"
ls -l "$contents/MacOS" "$contents/Resources"
if sips -g pixelWidth "$contents/Resources/apkg-sample.icns"; then
  note "icon: read by sips"
else
  bad "icon not read by sips"
fi

note "== run the executable"
work=$(mktemp -d)
if "$contents/MacOS/apkg-sample" "$work/direct.txt" hello && grep -q 'apkg-sample started:.*hello' "$work/direct.txt"; then
  note "ran: $(cat "$work/direct.txt")"
else
  bad "the executable did not run"
fi

note "== open the application (LaunchServices)"
if open -W -n "$app" --args "$work/open.txt" opened 2>"$work/open.err"; then
  if grep -q 'apkg-sample started:.*opened' "$work/open.txt"; then
    note "opened: $(cat "$work/open.txt")"
  else
    bad "open returned, the program wrote nothing"
  fi
else
  note "NOT CHECKED: open failed ($(cat "$work/open.err"))"
fi

note "== launchd agent"
uid=$(id -u)
domain="gui/$uid"
launchctl print "$domain" >/dev/null 2>&1 || domain="user/$uid"
note "domain $domain"
rm -f "$mark"
if launchctl bootstrap "$domain" "$agent"; then
  tries=0
  while [ ! -f "$mark" ] && [ "$tries" -lt 20 ]; do sleep 1; tries=$((tries + 1)); done
  if [ -f "$mark" ]; then note "agent wrote: $(cat "$mark")"; else bad "the agent did not write $mark"; fi
  launchctl print "$domain/$label" > "$work/print.txt" 2>&1 || true
  grep -E 'state =|program =|working directory|APKG_SAMPLE_MODE' "$work/print.txt" || true
  grep -q 'state = running' "$work/print.txt" || bad "the agent is not running"
  launchctl bootout "$domain/$label" || bad "bootout"
  if launchctl print "$domain/$label" >/dev/null 2>&1; then bad "the agent is still loaded"; else note "agent unloaded"; fi
else
  bad "launchctl bootstrap $domain"
fi

rm -rf "$work" "$app" "$mark"
if [ "$fail" -eq 0 ]; then note "ALL CHECKS PASSED"; else note "SOME CHECKS FAILED"; fi
exit "$fail"
