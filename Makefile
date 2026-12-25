.PHONY: help build test fmt fmt-check lint clean docker-build install-crd apply-samples dev-setup ci-local benchmark benchmark-upgrade benchmark-webhook benchmark-webhook-health benchmark-webhook-compare benchmark-webhook-save benchmark-all benchmark-soroban-cache wasm-cache-build run-dev helm-lint crd-gen run-local compose-up compose-dev compose-down compose-logs quickstart repo-health golden-path-check
# =============================================================================
# Stellar-K8s Makefile
#
# Canonical Command Flow:
#   Setup:    make dev-setup                  # One-time environment setup
#   Check:    make quick                      # Fast pre-commit (fmt check + compile)
#   CI:       make ci-local                   # Full CI pipeline (fmt + lint + audit + test + build + links)
#   Format:   make fmt                        # Auto-format code
#   Build:    make build                      # Release binary build
#   Test:     make test                       # Run all tests
#   Security: make security-all               # Audit + scan
#   Audit:    make audit                      # Fast dependency audit (.cargo/audit.toml)
#   Scan:     make vuln-scan                  # Trivy filesystem/IaC vulnerability scan
#   Release:  make release-notes              # Preview GitHub release notes
#   Release:  make bump-version               # Bump chart version (dry-run by default)
#   Docker:   make docker-build               # Local Docker image
#   Docs:     make docs-build                 # Build docs site (mkdocs) into site/
#   Docs:     make docs-serve                 # Serve docs locally (mkdocs)
#   Cleanup:  make cleanup                    # Repo scratch + obsolete-path check
#   Clean:    make clean                      # Remove build artifacts
#   Health:   make health                     # Full health check
#   Help:     make help                       # Show all targets
#
# See DEVELOPMENT.md for full workflow details.
# =============================================================================

.PHONY: help \
	fmt fmt-check lint lint-strict shellcheck audit audit-quick verify-mtls security-scan security-all security-report \
	build test chaos-test ci-local quick watch \
	fmt fmt-check lint lint-strict shellcheck audit verify-mtls security-scan security-all security-report \
	build cache-warm test chaos-test ci-local quick watch \
	docker-build docker-build-ci docker-multiarch docker-cache-purge \
	fmt fmt-check lint lint-strict lint-all shellcheck codespell audit verify-mtls security-scan security-all security-report \
	build test chaos-test chaos-drill chaos-report ci-local quick watch \
	docker-build docker-build-ci docker-multiarch docker-cache-purge docker-image-prune prune-registry \
	check-labels test-ops-scripts \
	dev-setup dev-setup-rust dev-setup-tools dev-setup-hooks health-check pre-commit pre-commit-install run run-local run-dev \
	install-crd apply-samples crd-gen regenerate completions completions-bash completions-zsh completions-fish \
	helm-lint helm-unittest helm-upgrade-test link-check link-check-all changelog \
	generate-api-docs check-api-docs generate-openapi-spec check-openapi-spec docs-lint \
	docs-build docs-serve docs-ci-build nav-coverage link-integrity link-integrity-full security-review rbac-audit \
	third-party-licenses check-third-party-licenses \
	benchmark benchmark-webhook benchmark-all \
	benchmark-crd benchmark-helm benchmark-api benchmark-reconciliation \
	compose-up compose-dev compose-down compose-logs \
	bundle bundle-render bundle-generate bundle-validate bundle-build \
	quickstart quickstart-setup quickstart-build quickstart-deploy \
	health health-fast health-full validate preflight test-shell all \
	shell-safety test-shell-safety tag-release tag-chart bump-version release-notes validate-yaml test-yaml-validation \
	health health-fast validate preflight test-shell test-bats issue-template-lint all \
	shell-safety test-shell-safety validate-yaml test-yaml-validation \
	yaml-schema-validate test-db-migrations \
	lint-observability-contract test-observability-contract \
	helm-drift helm-drift-update test-helm-drift test-helm-bump \
	collect-failure-diagnostics test-failure-diagnostics \
	check-unreachable-modules golden-path-pipeline secret-rotation-check dead-code-report \
	check-stale-samples audit-features check-benchmark-sanity \
	check-stale-samples audit-features \
	check-pipeline-log-redaction \
	license-headers check-license-headers \
	argocd-sync \
	federation-secrets-sync \
	flux-sync flux-validate \
	policy-sync \
	cost-estimate cost-estimate-check \
	capacity-plan capacity-plan-check \
	issue-types-check \
	platform-epics-check \
	check-api-contract check-api-coverage check-breaking-changes \
	crd-benchmark \
	compliance-test \
	lint-scripts scripts-convention-check python-lint \
	ci-badge \
	audit vuln-scan release-notes bump-version \
	cleanup clean

# Default target
.DEFAULT_GOAL := help

# Variables
CARGO := cargo
KUBECTL := kubectl
DOCKER := docker
IMAGE_NAME := stellar-operator
IMAGE_TAG ?= latest

# Bundle variables
VERSION ?= 0.2.0
BUNDLE_IMG ?= $(IMAGE_NAME)-bundle:v$(VERSION)
CHANNELS ?= "alpha"
DEFAULT_CHANNEL ?= "alpha"

