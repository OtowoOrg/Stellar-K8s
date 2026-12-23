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
# scripts/argocd-sync.sh — sync one Argo CD application, wait for health, show status.
#
# Usage:
#   APP=<application> scripts/argocd-sync.sh
#   DRY_RUN=1 APP=<application> scripts/argocd-sync.sh   # print the commands only
#
# Steps (each printed before it runs):
#   1. argocd app sync <APP>
#   2. argocd app wait <APP> --sync --health --timeout <TIMEOUT>
#   3. argocd app get <APP>            (sync and health status)
#
# Connection settings come only from the environment; nothing is hard-coded and
# no credential is passed on the command line (the argocd CLI reads
# ARGOCD_AUTH_TOKEN and its own config itself):
#   ARGOCD_SERVER     passed as --server <value>
#   ARGOCD_GRPC_WEB   set to 1 to pass --grpc-web
#   TIMEOUT           seconds to wait for sync and health (default: 300)
#
# The app name is checked against the Application manifests in
# examples/argocd/v1 and a warning is printed if it is not found there. This is
# a warning only, because clusters may run applications that are not in this repo.
#
# Exit codes: 0 synced and healthy (or dry run printed), 1 argocd failed or is
#             missing, 2 usage error (APP missing or invalid).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
MANIFEST_DIR="${REPO_ROOT}/examples/argocd/v1"

APP="${APP:-}"
DRY_RUN="${DRY_RUN:-0}"
TIMEOUT="${TIMEOUT:-300}"
ARGOCD="${ARGOCD:-argocd}"

die_usage() { echo "error: $*" >&2; echo "usage: APP=<application> [DRY_RUN=1] [TIMEOUT=<seconds>] scripts/argocd-sync.sh" >&2; exit 2; }

[[ -n "${APP}" ]] || die_usage "APP is required (the Argo CD application name)"
[[ "${APP}" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die_usage "APP has unsupported characters: '${APP}'"
case "${DRY_RUN}" in
  0|1) ;;
  *) die_usage "DRY_RUN must be 0 or 1" ;;
esac
[[ "${TIMEOUT}" =~ ^[1-9][0-9]*$ ]] || die_usage "TIMEOUT must be a positive integer of seconds"

common=()
[[ -n "${ARGOCD_SERVER:-}" ]] && common+=(--server "${ARGOCD_SERVER}")
[[ "${ARGOCD_GRPC_WEB:-0}" == "1" ]] && common+=(--grpc-web)

sync_cmd=("${ARGOCD}" app sync "${APP}" "${common[@]}")
wait_cmd=("${ARGOCD}" app wait "${APP}" --sync --health --timeout "${TIMEOUT}" "${common[@]}")
status_cmd=("${ARGOCD}" app get "${APP}" "${common[@]}")

if grep -rqs --include='*.yaml' -E "^[[:space:]]*name:[[:space:]]*${APP}[[:space:]]*$" "${MANIFEST_DIR}" 2>/dev/null; then
  manifest_note="found in ${MANIFEST_DIR#"${REPO_ROOT}/"}"
else
  manifest_note="not found in examples/argocd/v1 (continuing)"
  echo "warning: application '${APP}' is ${manifest_note}" >&2
fi

echo "Argo CD sync: app=${APP} timeout=${TIMEOUT}s grpc-web=${ARGOCD_GRPC_WEB:-0} server=${ARGOCD_SERVER:-<CLI context>}"
echo "  manifest: ${manifest_note}"

if [[ "${DRY_RUN}" == "1" ]]; then
  echo "DRY RUN: nothing will be contacted. Commands that would run:"
  printf '  %s\n' "${sync_cmd[*]}" "${wait_cmd[*]}" "${status_cmd[*]}"
  exit 0
fi

command -v "${ARGOCD}" >/dev/null 2>&1 || {
  echo "error: argocd CLI not found in PATH (https://argo-cd.readthedocs.io/en/stable/cli_installation/)" >&2
  exit 1
}

echo "→ ${sync_cmd[*]}"
"${sync_cmd[@]}" || { echo "✗ sync request failed for ${APP}" >&2; exit 1; }

echo "→ ${wait_cmd[*]}"
"${wait_cmd[@]}" || { echo "✗ ${APP} did not reach Synced and Healthy within ${TIMEOUT}s" >&2; exit 1; }

echo "→ ${status_cmd[*]}"
"${status_cmd[@]}" || { echo "✗ could not read status of ${APP}" >&2; exit 1; }

echo "✓ ${APP} synced and healthy"
