#!/bin/bash
# Waits for the tests of the last commit, downloads logs and pictures to out/tests and shows the failures. Usage: bash tools/watch_tests.sh
R=SunsetNya/vicelink; S=$(git rev-parse HEAD); D=out/tests; rm -rf "$D"; mkdir -p "$D"
for i in $(seq 1 15); do ID=$(gh run list -R $R --workflow tests.yml --commit $S --json databaseId --jq '.[0].databaseId'); [ -n "$ID" ] && break; sleep 3; done
[ -z "$ID" ] && echo "No run for $S" && exit 1
gh run watch $ID -R $R --interval 15 --exit-status > /dev/null 2>&1
gh run view $ID -R $R --json conclusion,jobs --jq '.conclusion, (.jobs[] | "\(.name): \(.conclusion) \(((.completedAt|fromdate) - (.startedAt|fromdate)) / 60 | floor) min")'
gh run download $ID -R $R -D "$D" 2>/dev/null
L=$(find "$D" -name "*.log"); grep -hE "error:" $L 2>/dev/null | sed -E 's#^.*/app/##' | sort -u | cut -c1-320 | head -${MAX:-60}
grep -hE "Test run with|Test Case.*(passed|failed)|Expectation failed|recorded an issue" $L 2>/dev/null | sort -u | cut -c1-300
find "$D" -name "*.png" | sort