help: ## Show this help
	@echo 'Usage: make [target]'
	@echo ''
	@echo 'Canonical Command Flow:'
	@echo '  Setup:    make dev-setup         One-time environment setup'
	@echo '  Check:    make quick             Fast pre-commit (fmt + cargo check)'
	@echo '  CI:       make ci-local          Full CI pipeline locally'
	@echo '  Format:   make fmt               Auto-format code'
	@echo '  Build:    make build              Release binary build'
	@echo '  Test:     make test               Run all tests'
	@echo '  Security: make security-all       Complete security audit suite'
	@echo '  Security: make audit              Vulnerability scan + policy check'
	@echo '  Security: make security-report    Generate security report'
	@echo '  Audit:    make audit              Fast dependency audit (.cargo/audit.toml)'
	@echo '  Scan:     make vuln-scan          Trivy filesystem/IaC vulnerability scan'
	@echo '  Release:  make release-notes      Preview GitHub release notes'
	@echo '  Release:  make bump-version       Bump chart version (dry-run by default)'
	@echo '  Docker:   make docker-build       Local Docker image'
	@echo '  Cleanup:  make cleanup            Scratch artifacts + obsolete-path check'
	@echo '  Clean:    make clean              Remove build artifacts'
	@echo '  Badge:    make ci-badge           Check README workflow badges point at existing workflows'
	@echo ''
	@echo 'Release:'
	@echo '  make release-notes               Generate release notes (OUTPUT=<file> to write to a file)'
	@echo '  make bump-version VERSION=x.y.z  Validate and apply a version bump to the chart'
	@echo '  make tag-release TAG=vX.Y.Z      Create an annotated release tag [PUSH=1] [DRY_RUN=1]'
	@echo '  make tag-chart                   Create chart tag chart-vX.Y.Z from Chart.yaml [PUSH=1] [DRY_RUN=1]'
	@echo '  make security-review             Run secret scan, Trivy filesystem scan and RBAC audit'
	@echo '  make rbac-audit                  Run RBAC least-privilege audit (needs kubectl + cluster; see docs/security/rbac-hardening.md)'
	@echo ''
	@echo 'Workflows:'
	@echo '  make quickstart                  End-to-end local quickstart (kind cluster)'
	@echo '  make health                      Full contributor health gate'
	@echo '  make all                         CI checks + build + Docker image'
	@echo ''
	@echo 'Documentation:'
	@echo '  make generate-api-docs           Generate API reference docs from CRD schema'
	@echo '  make check-api-docs              Check API docs are up to date'
	@echo '  make generate-openapi-spec       Validate operator REST OpenAPI specification'
	@echo '  make check-openapi-spec          Fail if OpenAPI spec is missing required routes'
	@echo '  make docs-lint                   Run rustdoc with warnings-as-errors'
	@echo '  make docs-build                  Build the documentation site into site/'
	@echo '  make docs-serve                  Serve the documentation site locally'
	@echo '  make docs-ci-build               Build the documentation site in strict mode'
	@echo '  make nav-coverage                Verify every mkdocs.yml nav entry exists'
	@echo '  make link-integrity              Check internal markdown links'
	@echo '  make link-integrity-full         Check all links (internal + external)'
	@echo '  make codespell                   Spell-check docs/, src/ and top-level Markdown'
	@echo ''
	@echo 'All available targets:'
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z_][a-zA-Z0-9_-]+:.*## / {printf "  %-28s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

# ── Formatting & Linting ──────────────────────────────────────────────────────

fmt: ## Format code
	$(CARGO) fmt --all

fmt-check: ## Check formatting
	@echo "→ Checking format..."
	@$(CARGO) fmt --all --check && echo "✓ Format OK" || (echo "✗ Run: make fmt" && exit 1)

lint: ## Run clippy
	@echo "→ Running clippy..."
	@K8S_OPENAPI_ENABLED_VERSION=1.30 $(CARGO) clippy --workspace --all-targets --all-features -- \
		-D clippy::correctness \
		-D clippy::suspicious \
		-D clippy::perf \
		-D clippy::style

lint-strict: ## Run clippy (adds complexity checks on top of lint; same base exceptions)
	@echo "→ Running clippy (strict mode)..."
	@K8S_OPENAPI_ENABLED_VERSION=1.30 $(CARGO) clippy --workspace --all-targets \
		--features $(CLIPPY_FEATURES) -- \
		$(CLIPPY_BASE_FLAGS) \
		$(CLIPPY_STRICT_FLAGS)

# ── Security ──────────────────────────────────────────────────────────────────

audit: ## Fast dependency audit using .cargo/audit.toml (#2088)
	@echo "→ Running dependency audit..."
	@bash scripts/dep-gate.sh --audit-only

vuln-scan: ## Local Trivy filesystem/IaC vulnerability scan (#2089)
	@echo "→ Running Trivy filesystem vulnerability scan..."
	@bash scripts/trivy-fs.sh

audit-quick: ## Fast dependency audit (cargo audit + cargo deny only, no license/build gates)
	@bash scripts/dep-gate.sh --quick

verify-mtls: ## Verify mTLS inter-service encryption and rotation readiness (skips gracefully without a cluster)
	@bash scripts/verify-mtls.sh

security-scan: ## Run security scan (audit + dependency policy + shellcheck + shell safety)
	@echo "→ Running comprehensive security scan..."
	$(MAKE) audit
	$(MAKE) shellcheck
	$(MAKE) shell-safety
	@echo "  Checking for outdated dependencies..."
	@command -v cargo-outdated >/dev/null 2>&1 || cargo install --locked cargo-outdated
	@$(CARGO) outdated --root-deps-only || true

security-all: ## Run all security checks (audit + policy + scan + SBOM)
	@echo "→ Running complete security audit suite..."
	$(MAKE) audit
	$(MAKE) shellcheck
	$(MAKE) shell-safety
	@echo "  Generating Software Bill of Materials..."
	@mkdir -p security/sbom
	@$(CARGO) tree --format "{p} {l}" > security/sbom/dependencies.txt
	@$(CARGO) deny list --format json > security/sbom/licenses.json 2>/dev/null || true
	@echo "  ✅ Security audit complete - SBOM available in security/sbom/"

security-report: ## Generate comprehensive security report  
	@echo "→ Generating security report..."
	@mkdir -p security/reports
	@echo "# Security Report - $(shell date)" > security/reports/security-report.md
	@echo "" >> security/reports/security-report.md
	@echo "## Vulnerability Scan" >> security/reports/security-report.md
	@$(CARGO) audit --format json > security/reports/audit.json 2>/dev/null || true
	@echo "" >> security/reports/security-report.md  
	@echo "## Dependency Policy Check" >> security/reports/security-report.md
	@$(CARGO) deny check --format json > security/reports/deny.json 2>/dev/null || true
	@echo "" >> security/reports/security-report.md
	@echo "## License Compliance" >> security/reports/security-report.md
	@$(CARGO) deny list >> security/reports/security-report.md 2>/dev/null || true
	@echo "  📊 Security report generated in security/reports/"

shellcheck: ## Run shellcheck on all shell scripts
	@echo "→ Running shellcheck..."
	@find scripts -type f -name "*.sh" -print0 | xargs -0 shellcheck -S error

