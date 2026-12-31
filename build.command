#!/bin/zsh
set -eu
cd "${0:A:h}"
# Spotlight skips folders with this ending, so the build never shows up as another Orbit.
app="$PWD/Build.noindex/Orbit.app"
identity="${ORBIT_SIGN_IDENTITY:--}"
# Avoid invalidating local privacy grants on no-op rebuilds.
fingerprint=$( { shasum -a 256 *.swift Helper/*.swift Info.plist Orbit.icns build.command; echo "$identity"; } | shasum -a 256 | cut -d' ' -f1 )
stamp="$app/Contents/Resources/BuildID"
if [[ -f "$stamp" && "$(cat "$stamp")" == "$fingerprint" ]] && codesign --verify --strict "$app"; then
  echo "Orbit is up to date. Keeping its signature."
  exit 0
fi
temp=$(mktemp -d)
swiftc -O -wmo -num-threads 8 -swift-version 5 -target arm64-apple-macosx15.0 *.swift -o "$temp/Orbit" &
main=$!
# The small program Claude Code runs. It links no app frameworks, so it starts in milliseconds.
swiftc -O -swift-version 5 -target arm64-apple-macosx15.0 Helper/orbit-hook.swift -o "$temp/orbit-hook"
wait $main
# Names only a debugger needs are more than half of the file.
strip -x "$temp/Orbit" "$temp/orbit-hook"
mkdir -p "$app/Contents/"{MacOS,Resources,Helpers}
cp Info.plist "$app/Contents/"
cp Orbit.icns "$app/Contents/Resources/"
mv "$temp/Orbit" "$app/Contents/MacOS/Orbit"
mv "$temp/orbit-hook" "$app/Contents/Helpers/orbit-hook"
rmdir "$temp"
echo "$fingerprint" > "$stamp"
codesign --force --sign "$identity" --identifier local.mohssine.Orbit.hook "$app/Contents/Helpers/orbit-hook"
codesign --force --sign "$identity" "$app"
codesign --verify --deep --strict "$app"
