#!/usr/bin/env bash
# Wait for the push workflow belonging to an exact commit.
set -Eeuo pipefail
repository=Murlocki/labs
sha=${1:-$(git rev-parse HEAD)}
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || { echo 'Expected a full commit SHA.' >&2; exit 2; }
run_id=''
for attempt in $(seq 1 30); do
  run_id=$(gh api "repos/$repository/actions/workflows/lab7.yml/runs?head_sha=$sha&event=push" \
    --jq '.workflow_runs[0].id // empty')
  [[ -z "$run_id" ]] || break
  sleep 2
done
[[ -n "$run_id" ]] || { echo 'No push workflow found for this commit.' >&2; exit 1; }
printf 'Workflow: https://github.com/%s/actions/runs/%s\n' "$repository" "$run_id"
gh run watch "$run_id" --repo "$repository" --interval 5 --exit-status