CODESPELL_SKIP ?= Cargo.lock,package-lock.json,target,node_modules,vendor,*-vendor,THIRD_PARTY_LICENSES.md

codespell: ## Spell-check docs/, src/ and top-level Markdown (same command as the CI codespell job) (#1682, #1769, #1904)
	@echo "→ Running codespell..."
	@codespell --ignore-words=.codespellignore --skip="$(CODESPELL_SKIP)" docs/ src/ *.md

# ── Issue #1706: make targets ─────────────────────────────────────────────────

lint-scripts: ## Run shellcheck + shell-safety + scripts-convention-check + python-lint in one step (#1706, #1793)
	@echo "→ Linting all shell scripts..."
	$(MAKE) shellcheck
	$(MAKE) shell-safety
	$(MAKE) scripts-convention-check
	$(MAKE) python-lint
	@echo "✓ All script lint checks passed"

scripts-convention-check: ## Verify scripts follow CONVENTIONS.md naming & placement rules (#1706, #1707)
	@echo "→ Checking scripts conventions..."
	@bash scripts/ci/check-scripts-convention.sh

python-lint: ## Lint Python tools (py_compile) + TOML configs (tomllib parse), stdlib only (#1793, #1795)
	@echo "→ Linting Python and TOML files..."
	@bash scripts/ci/check-python-toml-lint.sh
	@echo "✓ Python/TOML lint passed"

lint-all: lint-scripts lint ## Run all lint gates: Rust (clippy/fmt) + shell + conventions + Python/TOML (#1706, #1708, #1793, #1795)
	@echo "✓ lint-all complete"

compliance-test: ## Validate kube-bench compliance fixtures (CIS custom controls) (#1380)
	@echo "→ Running kube-bench compliance static checks..."
	@bash security/kube-bench/run-local.sh --check-only

shell-safety: ## Static analysis gate for unsafe shell patterns (#1049)
	@python3 scripts/check-shell-safety.py

test-shell-safety: ## Unit tests for the shell safety gate (#1049)
	@echo "→ Testing shell safety gate..."
	@python3 -m unittest scripts.tests.test_check_shell_safety

tag-release: ## Create annotated release tag: make tag-release TAG=vX.Y.Z [PUSH=1] [DRY_RUN=1]
	@test -n "$(TAG)" || { echo "usage: make tag-release TAG=vX.Y.Z [PUSH=1] [DRY_RUN=1]"; exit 1; }
	@bash scripts/tag-release.sh $(TAG) $(if $(PUSH),--push) $(if $(DRY_RUN),--dry-run)

tag-chart: ## Create chart tag chart-vX.Y.Z from Chart.yaml on HEAD: make tag-chart [PUSH=1] [DRY_RUN=1] (#1940)
	@bash scripts/tag-chart.sh $(if $(PUSH),--push) $(if $(DRY_RUN),--dry-run)

release-notes: ## Generate release notes: make release-notes [OUTPUT=<file>] (#2084)
	@bash scripts/generate-release-notes.sh $(if $(OUTPUT),--output "$(OUTPUT)",)

bump-version: ## Validate and apply a version bump: make bump-version VERSION=x.y.z (#2085)
	@test -n "$(VERSION)" || { echo "usage: make bump-version VERSION=x.y.z"; exit 1; }
	@python3 scripts/semver_gate.py "$(VERSION)"
	@bash scripts/bump-chart-version.sh "$(VERSION)"

# ── Manifest validation & drift ───────────────────────────────────────────────

validate-yaml: ## Repository-wide schema validation for YAML manifests (#1044)
	@python3 scripts/validate-yaml-manifests.py

test-yaml-validation: ## Unit tests for the YAML manifest validator (#1044)
	@echo "→ Testing YAML manifest validator..."
	@python3 -m unittest scripts.tests.test_validate_yaml_manifests

yaml-schema-validate: ## yamllint + CRD schema drift + Helm-render kubeconform (#1291)
	@echo "→ Running YAML / CRD / Helm schema validation..."
	@bash scripts/ci/validate-yaml.sh

test-db-migrations: ## Forward/rollback SQL migration harness (#1317)
	@echo "→ Running database migration tests..."
	@bash scripts/ci/test-db-migrations.sh

lint-observability-contract: ## Block resource attributes not in the published schema (#1481)
	@echo "→ Linting observability resource-attribute contract..."
	@python3 scripts/ci/lint-observability-contract.py

test-observability-contract: ## Unit tests for the observability contract lint (#1481)
	@echo "→ Testing observability contract lint..."
	@python3 -m unittest scripts.tests.test_lint_observability_contract
	@$(CARGO) test --lib observability_contract -- --nocapture
	@$(CARGO) test --test observability_contract -- --nocapture

helm-drift: ## Detect drift between Helm templates and the committed renders (#1045)
	@bash scripts/check-helm-drift.sh

helm-drift-update: ## Regenerate the committed Helm render goldens (#1045)
	@bash scripts/check-helm-drift.sh --update

test-helm-drift: ## Bats tests for the Helm drift gate (#1045)
	@echo "→ Testing Helm drift gate..."
	@command -v bats >/dev/null 2>&1 || (echo "✗ bats not installed. See https://github.com/bats-core/bats-core" && exit 1)
	@bats scripts/tests/helm-drift.bats

test-helm-bump: ## Bats tests for bump-chart-version.sh (#1319)
	@echo "→ Testing chart version bump script..."
	@command -v bats >/dev/null 2>&1 || (echo "✗ bats not installed. See https://github.com/bats-core/bats-core" && exit 1)
	@bats scripts/tests/bump-chart-version.bats

# ── Test & Build ──────────────────────────────────────────────────────────────

test: ## Run tests
	@echo "→ Running tests..."
	@$(CARGO) test --workspace --features "rest-api,metrics,admission-webhook,k8s-v1-30,reconciler-fuzz" --tests --lib --bins --verbose
	@echo "→ Running doc tests..."
	@$(CARGO) test --doc --workspace --features "rest-api,metrics,admission-webhook,k8s-v1-30"

build: ## Build release
	@echo "→ Building release..."
	@$(CARGO) build --release --locked

.PHONY: reproducible-build dependency-gate

reproducible-build: ## Build the release artifacts deterministically into build-out/ (#1997)
	@scripts/reproducible-build.sh --output-dir build-out --pipeline local

