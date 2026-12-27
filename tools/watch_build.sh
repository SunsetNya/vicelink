#!/bin/bash
# Waits for the build of a commit and shows only what matters: the errors, or the files it produced.
# When GitHub finds no free Mac (it happens often), asks again.
# Usage: bash tools/watch_build.sh [sha] [attempts]
R=SunsetNya/vicelink; S=$(git rev-parse "${1:-HEAD}"); D=out/$(echo $S | cut -c1-7); mkdir -p "$D"
for i in $(seq 1 20); do ID=$(gh run list -R $R --workflow build.yml --commit $S --json databaseId --jq '.[0].databaseId'); [ -n "$ID" ] && break; sleep 3; done
[ -z "$ID" ] && echo "No run for $S" && exit 1
for n in $(seq 1 ${2:-8}); do
  gh run watch $ID -R $R --interval 15 --exit-status > /dev/null 2>&1
  gh run view $ID -R $R 2>/dev/null | grep -q "not acquired by Runner" || break
  echo "Attempt $n: GitHub had no free Mac ($(date +%H:%M))"; gh run rerun $ID -R $R --failed 2>&1 | head -2; sleep 10
done
gh run view $ID -R $R --json conclusion,jobs --jq '.conclusion, (.jobs[] | "\(.name): \(.conclusion) \(((.completedAt|fromdate) - (.startedAt|fromdate)) / 60 | floor) min")'
gh run download $ID -R $R -D "$D" 2>/dev/null
grep -hE "error:" "$D"/*/*.log 2>/dev/null | sed -E 's#^.*/app/##' | sort -u | cut -c1-300 | head -${MAX:-120}
grep -hE "QUERY|PLAN |✘|Expectation failed|Test run|XCTAssert" "$D"/*/*.log 2>/dev/null | sort -u | cut -c1-400 | head -60
ls -R "$D" | head -60
