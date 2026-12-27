#!/bin/bash
# Runs the app's core on Linux (free and with no queue) and shows the result. Usage: bash tools/run_core_tests.sh
R=SunsetNya/vicelink; gh workflow run core.yml -R $R --ref "$(git branch --show-current)" >/dev/null; sleep 5; ID=$(gh run list -R $R --workflow core.yml --limit 1 --json databaseId --jq '.[0].databaseId')
timeout 220 gh run watch $ID -R $R --interval 6 >/dev/null 2>&1; gh run view $ID -R $R --log 2>/dev/null | cut -f3- | cut -c30- | grep -E "^(OK |FAIL |ALL GOOD|[0-9]+ FAILURES|no syntax errors)|error:|Fatal" | cut -c1-900
