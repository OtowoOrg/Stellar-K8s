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
# scripts/helm-lint-charts.sh — strict lint and default-values render of every chart.
#
# Finds each chart directory directly under charts/ (a directory containing
# Chart.yaml), then for each one:
#   1. helm lint <chart> --strict       (warnings fail)
#   2. helm template <chart>            (default values; template errors fail)
#
# Usage:
#   scripts/helm-lint-charts.sh                  # all charts under charts/
#   CHARTS_DIR=path scripts/helm-lint-charts.sh  # another root (used by tests)
#
# Environment:
#   CHARTS_DIR  root that holds the charts (default: <repo>/charts)
#   HELM        helm binary (default: helm)
#
# Exit codes: 0 every chart passed, 1 lint or render failed or helm missing,
#             2 no charts found.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
CHARTS_DIR="${CHARTS_DIR:-${REPO_ROOT}/charts}"
HELM="${HELM:-helm}"

command -v "${HELM}" >/dev/null 2>&1 || {
  echo "error: ${HELM} not found in PATH (CI installs Helm 3.14.0; see https://helm.sh/docs/intro/install/)" >&2
  exit 1
}

[[ -d "${CHARTS_DIR}" ]] || { echo "error: charts directory not found: ${CHARTS_DIR}" >&2; exit 2; }

mapfile -t charts < <(find "${CHARTS_DIR}" -mindepth 2 -maxdepth 2 -name Chart.yaml -printf '%h\n' | LC_ALL=C sort)
if (( ${#charts[@]} == 0 )); then
  echo "error: no charts (directories with Chart.yaml) found under ${CHARTS_DIR}" >&2
  exit 2
fi

render_dir="$(mktemp -d)"
trap 'rm -rf "${render_dir}"' EXIT

failures=0
for chart in "${charts[@]}"; do
  name="${chart#"${CHARTS_DIR}"/}"
  echo "→ ${name}: helm lint --strict"
  if ! "${HELM}" lint "${chart}" --strict; then
    echo "✗ ${name}: lint failed" >&2
    failures=$((failures + 1))
    continue
  fi

  echo "→ ${name}: helm template (default values)"
  if ! "${HELM}" template "lint-$(basename "${chart}")" "${chart}" > "${render_dir}/render.yaml"; then
    echo "✗ ${name}: template render failed with default values" >&2
    failures=$((failures + 1))
    continue
  fi
  if [[ ! -s "${render_dir}/render.yaml" ]]; then
    echo "✗ ${name}: template rendered no output" >&2
    failures=$((failures + 1))
    continue
  fi
  echo "✓ ${name}"
done

if (( failures > 0 )); then
  echo "✗ ${failures} of ${#charts[@]} chart(s) failed" >&2
  exit 1
fi
echo "✓ ${#charts[@]} chart(s) linted and rendered"
