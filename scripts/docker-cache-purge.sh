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
# scripts/docker-cache-purge.sh — project-scoped Docker prune with a dry-run default.
#
# Shows what would be pruned, and prunes only when explicitly asked to:
#
#   DRY_RUN=1 (default)                 print the plan; nothing is removed
#   DRY_RUN=0 CONFIRM=yes               prune the planned scope
#   DRY_RUN=0 without CONFIRM=yes       refused (exit 2)
#
# Scope (what Docker actually allows):
#   images  Dangling (untagged) images carrying LABEL. Docker's `image prune`
#           accepts a label filter, so only images built with this project's
#           label are candidates. Tagged images, containers and volumes are
#           never touched.
#   cache   BuildKit build cache of the selected builder (BUILDER, default:
#           the current builder). Docker has no project or label filter for
#           build-cache records, so this scope is builder-wide. Set BUILDER to
#           a dedicated builder to limit it. UNTIL=<age> (for example 168h)
#           keeps recently used records. ALL_CACHE=1 adds --all, which also
#           removes unused records that are not dangling.
#   all     images and cache (default)
#
# Usage:
#   scripts/docker-cache-purge.sh                       # dry run, scope all
#   DRY_RUN=0 CONFIRM=yes scripts/docker-cache-purge.sh # prune
#   SCOPE=images scripts/docker-cache-purge.sh
#
# Environment:
#   DRY_RUN     1 (default) or 0
#   CONFIRM     must be exactly "yes" to prune (with DRY_RUN=0)
#   SCOPE       images | cache | all   (default: all)
#   LABEL       image label filter     (default: org.opencontainers.image.source=https://github.com/stellar/stellar-k8s)
#   BUILDER     buildx builder name    (default: current builder)
#   UNTIL       cache age filter, e.g. 168h (default: none)
#   ALL_CACHE   1 to pass --all to buildx prune (default: 0)
#   DOCKER      docker binary          (default: docker)
#
# Exit codes: 0 plan printed or pruned, 1 runtime error (docker missing or failed),
#             2 bad usage or prune refused.

set -euo pipefail

DRY_RUN="${DRY_RUN:-1}"
CONFIRM="${CONFIRM:-}"
SCOPE="${SCOPE:-all}"
LABEL="${LABEL:-org.opencontainers.image.source=https://github.com/stellar/stellar-k8s}"
BUILDER="${BUILDER:-}"
UNTIL="${UNTIL:-}"
ALL_CACHE="${ALL_CACHE:-0}"
DOCKER="${DOCKER:-docker}"

die_usage() { echo "error: $*" >&2; exit 2; }

case "${DRY_RUN}" in
  0|1) ;;
  *) die_usage "DRY_RUN must be 0 or 1 (got '${DRY_RUN}')" ;;
esac
case "${SCOPE}" in
  images|cache|all) ;;
  *) die_usage "SCOPE must be images, cache or all (got '${SCOPE}')" ;;
esac
case "${ALL_CACHE}" in
  0|1) ;;
  *) die_usage "ALL_CACHE must be 0 or 1" ;;
esac
if [[ -n "${UNTIL}" && ! "${UNTIL}" =~ ^[0-9]+(ns|us|ms|s|m|h)$ ]]; then
  die_usage "UNTIL must look like 168h or 30m (got '${UNTIL}')"
fi
if [[ -n "${BUILDER}" && ! "${BUILDER}" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
  die_usage "BUILDER has unsupported characters"
fi

if [[ "${DRY_RUN}" == "0" && "${CONFIRM}" != "yes" ]]; then
  die_usage "refusing to prune: set CONFIRM=yes together with DRY_RUN=0"
fi

command -v "${DOCKER}" >/dev/null 2>&1 || { echo "error: ${DOCKER} not found in PATH" >&2; exit 1; }

builder_args=()
[[ -n "${BUILDER}" ]] && builder_args=(--builder "${BUILDER}")

prune_images=0; prune_cache=0
[[ "${SCOPE}" == "images" || "${SCOPE}" == "all" ]] && prune_images=1
[[ "${SCOPE}" == "cache" || "${SCOPE}" == "all" ]] && prune_cache=1

cache_cmd=("${DOCKER}" buildx prune --force "${builder_args[@]}")
(( ALL_CACHE == 1 )) && cache_cmd+=(--all)
[[ -n "${UNTIL}" ]] && cache_cmd+=(--filter "until=${UNTIL}")

image_cmd=("${DOCKER}" image prune --force --filter "label=${LABEL}")

echo "Docker project-scoped cache purge"
echo "  scope:   ${SCOPE}   label: ${LABEL}"
echo "  builder: ${BUILDER:-<current>}   until: ${UNTIL:-<any age>}"

if (( DRY_RUN == 1 )); then
  echo "  mode:    DRY RUN (nothing will be removed)"
else
  echo "  mode:    PRUNE (confirmed)"
fi
echo ""

if (( prune_images == 1 )); then
  echo "== Images: dangling images with the project label =="
  "${DOCKER}" image ls --filter "dangling=true" --filter "label=${LABEL}" \
    --format '  {{.ID}}  {{.Repository}}:{{.Tag}}  {{.Size}}  created {{.CreatedSince}}'
  if (( DRY_RUN == 1 )); then
    echo "  would run: ${image_cmd[*]}"
  else
    echo "  running: ${image_cmd[*]}"
    "${image_cmd[@]}"
  fi
  echo ""
fi

if (( prune_cache == 1 )); then
  echo "== Build cache: builder-wide (Docker has no project filter for cache records) =="
  "${DOCKER}" buildx du "${builder_args[@]}" || echo "  (could not read build cache usage)"
  if (( DRY_RUN == 1 )); then
    echo "  would run: ${cache_cmd[*]}"
  else
    echo "  running: ${cache_cmd[*]}"
    "${cache_cmd[@]}"
  fi
  echo ""
fi

if (( DRY_RUN == 1 )); then
  echo "Dry run complete. To prune: make docker-cache-purge DRY_RUN=0 CONFIRM=yes"
else
  echo "Prune complete."
fi