dependency-gate: ## Validate a dependency upgrade: make dependency-gate DEP=kube FROM=0.94.0 TO=0.95.0 (#1999)
	@test -n "$(DEP)" && test -n "$(FROM)" && test -n "$(TO)" || { echo "usage: make dependency-gate DEP=<crate> FROM=<version> TO=<version>"; exit 2; }
	@$(CARGO) run --quiet --locked --bin dependency-upgrade-gate -- --dependency "$(DEP)" --from "$(FROM)" --to "$(TO)" --breaking-changes config/dependency-breaking-changes.json

cache-warm: ## Warm the Cargo cache: fetch locked deps and pre-compile the lib and bins
	@echo "→ Fetching locked dependencies..."
	@$(CARGO) fetch --locked
	@echo "→ Pre-compiling lib and bins (dependency cache warm-up)..."
	@$(CARGO) build --locked --lib --bins
	@echo "✓ Cargo cache warmed"
build-debug: ## Build an unoptimised debug binary (faster iteration than build)
	@echo "Building debug binary..."
	@$(CARGO) build --locked

build-check: ## Type-check all targets without producing binaries (fast gate)
	@$(CARGO) check --locked --all-targets

build-all: build docs-build ## Build the release binary and the documentation site

wasm-cache-build: ## Build the bounded Soroban cache Wasm artifact and enforce its size limit
	@echo "→ Building Soroban cache Wasm artifact..."
	@$(CARGO) build --release --locked --target wasm32-unknown-unknown -p stellar-wasm-cache
	@test "$$(wc -c < target/wasm32-unknown-unknown/release/stellar_wasm_cache.wasm)" -lt 2097152

benchmark-soroban-cache: ## Run the 10k-read Soroban cache benchmark against a running proxy
	@node benchmarks/soroban-cache-load-test.js $(CACHE_PROXY_URL)
chaos-test: ## Run the chaos engineering resilience suite (needs kind + Chaos Mesh)
	@echo "→ Running chaos engineering test suite..."
	@bash tests/chaos/run-chaos-tests.sh

chaos-drill: ## Run a chaos drill against a live cluster (scripts/run-chaos-drill.sh)
	@echo "→ Running chaos drill..."
	@bash scripts/run-chaos-drill.sh

chaos-report: ## Aggregate chaos drill results into a summary report (scripts/aggregate-chaos-results.sh)
	@echo "→ Aggregating chaos drill results..."
	@bash scripts/aggregate-chaos-results.sh

# ── Docker ────────────────────────────────────────────────────────────────────

docker-cache-purge: ## Project-scoped Docker prune plan; prune with DRY_RUN=0 CONFIRM=yes [SCOPE=images|cache|all] [BUILDER=<name>] [UNTIL=<age>]
	@DRY_RUN="$(or $(DRY_RUN),1)" CONFIRM="$(CONFIRM)" SCOPE="$(or $(SCOPE),all)" LABEL="$(LABEL)" BUILDER="$(BUILDER)" UNTIL="$(UNTIL)" ALL_CACHE="$(or $(ALL_CACHE),0)" DOCKER="$(DOCKER)" \
		bash scripts/docker-cache-purge.sh

prune-registry: ## Dry-run plan of stale GHCR image versions (needs gh + jq; dry run only; use the script with --delete to delete) (#2095)
	@bash scripts/prune-registry-images.sh

docker-image-prune: ## Remove dangling local images from the Docker daemon (asks for confirmation)
	@echo "→ Pruning dangling images on the current Docker daemon..."
	$(DOCKER) image prune

docker-build: ## Fast local Docker build using host release binaries
	@echo "→ Building Docker image (fast local mode)..."
	@if [ ! -f target/release/stellar-operator ] || [ ! -f target/release/kubectl-stellar ] || [ ! -f target/release/soroban-cache-proxy ]; then \
		echo "→ Release binaries not found, building once..."; \
		$(MAKE) build; \
	fi
	DOCKER_BUILDKIT=1 $(DOCKER) build --target runtime-local -t $(IMAGE_NAME):$(IMAGE_TAG) .

docker-build-ci: ## Reproducible CI Docker build (builds binaries in container)
	@echo "→ Building Docker image (CI mode)..."
	DOCKER_BUILDKIT=1 $(DOCKER) build --target runtime -t $(IMAGE_NAME):$(IMAGE_TAG) .

docker-multiarch: ## Build the multi-arch (linux/amd64 + linux/arm64) image locally via buildx
	@echo "→ Building multi-arch image for linux/amd64,linux/arm64..."
	@$(DOCKER) buildx version >/dev/null 2>&1 || { \
		echo "✗ docker buildx not available. Install the buildx builder plugin."; \
		exit 1; \
	}
	DOCKER_BUILDKIT=1 $(DOCKER) buildx build \
		--platform linux/amd64,linux/arm64 \
		--target runtime-local \
		-t $(IMAGE_NAME):$(IMAGE_TAG) .

# CI publishes the multi-arch image from the `container` job in
# .github/workflows/release.yml (QEMU + buildx) on tagged releases. The
# `make docker-multiarch` target above is the local equivalent.

health: ## Run common repository health checks (format, lint, test, docs, links)
	@bash scripts/repo-health.sh

repo-health: ## Run the repository health check script
	@bash scripts/repo-health.sh

governance-check: ## Verify CODEOWNERS, SECURITY.md, CONTRIBUTING.md, branch-protection docs exist and are documented (#2096-#2099)
	@test -f .github/CODEOWNERS && test -f SECURITY.md && test -f CONTRIBUTING.md && test -f docs/branch-protection.md && grep -q 'repository-governance.md' mkdocs.yml && echo 'governance files: OK'
hygiene-topics-check: ## Verify repository hygiene topics 48-51 docs are present and in the nav (#2116-#2119)
	@test -f docs/development/repository-hygiene-topics.md && grep -q 'development/repository-hygiene-topics.md' mkdocs.yml && echo 'hygiene topics 48-51: OK'

health-fast: ## Fast health gate (format, lint, compile only)
	@bash scripts/repo-health.sh --fast

health-full: ## Full health gate plus cargo audit and helm lint (#1773)
	@bash scripts/repo-health.sh --with-audit --with-helm

