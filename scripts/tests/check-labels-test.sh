#!/usr/bin/env bash
# scripts/tests/check-labels-test.sh — offline tests for scripts/check-labels.sh.
#
# Uses fixture files only; no GitHub access is needed. A stub `gh` that fails
# loudly is placed on PATH so any accidental live call is caught.
#
# Run: bash scripts/tests/check-labels-test.sh

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="${TEST_DIR}/../check-labels.sh"
FIX="${TEST_DIR}/fixtures/labels"

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
mkdir -p "${tmp}/bin"
printf '#!/usr/bin/env bash\necho "stub gh must not be called in offline tests" >&2\nexit 99\n' > "${tmp}/bin/gh"
chmod +x "${tmp}/bin/gh"

pass=0; fail=0
run_check() {  # run_check <expected> <live> -> sets rc and out
  set +e
  out="$(PATH="${tmp}/bin:${PATH}" bash "${CHECK}" --expected "$1" --live "$2" 2>&1)"
  rc=$?
  set -e
}
expect() {  # expect <name> <condition-result> <detail>
  if [[ "$2" == "ok" ]]; then
    pass=$((pass + 1)); echo "ok   - $1"
  else
    fail=$((fail + 1)); echo "FAIL - $1: $3"; echo "$out" | sed 's/^/       /'
  fi
}

run_check "${FIX}/expected.txt" "${FIX}/live-match.txt"
[[ $rc -eq 0 ]] && expect "matching catalog exits 0 (ignores comments, CRLF, blanks)" ok "" \
  || expect "matching catalog exits 0 (ignores comments, CRLF, blanks)" fail "rc=$rc"
[[ "$out" == *"matches the expectation"* ]] && expect "matching catalog reports success" ok "" \
  || expect "matching catalog reports success" fail "missing success line"

run_check "${FIX}/expected.txt" "${FIX}/live-missing.txt"
[[ $rc -eq 1 ]] && expect "missing label exits 1" ok "" || expect "missing label exits 1" fail "rc=$rc"
[[ "$out" == *"MISSING"*"Good First Issue"* ]] && expect "missing label is named" ok "" \
  || expect "missing label is named" fail "Good First Issue not listed as missing"
[[ "$out" != *"UNEXPECTED"* ]] && expect "missing-only case reports no unexpected labels" ok "" \
  || expect "missing-only case reports no unexpected labels" fail "unexpected section printed"

run_check "${FIX}/expected.txt" "${FIX}/live-extra.txt"
[[ $rc -eq 1 ]] && expect "unexpected label exits 1" ok "" || expect "unexpected label exits 1" fail "rc=$rc"
[[ "$out" == *"UNEXPECTED"*"triage"* ]] && expect "unexpected label is named" ok "" \
  || expect "unexpected label is named" fail "triage not listed as unexpected"

# Case sensitivity: 'Good First Issue' must not match 'good first issue'.
printf 'good first issue\n' > "${tmp}/live-case.txt"
run_check "${FIX}/expected.txt" "${tmp}/live-case.txt"
[[ $rc -eq 1 && "$out" == *"Good First Issue"* ]] && expect "comparison is case-sensitive" ok "" \
  || expect "comparison is case-sensitive" fail "rc=$rc"

# Usage and input errors exit 2.
set +e
PATH="${tmp}/bin:${PATH}" bash "${CHECK}" --bogus >/dev/null 2>&1; rc=$?
set -e
[[ $rc -eq 2 ]] && expect "unknown argument exits 2" ok "" || expect "unknown argument exits 2" fail "rc=$rc"

set +e
PATH="${tmp}/bin:${PATH}" bash "${CHECK}" --live "${tmp}/does-not-exist" >/dev/null 2>&1; rc=$?
set -e
[[ $rc -eq 2 ]] && expect "missing live file exits 2" ok "" || expect "missing live file exits 2" fail "rc=$rc"

# The committed expectation file must parse and contain no duplicates.
dups="$(sed -e '/^[[:space:]]*#/d' -e '/^[[:space:]]*$/d' "${TEST_DIR}/../../.github/labels.txt" | sort | uniq -d)"
[[ -z "$dups" ]] && expect "committed .github/labels.txt has no duplicates" ok "" \
  || expect "committed .github/labels.txt has no duplicates" fail "duplicates: $dups"

# The script must never call a write subcommand.
if grep -Eq 'label (create|edit|delete)' "${CHECK}"; then
  expect "script contains no label write commands" fail "found a label write command"
else
  expect "script contains no label write commands" ok ""
fi

echo "---"
echo "passed: ${pass}  failed: ${fail}"
(( fail == 0 ))
