#!/usr/bin/env bash
# Keeps one open "outage" issue per incident: opens it on failure, comments when the failing set changes,
# closes it on recovery. GitHub emails the repo owner for each of those.
# Usage: alert.sh <report file> <exit code of the checks>
set -euo pipefail

REPORT="$1"; STATUS="$2"
LABEL="outage"
failing="$(grep '^FAIL' "$REPORT" | sed -E 's/^FAIL +//; s/ \(.*//' | paste -sd ',' - || true)"
now="$(date -u '+%Y-%m-%d %H:%M UTC')"
run_url="${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"

gh label create "$LABEL" --color B60205 --description "Opened by the uptime check" >/dev/null 2>&1 || true
open_issue="$(gh issue list --label "$LABEL" --state open --limit 1 --json number --jq '.[0].number // empty')"

body() { # heading
  printf '%s at %s\n\n```\n%s\n```\n\n[Run](%s)\n\n<!-- failing: %s -->\n' "$1" "$now" "$(cat "$REPORT")" "$run_url" "$failing"
}

if [ "$STATUS" != 0 ]; then
  if [ -z "$open_issue" ]; then
    gh issue create --label "$LABEL" --title "Down: $failing" --body "$(body 'Checks failing')"
    exit 0
  fi
  last_marker="$(gh issue view "$open_issue" --json body,comments \
    --jq '([.body] + [.comments[].body]) | map(select(test("<!-- failing:"))) | last' | sed -nE 's/.*<!-- failing: (.*) -->.*/\1/p')"
  if [ "$last_marker" != "$failing" ]; then
    gh issue comment "$open_issue" --body "$(body 'Failing checks changed')"
    gh issue edit "$open_issue" --title "Down: $failing"
  fi
elif [ -n "$open_issue" ]; then
  gh issue comment "$open_issue" --body "$(body 'Recovered')"
  gh issue close "$open_issue"
fi
