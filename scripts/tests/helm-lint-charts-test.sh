#!/usr/bin/env bash
# scripts/tests/helm-lint-charts-test.sh — offline tests for scripts/helm-lint-charts.sh.
#
# A stub `helm` replaces the real binary, so no Helm install is needed.
# Run: bash scripts/tests/helm-lint-charts-test.sh

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${TEST_DIR}/../helm-lint-charts.sh"

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
mkdir -p "${tmp}/bin"
LOG="${tmp}/helm.log"

# Stub: logs each call; `template` prints output unless the chart dir name
# contains "broken", in which case it fails; `lint` fails for "lintfail".
cat > "${tmp}/bin/helm" <<STUB
#!/usr/bin/env bash
echo "\$*" >> "${LOG}"
case "\$1" in
  lint)
    [[ "\$2" == *lintfail* ]] && { echo "[ERROR] lint failed" >&2; exit 1; }
    echo "1 chart(s) linted, 0 chart(s) failed" ;;
  template)
    [[ "\$3" == *broken* ]] && { echo "Error: template failed" >&2; exit 1; }
    echo "kind: Stub" ;;
  *) exit 0 ;;
esac
STUB
chmod +x "${tmp}/bin/helm"

pass=0; fail=0
run() {  # run <charts-dir>
  : > "${LOG}"
  set +e
  out="$(CHARTS_DIR="$1" HELM="${tmp}/bin/helm" bash "${SCRIPT}" 2>&1)"
  rc=$?
  set -e
}
check() {  # check <name> <0|1>
  if [[ "$2" == 0 ]]; then pass=$((pass + 1)); echo "ok   - $1"
  else fail=$((fail + 1)); echo "FAIL - $1"; echo "$out" | sed 's/^/       /'; fi
}

# Two charts plus a nested directory that must NOT be treated as a chart.
root="${tmp}/charts-ok"
mkdir -p "${root}/alpha" "${root}/beta" "${root}/alpha/templates/nested"
echo "apiVersion: v2" > "${root}/alpha/Chart.yaml"
echo "apiVersion: v2" > "${root}/beta/Chart.yaml"
echo "apiVersion: v2" > "${root}/alpha/templates/nested/Chart.yaml"

run "${root}"
check "all charts pass exits 0" "$([[ $rc -eq 0 ]] && echo 0 || echo 1)"
check "every chart is linted with --strict" "$(grep -c '^lint .* --strict$' "${LOG}" | grep -qx 2 && echo 0 || echo 1)"
check "every chart is rendered with default values" "$(grep -c '^template ' "${LOG}" | grep -qx 2 && echo 0 || echo 1)"
check "nested Chart.yaml is not treated as a chart" "$([[ "$out" != *nested* ]] && echo 0 || echo 1)"

root="${tmp}/charts-broken"
mkdir -p "${root}/broken-chart"
echo "apiVersion: v2" > "${root}/broken-chart/Chart.yaml"
run "${root}"
check "template failure exits 1" "$([[ $rc -eq 1 ]] && echo 0 || echo 1)"
check "template failure names the chart" "$([[ "$out" == *"broken-chart: template render failed"* ]] && echo 0 || echo 1)"

root="${tmp}/charts-lintfail"
mkdir -p "${root}/lintfail-chart"
echo "apiVersion: v2" > "${root}/lintfail-chart/Chart.yaml"
run "${root}"
check "lint failure exits 1 and skips render" "$([[ $rc -eq 1 ]] && ! grep -q '^template' "${LOG}" && echo 0 || echo 1)"

root="${tmp}/charts-empty"
mkdir -p "${root}"
run "${root}"
check "no charts exits 2" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"

run "${tmp}/does-not-exist"
check "missing charts directory exits 2" "$([[ $rc -eq 2 ]] && echo 0 || echo 1)"

set +e
out="$(CHARTS_DIR="${tmp}/charts-ok" HELM="${tmp}/no-such-helm" bash "${SCRIPT}" 2>&1)"; rc=$?
set -e
check "missing helm binary exits 1" "$([[ $rc -eq 1 ]] && echo 0 || echo 1)"

echo "---"
echo "passed: ${pass}  failed: ${fail}"
(( fail == 0 ))