validate: health-fast ## Fast validation (alias for health-fast)

golden-path-pipeline: ## Run the golden-path full pipeline command test from a clean checkout (#1774)
	@bash scripts/golden-path-pipeline-check.sh

golden-path-check: ## Run the golden-path full pipeline command test
	@bash scripts/golden-path-pipeline-check.sh

secret-rotation-check: ## Verify secret rotation without downtime (DRY_RUN=1 prints the plan without a cluster) (#1775)
	@bash scripts/secret-rotation-check.sh $(if $(DRY_RUN),--dry-run)

# Federation sync is opt-in: without source/target/secret settings (or without
# kubectl/secret visibility) automation skips cleanly instead of failing.
federation-secrets-sync: ## Sync federation secrets between clusters (skips when the federation stack is absent) (#1881)
	@bash -c 'if [[ -z "$${SOURCE_CLUSTER:-}" || -z "$${TARGET_CLUSTER:-}" || -z "$${SECRET_NAME:-}" ]]; then \
		echo "↷ Skipping federation secrets sync: set SOURCE_CLUSTER, TARGET_CLUSTER and SECRET_NAME"; \
		exit 0; \
	fi; \
	if [[ "$${DRY_RUN:-false}" != "true" && "$${DRY_RUN:-false}" != "1" ]]; then \
		command -v kubectl >/dev/null 2>&1 || { echo "↷ Skipping federation secrets sync: kubectl not available"; exit 0; }; \
		kubectl --context "$${SOURCE_CLUSTER}" -n "$${NAMESPACE:-stellar-system}" get secret "$${SECRET_NAME}" >/dev/null 2>&1 || { echo "↷ Skipping federation secrets sync: source secret not available"; exit 0; }; \
		kubectl --context "$${TARGET_CLUSTER}" get namespace "$${NAMESPACE:-stellar-system}" >/dev/null 2>&1 || { echo "↷ Skipping federation secrets sync: target namespace not available"; exit 0; }; \
	fi; \
	bash scripts/sync-federation-secrets.sh $(if $(filter 1 true,$(DRY_RUN)),--dry-run,)'

dead-code-report: ## Generate the informational dead-code report at target/reports/dead-code-report.md (#1776)
	@bash scripts/dead-code-report.sh

check-benchmark-sanity: ## Verify benchmark baselines and reproducibility (CI helper) (#1882)
	@bash scripts/check-benchmark-sanity.sh $(ARGS)
check-stale-samples: ## Detect stale sample manifests in config/samples/ (scripts/check-stale-samples.sh) (#1146)
	@bash scripts/check-stale-samples.sh

audit-features: ## Static audit for unused crate features and dead imports (scripts/audit-features.sh) (#1114)
	@bash scripts/audit-features.sh

# ── Quality & Health ───────────────────────────────────────────────────────────

check-unreachable-modules: ## Static check for unreachable modules and dead code paths (#1150)
	@echo "→ Checking unreachable modules and dead code paths..."
	@$(CARGO) run --quiet --locked --bin check-unreachable-modules

ci-local: fmt-check lint audit test build issue-template-lint test-bats ## Run full CI locally
	@echo ""
	@echo "✓ All CI checks passed!"

quick: fmt-check ## Quick pre-commit check
	@$(CARGO) check --workspace
	@echo "✓ Quick checks passed"

pre-commit: ## Run pre-commit hooks manually
	@echo "→ Running pre-commit hooks..."
	@command -v pre-commit >/dev/null 2>&1 || (echo "✗ pre-commit not installed. Run: make dev-setup" && exit 1)
	@pre-commit run --all-files

pre-commit-install: dev-setup-hooks ## Install pre-commit hooks (alias for dev-setup-hooks)
	@echo "✓ pre-commit hooks installed"

clean: ## Clean build artifacts
	$(CARGO) clean

cleanup: ## Remove repo scratch artifacts and check for obsolete cleanup paths (DRY_RUN=1 to preview)
	@bash scripts/cleanup.sh $(if $(filter 1,$(DRY_RUN)),--dry-run)

generate-api-docs: ## Generate API reference docs from CRD schema
	@echo "→ Generating API reference docs..."
	@python3 scripts/generate-api-docs.py \
		--crd config/crd/stellarnode-crd.yaml \
		--output docs/api-reference.md
	@echo "✓ Generated docs/api-reference.md"

check-api-docs: ## Check API docs are up to date (used in CI)
	@echo "→ Checking API reference docs are up to date..."
	@python3 scripts/generate-api-docs.py \
		--crd config/crd/stellarnode-crd.yaml \
		--output docs/api-reference.md \
		--check

generate-openapi-spec: ## Validate operator REST OpenAPI specification
	@echo "→ Validating OpenAPI specification..."
	@python3 scripts/generate-openapi-spec.py --spec docs/api/openapi.yaml
	@echo "✓ docs/api/openapi.yaml is valid"

docs-lint: ## Run rustdoc with warnings-as-errors (issue #1138: strict docs quality gate)
	@echo "→ Running cargo doc with RUSTDOCFLAGS=-D warnings..."
	@RUSTDOCFLAGS="-D warnings" K8S_OPENAPI_ENABLED_VERSION=1.30 \
		$(CARGO) doc --no-deps --workspace \
		--features "rest-api,metrics,admission-webhook,k8s-v1-30"
	@echo "✓ rustdoc passed — no documentation warnings"

check-openapi-spec: ## Fail if OpenAPI spec is missing required operator routes
	@echo "→ Checking OpenAPI spec coverage..."
	@python3 scripts/generate-openapi-spec.py --spec docs/api/openapi.yaml --check

# ── Documentation Site ────────────────────────────────────────────────────────

docs-build: ## Build the documentation site into site/
	@python3 -m mkdocs --version >/dev/null 2>&1 || (echo "✗ mkdocs not installed. Run: pip install -r requirements.txt" && exit 1)
	@echo "→ Building documentation site (mkdocs)..."
	@python3 -m mkdocs build --strict
	@echo "✓ Documentation site written to site/"

docs-serve: ## Serve the documentation site locally (http://127.0.0.1:8000)
	@python3 -m mkdocs --version >/dev/null 2>&1 || (echo "✗ mkdocs not installed. Run: pip install -r requirements.txt" && exit 1)
	@echo "→ Serving documentation at http://127.0.0.1:8000 (Ctrl+C to stop)"
	@python3 -m mkdocs serve

