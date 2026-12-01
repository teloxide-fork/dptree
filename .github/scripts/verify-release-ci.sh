#!/usr/bin/env bash
set -euo pipefail

if [[ "$(git rev-parse HEAD)" != "$GITHUB_SHA" ]]; then
  echo 'The checked-out master HEAD does not match the release request.' >&2
  exit 1
fi

run_id="$(gh api --paginate --slurp \
  "repos/$GITHUB_REPOSITORY/actions/workflows/rust.yml/runs?head_sha=$GITHUB_SHA&branch=master&event=push&per_page=100" |
  jq -er --arg sha "$GITHUB_SHA" '
    [.[].workflow_runs[] | select(.head_sha == $sha)]
    | max_by(.id)
    | select(.status == "completed" and .conclusion == "success")
    | .id
  ')" || {
  echo "No successful Rust CI run found for $GITHUB_SHA." >&2
  exit 1
}

gh api --paginate --slurp \
  "repos/$GITHUB_REPOSITORY/actions/runs/$run_id/jobs?filter=latest&per_page=100" |
  jq -e --arg sha "$GITHUB_SHA" '
    [.[].jobs[]] as $jobs
    | all(["build", "wasm"][];
        . as $name | any($jobs[];
          .name == $name and .head_sha == $sha and
          .status == "completed" and .conclusion == "success"))
  ' >/dev/null || {
  echo "Both Rust CI jobs (build and wasm) must succeed for $GITHUB_SHA." >&2
  exit 1
}
