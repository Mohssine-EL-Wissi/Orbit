#!/bin/zsh
# Installs the tested build. The version it replaces is kept as one archive, so it isn't found as an app.
# ORBIT_DEST and ORBIT_BACKUPS point elsewhere for a trial, which neither quits nor opens anything.
set -eu
cd "${0:A:h}"
dest="${ORBIT_DEST:-/Applications/Orbit.app}"
backups="${ORBIT_BACKUPS:-${PWD:h}/Orbit-backups}"
real=false; [[ "$dest" == /Applications/Orbit.app ]] && real=true
new="$PWD/Build.noindex/Orbit.app"
./build.command
running() { pgrep -f '^/Applications/Orbit.app/Contents/MacOS/Orbit$' >/dev/null; }
trash() { osascript -l JavaScript -e 'ObjC.import("Foundation"); function run(a) { for (const p of a) if (!$.NSFileManager.defaultManager.trashItemAtURLResultingItemURLError($.NSURL.fileURLWithPath(p), null, null)) throw new Error("not moved: " + p) }' "$@" >/dev/null; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$backups"
archive=""
if [[ -d "$dest" ]]; then
  archive="$backups/Orbit-$(date +%Y-%m-%d-%H%M%S).zip"
  ditto -c -k --sequesterRsrc --keepParent "$dest" "$archive"
  # Only an archive that gives back the same app counts.
  ditto -x -k "$archive" "$work/check"
  codesign --verify --deep --strict "$work/check/Orbit.app"
  diff -r "$dest" "$work/check/Orbit.app"
fi
if $real && running; then
  osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSRunningApplication.runningApplicationsWithBundleIdentifier("local.mohssine.Orbit").js.forEach(a => a.terminate)' >/dev/null
  for i in {1..40}; do running || break; sleep 0.25; done
  if running; then echo "Orbit didn't quit. Nothing was changed."; exit 1; fi
fi
[[ -d "$dest" ]] && mv "$dest" "$work/old.app"
back() {
  echo "Something failed. The version from before is back."
  rm -rf "$dest"
  if [[ -d "$work/old.app" ]]; then mv "$work/old.app" "$dest"; fi
  if $real; then open "$dest"; fi
  exit 1
}
ditto "$new" "$dest" || back
codesign --verify --deep --strict "$dest" || back
if $real; then
  open "$dest" || back
  sleep 5
  running || back
fi
for old in "$backups"/Orbit-*.zip(N); do [[ "$old" == "$archive" ]] || trash "$old"; done
rm -rf "$new"
# macOS remembers a build it has seen, so it is told to forget this one.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$new" >/dev/null 2>&1 || true
echo "Installed. ${archive:+The version before is in $archive}"
