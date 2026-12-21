#!/usr/bin/env bats
# Unit tests for scripts/tag-release.sh (#2092). Each test runs the script
# inside a throwaway git repo so the real repository's tags are never touched.

setup() {
  REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"
  TEST_DIR="$(mktemp -d)"
  mkdir -p "${TEST_DIR}/scripts"
  cp "${REPO_ROOT}/scripts/tag-release.sh" "${TEST_DIR}/scripts/"
  cd "${TEST_DIR}"
  git init -q -b main .
  git config user.email test@example.com
  git config user.name test
  printf '[package]\nname = "x"\nversion = "1.2.3"\n' > Cargo.toml
  git add -A && git commit -q -m init
}

teardown() {
  cd /
  rm -rf "${TEST_DIR}"
}

@test "no tag argument prints usage and fails" {
  run bash scripts/tag-release.sh
  [ "$status" -eq 1 ]
  [[ "$output" == *"Usage:"* ]]
}

@test "unknown option is rejected" {
  run bash scripts/tag-release.sh --bogus v1.2.3
  [ "$status" -eq 1 ]
  [[ "$output" == *"unknown option"* ]]
}

@test "invalid tag format is rejected" {
  run bash scripts/tag-release.sh --dry-run 1.2.3
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not match"* ]]
}

@test "tag not matching Cargo.toml version is rejected" {
  run bash scripts/tag-release.sh --dry-run v9.9.9
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not match Cargo.toml"* ]]
}

@test "dry-run prints the tag command and creates nothing" {
  run bash scripts/tag-release.sh --dry-run v1.2.3
  [ "$status" -eq 0 ]
  [[ "$output" == *"[dry-run] git tag -a v1.2.3"* ]]
  [ -z "$(git tag)" ]
}

@test "creates an annotated tag" {
  run bash scripts/tag-release.sh v1.2.3
  [ "$status" -eq 0 ]
  [ "$(git cat-file -t v1.2.3)" = "tag" ]
}

@test "duplicate tag is rejected" {
  git tag -a v1.2.3 -m existing
  run bash scripts/tag-release.sh v1.2.3
  [ "$status" -eq 1 ]
  [[ "$output" == *"already exists"* ]]
}

@test "non-main branch is rejected" {
  git checkout -q -b feature
  run bash scripts/tag-release.sh v1.2.3
  [ "$status" -eq 1 ]
  [[ "$output" == *"must be created on 'main'"* ]]
}

@test "dirty working tree is rejected" {
  echo x > untracked.txt
  run bash scripts/tag-release.sh v1.2.3
  [ "$status" -eq 1 ]
  [[ "$output" == *"not clean"* ]]
}
