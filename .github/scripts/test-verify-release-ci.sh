#!/usr/bin/env bash
set -euo pipefail

export GITHUB_SHA=release-sha GITHUB_REPOSITORY=local/fixture

git() {
  [[ "$*" == 'rev-parse HEAD' ]] || return 1
  printf '%s\n' "$fixture_head"
}

gh() {
  [[ "$#" == 4 && "$1 $2 $3" == 'api --paginate --slurp' ]] || return 1
  case "$4" in
    "repos/$GITHUB_REPOSITORY/actions/workflows/rust.yml/runs?head_sha=$GITHUB_SHA&branch=master&event=push&per_page=100")
      printf '%s\n' "$fixture_runs" ;;
    "repos/$GITHUB_REPOSITORY/actions/runs/7/jobs?filter=latest&per_page=100")
      printf '%s\n' "$fixture_jobs" ;;
    *) return 1 ;;
  esac
}

export -f git gh
export fixture_head="$GITHUB_SHA" fixture_runs fixture_jobs
fixture_runs='[{"workflow_runs":[{"id":7,"head_sha":"release-sha","status":"completed","conclusion":"success"}]}]'
fixture_jobs='[{"jobs":[
  {"name":"build","head_sha":"release-sha","status":"completed","conclusion":"success"},
  {"name":"wasm","head_sha":"release-sha","status":"completed","conclusion":"success"}
]}]'

gate="$(dirname "$0")/verify-release-ci.sh"
expect_rejection() {
  local case_name="$1"
  if bash "$gate" 2>/dev/null; then
    echo "Expected release gate to reject: $case_name" >&2
    exit 1
  fi
}

bash "$gate"
fixture_head=other-sha expect_rejection 'wrong checked-out HEAD'
fixture_runs="${fixture_runs/release-sha/other-sha}" expect_rejection 'stale run SHA'
fixture_runs="${fixture_runs/\"completed\"/\"in_progress\"}" expect_rejection 'pending run'
fixture_jobs="${fixture_jobs/\"wasm\"/\"unrelated\"}" expect_rejection 'missing wasm job'
fixture_jobs="${fixture_jobs/\"success\"/\"failure\"}" expect_rejection 'failed build job'
fixture_jobs="${fixture_jobs/\"release-sha\"/\"other-sha\"}" expect_rejection 'stale job SHA'
echo 'Release gate fixtures passed.'
