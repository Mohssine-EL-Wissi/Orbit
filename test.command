#!/bin/zsh
# Runs the independent suites side by side. Each has its own settings, never the real ones.
set -eu
cd "${0:A:h}"
"$PWD/Build.noindex/Orbit.app/Contents/MacOS/Orbit" --test
suite() {
  local run=$(mktemp -d)
  cp *.swift "$run"
  sed -i '' "s/let defaults = UserDefaults.standard/let defaults = UserDefaults(suiteName:\"$2\")!/" "$run/Model.swift"
  grep -q 'let defaults = UserDefaults(suiteName:' "$run/Model.swift"
  sed -i '' '/^if CommandLine.arguments.contains/,$d' "$run/main.swift"
  cat "Tests/$1.swift" >>"$run/main.swift"
  cd "$run"
  swiftc *.swift -o test 2>&1 | { grep -E 'error' || true; }
  ./test > out.txt 2>&1 || { cat out.txt; echo "$1 FAILED"; return 1; }
  cat out.txt
}
export ORBIT_HOOK="$PWD/Build.noindex/Orbit.app/Contents/Helpers/orbit-hook"
export ORBIT_CHECKLIST_TOOL="$PWD/orbit-checklist"
jobs=()
for name in Layout Spotify Look Claude Home Pip Nyx Messages Camp Google Flip AI Hands Cinema Tray; do
  suite $name local.Orbit${${name/Layout/Smoke}}Test &
  jobs+=$!
done
result=0
for j in $jobs; do wait $j || result=1; done
exit $result
