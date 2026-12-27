#!/bin/bash
# The tests run from the .xctestrun file: when it is given the project, Xcode rules out the simulator on Intel Macs.
# Runs on GitHub's Mac, inside app/. Builds the tests, boots a simulator and saves logs and pictures as they come out,
# so that a hang does not take away what was already done. Usage: bash ../tools/ci_tests.sh prepare|build|boot|unit|tour|glance
# ONLY="testMap testDragging" limits the tour to those tests.
set -o pipefail
F=/tmp/vicelink-shots; mkdir -p "$F"
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }   # macOS has no "timeout"
run() { t=$1; n=$2; shift 2; o=(); for x in "$@"; do o+=("-only-testing:$x"); done; limit "$t" xcodebuild test-without-building -xctestrun "$(ls build/Build/Products/*.xctestrun | head -1)" "${o[@]}" -destination "platform=iOS Simulator,id=$(cat /tmp/sim)" -destination-timeout 180 -parallel-testing-enabled NO -resultBundlePath "$n.xcresult" 2>&1 | tee "$n.log" | grep -E "error:|✘|QUERY|PLAN |Test run|Test Case.*(passed|failed)|TEST"; grep -qE "TEST (EXECUTE )?SUCCEEDED" "$n.log"; }
case $1 in
prepare)
  # Fetches the map, which is not in the repository because it weighs 130 MB, and generates the Xcode project.
  mkdir -p Resources/tiles
  for t in night day; do curl -sSfL --retry 3 -o Resources/tiles/leonida-$t.pmtiles https://github.com/fbritoferreira/gta6/releases/download/tiles/leonida-$t.pmtiles & done
  curl -sSfL --retry 3 -o /tmp/xg.zip https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip
  wait
  for t in night day; do head -c 7 Resources/tiles/leonida-$t.pmtiles | grep -q PMTiles || { echo "The map did not download ($t)"; exit 1; }; done
  echo "85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b  /tmp/xg.zip" | shasum -a 256 -c - && unzip -q /tmp/xg.zip -d /tmp && /tmp/xcodegen/bin/xcodegen generate || exit 1
  # The network on these Macs fails at times: the map library is requested up to three times.
  for i in 1 2 3; do limit 200 xcodebuild -resolvePackageDependencies -project ViceLink.xcodeproj -scheme All -derivedDataPath build > /tmp/packages.log 2>&1 && break; tail -3 /tmp/packages.log; sleep 20; done;;
build)
  # The first list of simulators can take many minutes: it is requested now and collected later.
  (limit 900 xcrun simctl list devices available -j > /tmp/sim.json 2>/tmp/sim.err; echo "simulator list: $? $(date +%T)") &
  limit 840 xcodebuild build-for-testing -project ViceLink.xcodeproj -scheme All -destination 'generic/platform=iOS Simulator' -derivedDataPath build ARCHS="$(uname -m)" CODE_SIGNING_ALLOWED=NO 2>&1 | tee build-tests.log | grep -E "error:|BUILD"
  grep -q "BUILD SUCCEEDED" build-tests.log || exit 1
  wait; ls -la /tmp/sim.json; cat /tmp/sim.err;;
boot)
  python3 - > /tmp/sim <<'P' || exit 1
import json
d=json.load(open('/tmp/sim.json'))['devices']
c=[(k,x) for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone 1')]
c.sort(key=lambda t:(t[0],t[1]['name'] in('iPhone 17 Pro','iPhone 18 Pro'),t[1]['name']))
print(c[-1][1]['udid'])
P
  ID=$(cat /tmp/sim); limit 60 xcrun simctl list devices | grep "$ID"
  sudo mdutil -a -i off > /dev/null 2>&1
  limit 200 xcrun simctl boot "$ID"
  for i in $(seq 60); do limit 20 xcrun simctl spawn "$ID" launchctl list > /dev/null 2>&1 && break; sleep 2; done
  # Fresh out of the box, iOS downloads Siri, indexes and draws widgets: on these Macs that is enough to choke it. The app uses none of it.
  switch_off() { xcrun simctl spawn "$1" launchctl bootout "system/com.apple.$2" > /dev/null 2>&1; xcrun simctl spawn "$1" launchctl disable "system/com.apple.$2" > /dev/null 2>&1; xcrun simctl spawn "$1" launchctl disable "user/foreground/com.apple.$2" > /dev/null 2>&1; }; export -f switch_off
  echo apsd chronod amsengagementd icloudmailagent intelligenceflowd intelligenceplatformd mediaanalysisd photoanalysisd spotlightknowledged spotlightknowledged.updater suggestd textunderstandingd siriactionsd siriinferenced assistantd corespeechd mobileassetd knowledgeconstructiond modelcatalogd generativeexperiencesd healthd newsd searchd weatherd triald parsecd spotlight.IndexAgent | tr ' ' '\n' | limit 150 xargs -P 5 -I{} bash -c "switch_off $ID {}"; echo "services off $(date +%T)"
  limit 420 xcrun simctl bootstatus "$ID" -b | tail -3 || exit 1
  # Until the load drops, Xcode does not find the simulator.
  for i in $(seq 24); do L=$(sysctl -n vm.loadavg | awk '{print int($2)}'); printf '%s ' "$L"; [ "$L" -lt 14 ] && break; sleep 15; done; echo; ps -Aro pcpu,comm | head -8
  limit 60 xcrun simctl ui "$(cat /tmp/sim)" appearance dark
  limit 60 xcrun simctl status_bar "$(cat /tmp/sim)" override --time "21:41" --batteryState charged --batteryLevel 100; uptime;;
glance)
  # Opens every screen and takes its picture without going through Xcode.
  ID=$(cat /tmp/sim); limit 200 xcrun simctl install "$ID" build/Build/Products/Debug-iphonesimulator/ViceLink.app || exit 1
  shoot() { n=$1; e=$2; shift 2; limit 60 xcrun simctl launch --terminate-running-process "$ID" com.vicelink.app -clean "$@" > /dev/null; sleep "$e"; limit 60 xcrun simctl io "$ID" screenshot "$F/v-$n.png" 2>&1 | grep -i error; }
  shoot 0-welcome 25; for p in today map goals completion mysteries search plan; do shoot "1-$p" 16 -skipWelcome -open "$p"; done
  shoot 2-map-place 18 -skipWelcome -open map -place cocaine-flamingo-001; shoot 2-map-3d 20 -skipWelcome -open map -place landmark-030 -3d; shoot 2-trophy 12 -skipWelcome -open trophy; shoot 2-secret 16 -skipWelcome -open secret; shoot 2-companion 14 -skipWelcome -open companion
  ls "$F"; limit 60 xcrun simctl spawn "$ID" log show --last 6m --style compact --predicate 'process == "ViceLink" AND messageType >= 16' 2>/dev/null | tail -40 > glance.log; ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i vicelink; cp ~/Library/Logs/DiagnosticReports/ViceLink* . 2>/dev/null; true;;
unit) run 360 unit Tests;;
tour) a=(); for x in $ONLY; do a+=("UITests/AppTour/$x"); done; [ ${#a[@]} -eq 0 ] && a=(UITests); run 840 tour "${a[@]}"; R=$?; sleep 3; cp ~/Library/Logs/DiagnosticReports/ViceLink* . 2>/dev/null; ls "$F"; exit $R;;
esac
