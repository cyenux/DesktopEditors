#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Euro-Office contributors
# SPDX-FileCopyrightText: Halo Business
# SPDX-License-Identifier: AGPL-3.0-only

# Usage: test-plan.sh <build.yml>. Runs the plan step and checks the single
# halo-office brand, then checks version parsing and ci-result gating.
set -euo pipefail
wf=$1; dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
yq '.jobs.plan.steps[0].run' "$wf" > "$dir/run.sh"
export BRANDS=$(yq '.jobs.plan.steps[0].env.BRANDS' "$wf")
fail=0
check() { # event head_ref expected
  out=$(GITHUB_EVENT_NAME=$1 HEAD_REF=$2 GITHUB_OUTPUT=$dir/out bash "$dir/run.sh" >/dev/null && sed -n 's/^brands=//p' "$dir/out" | jq -r 'map(.name) | join(",")')
  rm -f "$dir/out"
  if [[ "$out" == "$3" ]]; then echo "ok   $1 ${2:--} -> $out"; else echo "FAIL $1 ${2:--} -> $out, want $3"; fail=1; fi
}
check pull_request feat/x halo-office
check pull_request release/v9.3.9 halo-office
check push "" halo-office
check workflow_dispatch "" halo-office

# version: a tag version.sh rejects must fail the step, not leave empty versions
yq '.jobs.version.steps[] | select(.id == "meta") | .run' "$wf" > "$dir/version.sh"
version() { # is_tag ref_name expected
  script=$(sed "s/\${{ startsWith(github.ref, 'refs\/tags\/') }}/$1/" "$dir/version.sh")
  if ( cd "$(dirname "$wf")/../.." && GITHUB_REF_NAME=$2 GITHUB_RUN_NUMBER=7 GITHUB_SHA=0123456789 GITHUB_OUTPUT=$dir/out \
       bash -e -c "$script" >/dev/null 2>&1 ); then got=pass; else got=fail; fi
  [[ $got == pass ]] && ! grep -q '^update_version=.' "$dir/out" && got="pass without update_version"
  rm -f "$dir/out"
  if [[ "$got" == "$3" ]]; then echo "ok   version $2 -> $got"; else echo "FAIL version $2 -> $got, want $3"; fail=1; fi
}
version true v9.3.8 pass
version true v9.3.8-rc.1 pass
version true v9.3 fail
version true 9.3.8 fail
version false main pass

# ci-result: a skipped required check counts as passed, so the job itself must never skip.
cond=$(yq '.jobs.ci-result.if' "$wf")
if [[ "$cond" == "always()" ]]; then echo "ok   ci-result if: $cond"; else echo "FAIL ci-result if: $cond, want always()"; fail=1; fi
yq '.jobs.ci-result.steps[0].run' "$wf" > "$dir/result.sh"
result() { # results expected
  if RESULTS=$1 bash "$dir/result.sh" >/dev/null; then got=pass; else got=fail; fi
  if [[ "$got" == "$2" ]]; then echo "ok   ci-result [$1] -> $got"; else echo "FAIL ci-result [$1] -> $got, want $2"; fail=1; fi
}
result "success success success" pass
result "success failure success" fail
result "success cancelled success" fail
result "success skipped success" fail
exit $fail
