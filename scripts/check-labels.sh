#!/usr/bin/env bash
# Copyright 2024 Stellar-K8s Contributors
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
# scripts/check-labels.sh — compare the live GitHub label catalog with the
# committed expectation in .github/labels.txt.
#
# Reports labels that are MISSING from the repository and labels that are
# UNEXPECTED (present live but not listed). It is read-only: it never creates,
# renames or deletes a label.
#
# Usage:
#   scripts/check-labels.sh                         # live check of OtowoOrg/Stellar-K8s
#   scripts/check-labels.sh --repo OWNER/NAME       # live check of another repository
#   scripts/check-labels.sh --live FILE             # offline: compare FILE (one name per line)
#   scripts/check-labels.sh --expected FILE         # use a different expectation file
#
# Live mode needs an authenticated `gh` CLI (read access is enough).
# Exit codes: 0 catalog matches, 1 missing or unexpected labels found,
#             2 usage error or the live catalog could not be read.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

REPO="${REPO:-OtowoOrg/Stellar-K8s}"
EXPECTED="${REPO_ROOT}/.github/labels.txt"
LIVE_FILE=""

usage() {
  awk '/^# Usage:/ {p=1} p && /^[^#]/ {exit} p {sub(/^# ?/, ""); print}' "${BASH_SOURCE[0]}"
}

die_usage() { echo "error: $*" >&2; echo "Run with --help for usage." >&2; exit 2; }

while (( $# > 0 )); do
  case "$1" in
    --repo)     [[ $# -ge 2 ]] || die_usage "--repo needs a value"; REPO="$2"; shift 2 ;;
    --expected) [[ $# -ge 2 ]] || die_usage "--expected needs a value"; EXPECTED="$2"; shift 2 ;;
    --live)     [[ $# -ge 2 ]] || die_usage "--live needs a value"; LIVE_FILE="$2"; shift 2 ;;
    -h|--help)  usage; exit 0 ;;
    *)          die_usage "unknown argument: $1" ;;
  esac
done

[[ -f "${EXPECTED}" ]] || { echo "error: expectation file not found: ${EXPECTED}" >&2; exit 2; }

# normalize FILE: drop comments and blank lines, trim CR, sort unique (C locale
# so the comparison is byte-exact and independent of the host locale).
normalize() {
  sed -e 's/\r$//' -e '/^[[:space:]]*#/d' -e '/^[[:space:]]*$/d' "$1" | LC_ALL=C sort -u
}

tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT

expected_sorted="${tmp_dir}/expected.txt"
live_sorted="${tmp_dir}/live.txt"
normalize "${EXPECTED}" > "${expected_sorted}"

if [[ -n "${LIVE_FILE}" ]]; then
  [[ -f "${LIVE_FILE}" ]] || { echo "error: live file not found: ${LIVE_FILE}" >&2; exit 2; }
  normalize "${LIVE_FILE}" > "${live_sorted}"
  echo "Comparing ${LIVE_FILE} with ${EXPECTED}"
else
  command -v gh >/dev/null 2>&1 || { echo "error: gh CLI not found; install https://cli.github.com/" >&2; exit 2; }
  # Read-only call. Names are written one per line; the JSON is parsed by gh's own --jq.
  if ! gh label list --repo "${REPO}" --limit 1000 --json name --jq '.[].name' > "${tmp_dir}/raw.txt"; then
    echo "error: could not read labels for ${REPO} (check gh authentication)" >&2
    exit 2
  fi
  normalize "${tmp_dir}/raw.txt" > "${live_sorted}"
  echo "Comparing live labels of ${REPO} with ${EXPECTED}"
fi

missing="$(LC_ALL=C comm -23 "${expected_sorted}" "${live_sorted}")"
unexpected="$(LC_ALL=C comm -13 "${expected_sorted}" "${live_sorted}")"

echo "Expected: $(wc -l < "${expected_sorted}" | tr -d ' ')  Live: $(wc -l < "${live_sorted}" | tr -d ' ')"

status=0
if [[ -n "${missing}" ]]; then
  echo "MISSING (expected but not in the repository):"
  sed 's/^/  - /' <<< "${missing}"
  status=1
fi
if [[ -n "${unexpected}" ]]; then
  echo "UNEXPECTED (in the repository but not in ${EXPECTED#"${REPO_ROOT}/"}):"
  sed 's/^/  + /' <<< "${unexpected}"
  status=1
fi

if (( status == 0 )); then
  echo "Label catalog matches the expectation."
else
  echo "Label catalog differs. Nothing was changed; review with maintainers (docs/development/issue-label-review.md)."
fi
exit "${status}"
