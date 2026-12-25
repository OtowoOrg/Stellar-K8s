#!/usr/bin/env bash
# scripts/tests/argocd-sync-test.sh — offline tests for scripts/argocd-sync.sh.
#
# A stub `argocd` records its calls, so no Argo CD server or cluster is needed.
# Run: bash scripts/tests/argocd-sync-test.sh

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${TEST_DIR}/../argocd-sync.sh"

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
mkdir -p "${tmp}/bin"
LOG="${tmp}/argocd.log"
cat > "${tmp}/bin/argocd" <<STUB
#!/usr/bin/env bash
echo "\$*" >> "${LOG}"
if [[ "\${STUB_FAIL:-}" == "\$2" ]]; then echo "stub failure on \$2" >&2; exit 1; fi
exit 0
STUB
chmod +x "${tmp}/bin/argocd"

pass=0; fail=0
run() {  # run <env assignments...>
  : > "${LOG}"
  set +e
  out="$(env -i PATH="${tmp}/bin:/usr/bin:/bin" HOME="${tmp}" "$@" bash "${SCRIPT}" 2>&1)"
  rc=$?
  set -e
}
check() {  # check <name> <0|1>
  if [[ "$2" == 0 ]]; then pass=$((pass + 1)); echo "ok   - $1"
  else fail=$((fail + 1)); echo "FAIL - $1"; echo "$out" | sed 's/^/       /'; fi
}
calls() { wc -l < "${LOG}" | tr -d ' '; }

run ARGOCD="${tmp}/bin/argocd"
check "missing APP is refused with exit 2" "$([[ $rc -eq 2 && "$out" == *"APP is required"* ]] && echo 0 || echo 1)"
check "missing APP never calls argocd" "$([[ $(calls) -eq 0 ]] && echo 0 || echo 1)"

run APP='bad name;rm'
check "APP with shell characters is refused" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"

run APP=stellar-operator DRY_RUN=1 ARGOCD_SERVER=argo.example.test
check "dry run exits 0" "$([[ $rc -eq 0 ]] && echo 0 || echo 1)"
check "dry run prints sync, wait and get commands" "$([[ "$out" == *"argocd app sync stellar-operator --server argo.example.test"* && "$out" == *"argocd app wait stellar-operator --sync --health --timeout 300"* && "$out" == *"argocd app get stellar-operator"* ]] && echo 0 || echo 1)"
check "dry run never calls argocd" "$([[ $(calls) -eq 0 ]] && echo 0 || echo 1)"
check "dry run works without the argocd binary" "$(run APP=stellar-operator DRY_RUN=1 ARGOCD=/no/such/argocd; [[ $rc -eq 0 ]] && echo 0 || echo 1)"

run APP=stellar-operator DRY_RUN=1 ARGOCD_GRPC_WEB=1
check "ARGOCD_GRPC_WEB=1 adds --grpc-web" "$([[ "$out" == *"--grpc-web"* ]] && echo 0 || echo 1)"

run APP=stellar-operator DRY_RUN=1
check "no server flag when ARGOCD_SERVER is unset" "$([[ "$out" != *"--server"* ]] && echo 0 || echo 1)"
check "no credential flags are ever printed" "$([[ "$out" != *"auth-token"* && "$out" != *"password"* ]] && echo 0 || echo 1)"

run APP=no-such-app-in-repo DRY_RUN=1
check "unknown app is a warning, not a refusal" "$([[ $rc -eq 0 && "$out" == *"not found in examples/argocd/v1"* ]] && echo 0 || echo 1)"

run APP=stellar-operator DRY_RUN=maybe
check "non-numeric DRY_RUN exits 2" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"

run APP=stellar-operator TIMEOUT=0
check "zero TIMEOUT exits 2" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"

run APP=stellar-operator ARGOCD=/no/such/argocd
check "missing argocd binary exits 1" "$([[ $rc -eq 1 ]] && echo 0 || echo 1)"

run APP=stellar-operator ARGOCD="${tmp}/bin/argocd" ARGOCD_SERVER=argo.example.test TIMEOUT=45
check "real run calls sync, wait and get in order and exits 0" "$([[ $rc -eq 0 ]] && sed -n 1p "${LOG}" | grep -q '^app sync stellar-operator --server argo.example.test$' && sed -n 2p "${LOG}" | grep -q '^app wait stellar-operator --sync --health --timeout 45 --server argo.example.test$' && sed -n 3p "${LOG}" | grep -q '^app get stellar-operator --server argo.example.test$' && echo 0 || echo 1)"

run APP=stellar-operator ARGOCD="${tmp}/bin/argocd" STUB_FAIL=wait
check "health timeout or failed wait exits 1 and skips status" "$([[ $rc -eq 1 && "$out" == *"did not reach Synced and Healthy"* && $(calls) -eq 2 ]] && echo 0 || echo 1)"

echo "---"
echo "passed: ${pass}  failed: ${fail}"
(( fail == 0 ))