# ── Issue #1710: Documentation build ─────────────────────────────────────────

docs-ci-build: ## Build the documentation site in strict mode (mirrors CI job) (#1710)
	@echo "→ Building documentation site (strict, mirrors CI)..."
	@command -v mkdocs >/dev/null 2>&1 || pip install -r requirements.txt
	@python3 -m mkdocs build --strict --verbose
	@echo "✓ Documentation site built into site/ — no broken links or nav warnings"

# ── Issue #1711: Navigation coverage ─────────────────────────────────────────

nav-coverage: ## Verify every mkdocs.yml nav entry resolves to an existing file (#1711)
	@echo "→ Checking MkDocs navigation coverage..."
	@python3 scripts/check_mkdocs_nav.py
	@echo "✓ All navigation entries resolve"

# ── Issue #1712: Link integrity ───────────────────────────────────────────────

link-integrity: ## Check internal markdown links for broken references (#1712)
	@echo "→ Checking internal link integrity across docs/..."
	@python3 scripts/check-links.py --dir docs/
	@echo "✓ All internal links are valid"

link-integrity-full: ## Check all links (internal + external) — slower, requires network (#1712)
	@echo "→ Checking internal and external link integrity..."
	@python3 scripts/check-links.py --dir docs/ --check-external
	@echo "✓ All links are valid"

# ── Issue #1713: Security review ─────────────────────────────────────────────

security-review: ## Run the full security review gate (secret scan + Trivy fs + RBAC audit) (#1713, #2087)
	@echo "→ Running security review..."
	@bash scripts/check-secrets.sh
	@bash scripts/trivy-fs.sh
	@bash examples/security/audit-rbac.sh
	@echo ""
	@echo "✓ Security review complete"

rbac-audit: ## Audit RBAC least-privilege profile against a live cluster (examples/security/audit-rbac.sh)
	@echo "→ Running RBAC audit..."
	@bash examples/security/audit-rbac.sh

# ── Kubernetes ────────────────────────────────────────────────────────────────

install-crd: ## Install CRDs
	$(KUBECTL) apply -f config/crd/stellarnode-crd.yaml
	$(KUBECTL) apply -f config/crd/contractdeployment-crd.yaml

apply-samples: install-crd ## Apply samples
	$(KUBECTL) apply -f config/samples/

crd-gen: ## Generate CRDs
	@echo "→ Generating CRDs..."
	@$(CARGO) run --bin crdgen > config/crd/stellarnode-crd.yaml
	@$(CARGO) run --bin crdgen | python3 scripts/sort-manifests.py > config/crd/stellarnode-crd.yaml
	@$(CARGO) run --bin contract-crdgen | python3 scripts/sort-manifests.py > config/crd/contractdeployment-crd.yaml
	@echo "✓ CRD written to config/crd/stellarnode-crd.yaml (deterministic order)"

conversion-gen: ## Generate CRD conversion webhook manifests from the migration graph
	@python3 scripts/generate-conversion-webhooks.py

regenerate: crd-gen conversion-gen generate-api-docs bundle ## Regenerate all derived artifacts (CRDs, API docs, OLM bundle)
	@echo "✓ All generated artifacts are up to date"
	@echo "  See docs/development/regeneration-guide.md for details"

preflight: ## Check that required tools are installed (pass --labels to also verify repo labels)
	@bash scripts/preflight.sh $(ARGS)

test-shell: ## Run bats unit tests for the cleanup tool and shared shell helpers
	@echo "→ Running cleanup tool bats tests..."
	@command -v bats >/dev/null 2>&1 || (echo "✗ bats not installed. See https://github.com/bats-core/bats-core" && exit 1)
	@bats scripts/tests/cleanup.bats

