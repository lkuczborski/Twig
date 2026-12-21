#!/usr/bin/env bash
# Re-runs a CI run that failed only because GitHub never assigned it a machine.
# Real build or test failures, and runs superseded by a newer push, are left alone.
set -euo pipefail
REPO="${1:?usage: retry_unstarted_ci.sh OWNER/REPO RUN_ID [--dry-run]}"
RUN_ID="${2:?missing run id}"
DRY_RUN="${3:-}"
MAX_ATTEMPTS=4

IFS=$'\t' read -r attempt workflow branch event < <(gh api "repos/$REPO/actions/runs/$RUN_ID" \
  --jq '[.run_attempt, .workflow_id, .head_branch, .event] | @tsv')
if (( attempt >= MAX_ATTEMPTS )); then
  echo "Run $RUN_ID already had $attempt attempts; not retrying."
  exit 0
fi

unstarted=0
while IFS=$'\t' read -r job conclusion; do
  [[ -n "$job" ]] || continue
  if gh api "repos/$REPO/check-runs/$job/annotations" --jq '.[].message' \
    | grep -F "The job was not acquired by Runner" >/dev/null; then
    unstarted=$((unstarted + 1))
  else
    echo "Job $job ended as $conclusion for another reason; not retrying."
    exit 0
  fi
done < <(gh api "repos/$REPO/actions/runs/$RUN_ID/jobs" \
  --jq '.jobs[] | select(.conclusion != "success" and .conclusion != "skipped") | [.id, .conclusion] | @tsv')
if (( unstarted == 0 )); then
  echo "Run $RUN_ID has no job that was left without a machine."
  exit 0
fi

# Re-running an old commit would cancel a newer run in the same concurrency group.
latest="$(gh api -X GET "repos/$REPO/actions/workflows/$workflow/runs" \
  -f branch="$branch" -f event="$event" -f per_page=1 --jq '.workflow_runs[0].id')"
if [[ "$latest" != "$RUN_ID" ]]; then
  echo "Run $RUN_ID was superseded by run $latest; not retrying."
  exit 0
fi

echo "Run $RUN_ID never got a machine (attempt $attempt of $MAX_ATTEMPTS); retrying."
[[ "$DRY_RUN" == --dry-run ]] || gh run rerun "$RUN_ID" --repo "$REPO" --failed
