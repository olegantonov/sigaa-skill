#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_TMP="$(mktemp -d)"
trap 'rm -rf -- "$TEST_TMP"' EXIT

export PATH="$REPO_DIR/tests/bin:$PATH"
export SIGAA_URL='https://sigaa.example.edu/'
export SIGAA_USER='test-user'
export TMPDIR="$TEST_TMP"

run_login_test() {
  local mode="$1"
  local expected_id="$2"
  local cookie_file
  local flags_before="$-"
  local trap_before

  export FAKE_SIGAA_MODE="$mode"
  export SIGAA_PASSWORD='test-password'
  trap_before="$(trap -p EXIT)"

  # shellcheck source=../scripts/sigaa_login.sh
  source "$REPO_DIR/scripts/sigaa_login.sh"

  [[ "$SIGAA_USER_ID" == "$expected_id" ]]
  [[ "$SIGAA_BASE_URL" == 'https://sigaa.example.edu' ]]
  [[ -f "$SIGAA_COOKIE_FILE" ]]
  [[ "$(stat -c '%a' "$SIGAA_COOKIE_FILE")" == '600' ]]
  [[ -z "${SIGAA_PASSWORD:-}" ]]
  [[ "$-" == "$flags_before" ]]
  [[ "$(trap -p EXIT)" == "$trap_before" ]]

  cookie_file="$SIGAA_COOKIE_FILE"
  sigaa_logout
  [[ ! -e "$cookie_file" ]]
  [[ -z "${SIGAA_COOKIE_FILE:-}" ]]
}

run_login_test direct 42
run_login_test cas 84

session_tmp="$TEST_TMP/one-off"
mkdir -p "$session_tmp"
export FAKE_SIGAA_MODE=direct
export SIGAA_PASSWORD='test-password'
TMPDIR="$session_tmp" bash "$REPO_DIR/scripts/sigaa_student.sh" status >/dev/null

if compgen -G "$session_tmp/sigaa_session.*" >/dev/null; then
  echo "ERROR: one-off session cookie was not removed" >&2
  exit 1
fi

echo "SIGAA session tests passed"
