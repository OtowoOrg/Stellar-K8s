#!/usr/bin/env bash
# scripts/tests/docker-cache-purge-test.sh — offline tests for scripts/docker-cache-purge.sh.
#
# A stub `docker` records every call instead of touching a daemon, so these
# tests never prune anything. Run: bash scripts/tests/docker-cache-purge-test.sh

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${TEST_DIR}/../docker-cache-purge.sh"

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
mkdir -p "${tmp}/bin"
LOG="${tmp}/docker.log"
cat > "${tmp}/bin/docker" <<STUB
#!/usr/bin/env bash
echo "\$*" >> "${LOG}"
if [[ "\$1 \$2" == "buildx du" ]]; then echo "Reclaimable: 0B"; fi
exit 0
STUB
chmod +x "${tmp}/bin/docker"

pass=0; fail=0
# run_script <env assignments...> : runs the script with the stub, sets rc and out
run_script() {
  : > "${LOG}"
  set +e
  out="$(env -i PATH="${tmp}/bin:/usr/bin:/bin" HOME="${tmp}" "$@" bash "${SCRIPT}" 2>&1)"
  rc=$?
  set -e
}
ok()   { pass=$((pass + 1)); echo "ok   - $1"; }
bad()  { fail=$((fail + 1)); echo "FAIL - $1"; echo "$out" | sed 's/^/       /'; }
check() {  # check <name> <bool-expression-result: 0|1>
  if [[ "$2" == 0 ]]; then ok "$1"; else bad "$1"; fi
}
logged() { grep -q -- "$1" "${LOG}"; }
never_pruned() { ! grep -q 'prune' "${LOG}"; }

run_script
check "default run is a dry run with exit 0" "$([[ $rc -eq 0 && "$out" == *"DRY RUN"* ]] && echo 0 || echo 1)"
check "default run never calls prune" "$(never_pruned && echo 0 || echo 1)"
check "default run lists dangling images filtered by label" "$(logged 'image ls --filter dangling=true --filter label=org.opencontainers' && echo 0 || echo 1)"

run_script DRY_RUN=1 CONFIRM=yes
check "CONFIRM=yes alone does not prune in dry-run mode" "$(never_pruned && echo 0 || echo 1)"

run_script DRY_RUN=0
check "DRY_RUN=0 without CONFIRM is refused with exit 2" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"
check "refused run never calls prune" "$(never_pruned && echo 0 || echo 1)"

run_script DRY_RUN=0 CONFIRM=PURGE
check "CONFIRM must be exactly yes" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"

run_script DRY_RUN=0 CONFIRM=yes SCOPE=images
check "images prune uses the label filter" "$(logged 'image prune --force --filter label=org.opencontainers' && echo 0 || echo 1)"
check "images scope does not touch buildx cache" "$(! logged 'buildx prune' && echo 0 || echo 1)"

run_script DRY_RUN=0 CONFIRM=yes SCOPE=cache BUILDER=stellar-ci UNTIL=168h
check "cache prune uses the named builder and age filter" "$(logged 'buildx prune --force --builder stellar-ci --filter until=168h' && echo 0 || echo 1)"
check "cache scope does not prune images" "$(! logged 'image prune' && echo 0 || echo 1)"

run_script SCOPE=cache
check "cache dry run prints the builder-wide warning" "$([[ "$out" == *"builder-wide"* ]] && echo 0 || echo 1)"
check "cache dry run never calls buildx prune" "$(! logged 'buildx prune' && echo 0 || echo 1)"

run_script SCOPE=cache ALL_CACHE=1
check "ALL_CACHE=1 is reflected in the planned command" "$([[ "$out" == *"--force --all"* ]] && echo 0 || echo 1)"

run_script SCOPE=everything
check "unknown SCOPE exits 2" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"

run_script UNTIL='1 day'
check "malformed UNTIL exits 2" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"

run_script DRY_RUN=maybe
check "non-numeric DRY_RUN exits 2" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"

run_script DOCKER=/nonexistent/docker-bin
check "missing docker binary exits 1" "$([[ $rc -eq 1 ]] && echo 0 || echo 1)"

echo "---"
echo "passed: ${pass}  failed: ${fail}"
(( fail == 0 ))