# helm-drift.bats is excluded: it needs helm and runs via `make test-helm-drift`.
BATS_SUITES ?= $(filter-out scripts/tests/helm-drift.bats,$(wildcard scripts/tests/*.bats))

test-bats: ## Run every bats suite under scripts/tests/ except helm-drift (#1680)
	@echo "→ Running bats suites..."
	@command -v bats >/dev/null 2>&1 || (echo "✗ bats not installed. See https://github.com/bats-core/bats-core" && exit 1)
	@bats $(BATS_SUITES)

issue-template-lint: ## Lint GitHub Issue Forms in .github/ISSUE_TEMPLATE/ (#1681)
	@python3 scripts/issue_template_lint.py

collect-failure-diagnostics: ## Assemble a local CI failure diagnostics bundle (#1151)
	@echo "→ Assembling failure diagnostics bundle..."
	@chmod +x scripts/ci/collect-failure-diagnostics.sh
	@./scripts/ci/collect-failure-diagnostics.sh --no-cluster \
		--bundle-dir "$${BUNDLE_DIR:-/tmp/ci-diagnostics}" \
		--job-name "$${JOB_NAME:-local}"

test-failure-diagnostics: ## Verify the unified diagnostics collector (#1151)
	@echo "→ Testing failure diagnostics collector..."
	@command -v bats >/dev/null 2>&1 || (echo "✗ bats not installed. See https://github.com/bats-core/bats-core" && exit 1)
	@bats scripts/tests/failure-diagnostics.bats

check-pipeline-log-redaction: ## Enforce secret redaction on pipeline command logs (#1153)
	@echo "→ Checking pipeline log secret redaction..."
	@$(CARGO) run --quiet --locked --bin check-pipeline-log-redaction -- \
		--fixture tests/fixtures/pipeline_logs/dirty-ci-sample.txt

# ── Issue #1286: License header enforcement ───────────────────────────────────

license-headers: ## Check license headers on Rust/Shell/YAML files (#1286)
	@echo "→ Checking license headers..."
	@python3 scripts/check-license-headers.py

check-license-headers: license-headers ## Alias for license-headers

# ── Issue #1287: CRD performance regression ───────────────────────────────────

crd-benchmark: ## Build CRD operation benchmarks (#1287)
	@echo "→ Building CRD benchmarks..."
	@$(CARGO) bench --bench crd_operations --no-run
	@echo "✓ CRD benchmarks compiled (run with: cargo bench --bench crd_operations)"

# ── Issue #1288: API contract testing ─────────────────────────────────────────

check-api-contract: ## Validate API contract against OpenAPI spec (#1288)
	@echo "→ Validating API contract..."
	@python3 scripts/check-api-contract.py check --spec docs/api/openapi.yaml

check-api-coverage: ## Check API endpoint coverage exceeds 90% (#1288)
	@echo "→ Checking API endpoint coverage..."
	@python3 scripts/check-api-contract.py coverage --spec docs/api/openapi.yaml --min-coverage 90

check-breaking-changes: ## Detect breaking API changes vs base branch (#1288)
	@echo "→ Detecting breaking API changes..."
	@python3 scripts/check-api-contract.py breaking \
		--base /tmp/base-openapi.yaml \
		--head docs/api/openapi.yaml

# ── Issue #1674: CI badge status ─────────────────────────────────────────────

# The README CI badge is GitHub's live status image for ci.yml, so there is
# nothing to regenerate (generate-badge.sh is the compatibility-matrix badge
# generator). This verifies the README's workflow badges instead (#1896).
ci-badge: ## Check README workflow badges point at existing workflows (#1674, #1896)
	@echo "→ Checking README workflow badges..."
	@bash scripts/ci/check-readme-badges.sh

completions: ## Generate shell completion scripts
	@echo "→ Generating shell completions..."
	@mkdir -p completions
	@$(CARGO) run --bin stellar-completions completions bash > completions/stellar-operator.bash
	@$(CARGO) run --bin stellar-completions completions zsh > completions/_stellar-operator
	@$(CARGO) run --bin stellar-completions completions fish > completions/stellar-operator.fish
	@echo "✓ Completions generated in ./completions/"
	@echo "  Bash: source completions/stellar-operator.bash"
	@echo "  Zsh:  Copy completions/_stellar-operator to your fpath"
	@echo "  Fish: Copy completions/stellar-operator.fish to ~/.config/fish/completions/"

helm-lint: ## Strict lint and default-values render of every chart under charts/
	@echo "→ Linting and rendering every Helm chart under charts/..."
	@bash scripts/helm-lint-charts.sh

argocd-sync: ## Sync an Argo CD app and wait for health (APP=<app> required; DRY_RUN=1 prints commands only; TIMEOUT=<s>)
	@APP="$(APP)" DRY_RUN="$(or $(DRY_RUN),0)" TIMEOUT="$(or $(TIMEOUT),300)" ARGOCD_SERVER="$(ARGOCD_SERVER)" ARGOCD_GRPC_WEB="$(ARGOCD_GRPC_WEB)" \
		bash scripts/argocd-sync.sh

check-labels: ## Read-only check of live repo labels against .github/labels.txt (REPO=owner/name optional)
	@bash scripts/check-labels.sh $(if $(REPO),--repo "$(REPO)",)

test-ops-scripts: ## Offline tests for the label, docker-cache-purge, helm-lint and argocd-sync scripts
	@bash scripts/tests/check-labels-test.sh
	@bash scripts/tests/docker-cache-purge-test.sh
	@bash scripts/tests/helm-lint-charts-test.sh
	@bash scripts/tests/argocd-sync-test.sh

# ── Issue #1833: Flux CD sync ────────────────────────────────────────────────

flux-sync: ## Sync a Flux Kustomization (requires KUSTOMIZATION=<name> [NAMESPACE=<ns>])
	@test -n "$(KUSTOMIZATION)" || { echo "usage: make flux-sync KUSTOMIZATION=<name> [NAMESPACE=<namespace>]"; exit 1; }
	@command -v flux >/dev/null 2>&1 || { echo "the flux CLI is required (https://fluxcd.io/flux/guides/install-flux-cli/)"; exit 1; }
	flux reconcile kustomization "$(KUSTOMIZATION)" $(if $(NAMESPACE),--namespace "$(NAMESPACE)",)

flux-validate: ## Render and validate the Flux manifests under examples/flux (#1833)
	@echo "→ Validating Flux manifests..."
	@command -v kubectl >/dev/null 2>&1 || { echo "kubectl is required to render the Flux manifests"; exit 1; }
	@kubectl kustomize examples/flux > /dev/null
	@if command -v flux >/dev/null 2>&1; then \
		flux build kustomization examples/flux > /dev/null; \
		echo "✓ Flux kustomization builds cleanly"; \
	else \
		echo "• flux CLI not installed - skipped 'flux build' (see docs/gitops/flux.md)"; \
	fi
	@echo "✓ Flux manifests validated"

# ── Policy sync: apply the Kyverno policy suite (policy/kyverno-policies.yaml) ─

policy-sync: ## Apply the Kyverno policy suite to the current cluster (DRY_RUN=1 runs a client-side dry run)
	@command -v kubectl >/dev/null 2>&1 || { echo "kubectl is required to sync policies"; exit 1; }
	@test -f policy/kyverno-policies.yaml || { echo "missing policy/kyverno-policies.yaml"; exit 1; }
	kubectl apply -f policy/kyverno-policies.yaml $(if $(filter 1 true,$(DRY_RUN)),--dry-run=client,)

# ── Issue #1834: cost estimate ───────────────────────────────────────────────

cost-estimate: ## Print the monthly cost estimate for the configured profiles (#1834)
	@echo "→ Estimating monthly cost..."
	@python3 scripts/cost-estimate.py

cost-estimate-check: ## Validate the cost estimate configuration (config/cost-estimate.yaml) (#1834)
	@echo "→ Validating cost estimate configuration..."
	@python3 scripts/cost-estimate.py --check
	@echo "✓ Cost estimate configuration is valid"

# ── Issue #1835: capacity planning ──────────────────────────────────────────

capacity-plan: ## Summarise the capacity planning configuration (#1835)
	@echo "→ Summarising capacity plan..."
	@python3 scripts/capacity-plan.py

capacity-plan-check: ## Validate the capacity planning configuration (config/capacity-planning.yaml) (#1835)
	@echo "→ Validating capacity planning configuration..."
	@python3 scripts/capacity-plan.py --check
	@echo "✓ Capacity planning configuration is valid"

# ── Issue #1836: first-class issue types ────────────────────────────────────

issue-types-check: ## Validate the first-class issue type registry (#1836)
	@echo "→ Validating first-class issue type registry..."
	@python3 scripts/issue_template_lint.py --registry-only
	@echo "✓ First-class issue type registry is valid"

platform-epics-check: ## Validate capacity, cost, issue types, and Flux setup (#2080-#2083)
	$(MAKE) capacity-plan-check
	$(MAKE) cost-estimate-check
	$(MAKE) issue-template-lint
	$(MAKE) flux-validate

dev-setup: ## Setup dev environment
	rustup update stable
	rustup default stable
	rustup component add clippy rustfmt
	cargo install cargo-audit cargo-watch
	@command -v pre-commit >/dev/null 2>&1 || pip install pre-commit
	pre-commit install
	pre-commit install --hook-type pre-push

watch: ## Watch and rebuild
	cargo watch -x check -x test -x build

benchmark: ## Run k6 performance benchmarks
	@echo "→ Running k6 benchmarks..."
	@command -v k6 >/dev/null 2>&1 || (echo "✗ k6 not installed. Install: https://k6.io/docs/get-started/installation/" && exit 1)
	cd benchmarks && k6 run k6/operator-load-test.js

benchmark-webhook: ## Run webhook performance benchmarks
	@echo "→ Running webhook benchmarks..."
	@command -v k6 >/dev/null 2>&1 || (echo "✗ k6 not installed. Install: https://k6.io/docs/get-started/installation/" && exit 1)
	@./benchmarks/run-webhook-benchmark.sh run

benchmark-webhook-health: ## Check webhook health
	@./benchmarks/run-webhook-benchmark.sh health

benchmark-webhook-compare: ## Compare webhook results with baseline
	@./benchmarks/run-webhook-benchmark.sh compare

benchmark-webhook-save: ## Save current results as baseline
	@./benchmarks/run-webhook-benchmark.sh save-baseline

benchmark-all: benchmark benchmark-webhook ## Run all benchmarks

benchmark-upgrade: ## Run upgrade load test with k6
	@echo "→ Running upgrade load test..."
	@command -v k6 >/dev/null 2>&1 || (echo "✗ k6 not installed. Install: https://k6.io/docs/get-started/installation/" && exit 1)
	cd benchmarks && k6 run k6/upgrade-load-test.js

# ── Running the Operator ──────────────────────────────────────────────────────

run-local: build ## Run operator locally from built release binary
	RUST_LOG=info ./target/release/stellar-operator run

run: run-local ## Run the operator (alias for run-local; matches README and CI references)

run-dev: ## Run operator in dev mode with hot reload
	RUST_LOG=debug cargo watch -x run

# Bundle targets
.PHONY: bundle bundle-build
bundle: ## Generate bundle manifests and metadata, then validate generated files.
	@echo "→ Generating manifests from Helm chart..."
	@mkdir -p rendered
	@helm template stellar-operator charts/stellar-operator > rendered/manifests.yaml
	@echo "→ Generating bundle..."
	@operator-sdk generate kustomize manifests -q
	@kustomize build config/manifests | operator-sdk generate bundle -q --overwrite --version $(VERSION) --channels $(CHANNELS) --default-channel $(DEFAULT_CHANNEL)
	@echo "→ Validating bundle..."
	@operator-sdk bundle validate ./bundle
	@rm -rf rendered

bundle-build: ## Build the bundle image.
	docker build -f bundle.Dockerfile -t $(BUNDLE_IMG) .

quickstart: ## End-to-end local quickstart: kind cluster + CRD + operator + sample StellarNode
	@echo "→ Checking prerequisites..."
	@command -v kind >/dev/null 2>&1 || (echo "✗ kind not found. Install: https://kind.sigs.k8s.io/docs/user/quick-start/#installation" && exit 1)
	@command -v kubectl >/dev/null 2>&1 || (echo "✗ kubectl not found. Install: https://kubernetes.io/docs/tasks/tools/" && exit 1)
	@command -v helm >/dev/null 2>&1 || (echo "✗ helm not found. Install: https://helm.sh/docs/intro/install/" && exit 1)
	@echo "→ Creating kind cluster 'stellar-dev'..."
	@kind create cluster --name stellar-dev --wait 120s || echo "  (cluster may already exist, continuing)"
	@echo "→ Building operator image..."
	@$(MAKE) build
	@DOCKER_BUILDKIT=1 $(DOCKER) build --target runtime-local -t stellar-operator:dev .
	@echo "→ Loading image into kind cluster..."
	@kind load docker-image stellar-operator:dev --name stellar-dev
	@echo "→ Installing CRD..."
	@$(KUBECTL) apply -f config/crd/stellarnode-crd.yaml
	@echo "→ Creating namespace stellar-system..."
	@$(KUBECTL) create namespace stellar-system --dry-run=client -o yaml | $(KUBECTL) apply -f -
	@echo "→ Deploying operator via Helm..."
	@helm upgrade --install stellar-operator charts/stellar-operator \
		--namespace stellar-system \
		--set image.tag=dev \
		--set image.pullPolicy=Never \
		--wait --timeout 120s
	@echo "→ Applying sample StellarNode..."
	@$(KUBECTL) apply -f config/samples/test-stellarnode.yaml
	@echo ""
	@echo "✓ Quickstart complete!"
	@echo "  Watch nodes:    kubectl get stellarnode -n stellar-system -w"
	@echo "  View resources: kubectl get deploy,sts,svc,pvc -n stellar-system"
	@echo "  Cleanup:        kind delete cluster --name stellar-dev"

all: ci-local docker-build ## Full build pipeline

# Docker Compose targets
compose-up: ## Start Docker Compose development environment
	@echo "→ Starting Docker Compose environment..."
	@docker-compose up -d
	@echo "✓ Environment started. Use 'make compose-logs' to view logs"

compose-dev: ## Start Docker Compose with hot-reloading
	@echo "→ Starting Docker Compose with hot-reloading..."
	@docker-compose -f docker-compose.yml -f docker-compose.dev.yml up

compose-down: ## Stop Docker Compose environment
	@echo "→ Stopping Docker Compose environment..."
	@docker-compose down

compose-logs: ## View Docker Compose logs
	@docker-compose logs -f stellar-operator
