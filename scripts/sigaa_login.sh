#!/usr/bin/env bash
# Authenticate to SIGAA via CAS SSO or direct login.
#
# This file must be sourced so the session variables remain available:
#   source /absolute/path/to/scripts/sigaa_login.sh
#
# Required environment variables:
#   SIGAA_URL, SIGAA_USER, SIGAA_PASSWORD
#
# Exports:
#   SIGAA_COOKIE_FILE, SIGAA_USER_ID, SIGAA_BASE_URL
#
# Also defines sigaa_logout, which deletes the cookie and clears session vars.

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  echo "ERROR: Source this script instead of executing it directly." >&2
  echo "  source ${BASH_SOURCE[0]}" >&2
  exit 2
fi

sigaa_logout() {
  if [[ -n "${SIGAA_COOKIE_FILE:-}" && -f "${SIGAA_COOKIE_FILE}" ]]; then
    rm -f -- "${SIGAA_COOKIE_FILE}"
  fi
  unset SIGAA_COOKIE_FILE SIGAA_USER_ID SIGAA_BASE_URL
}

_sigaa_extract_input_value() {
  python3 -c '
import sys
from html.parser import HTMLParser

target = sys.argv[1]

class Parser(HTMLParser):
    value = ""

    def handle_starttag(self, tag, attrs):
        if self.value or tag.lower() != "input":
            return
        values = dict(attrs)
        if values.get("name") == target:
            self.value = values.get("value", "")

parser = Parser()
parser.feed(sys.stdin.read())
print(parser.value)
' "$1"
}

_sigaa_extract_form_action() {
  python3 -c '
import sys
from html.parser import HTMLParser

class Parser(HTMLParser):
    action = ""

    def handle_starttag(self, tag, attrs):
        if not self.action and tag.lower() == "form":
            self.action = dict(attrs).get("action", "")

parser = Parser()
parser.feed(sys.stdin.read())
print(parser.action)
'
}

_sigaa_login() {
  local missing=()
  local dependency
  local sigaa_url
  local user_agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36"
  local initial_url login_page action_path lt execution full_action result
  local view_state portal_html

  [[ -z "${SIGAA_URL:-}" ]] && missing+=("SIGAA_URL")
  [[ -z "${SIGAA_USER:-}" ]] && missing+=("SIGAA_USER")
  [[ -z "${SIGAA_PASSWORD:-}" ]] && missing+=("SIGAA_PASSWORD")

  if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: Missing required environment variables: ${missing[*]}" >&2
    return 1
  fi

  for dependency in curl python3; do
    if ! command -v "$dependency" >/dev/null 2>&1; then
      echo "ERROR: Required command not found: $dependency" >&2
      return 1
    fi
  done

  sigaa_url="${SIGAA_URL%/}"
  case "$sigaa_url" in
    http://*|https://*) ;;
    *)
      echo "ERROR: SIGAA_URL must start with http:// or https://" >&2
      return 1
      ;;
  esac

  if ! SIGAA_COOKIE_FILE="$(
    umask 077
    mktemp "${TMPDIR:-/tmp}/sigaa_session.XXXXXX"
  )"; then
    echo "ERROR: Could not create a temporary cookie file" >&2
    return 1
  fi
  chmod 600 "$SIGAA_COOKIE_FILE"

  if ! initial_url=$(curl --silent --show-error --output /dev/null \
    --write-out "%{url_effective}" --location \
    --cookie-jar "$SIGAA_COOKIE_FILE" --cookie "$SIGAA_COOKIE_FILE" \
    --user-agent "$user_agent" \
    "${sigaa_url}/sigaa/verTelaLogin.do"); then
    echo "ERROR: Could not reach the SIGAA login page" >&2
    sigaa_logout
    return 1
  fi

  if printf '%s' "$initial_url" | grep -qiE 'autenticacao|sso-server|/cas'; then
    if ! login_page=$(curl --silent --show-error \
      --cookie-jar "$SIGAA_COOKIE_FILE" --cookie "$SIGAA_COOKIE_FILE" \
      --user-agent "$user_agent" "$initial_url"); then
      echo "ERROR: Could not load the institutional SSO page" >&2
      sigaa_logout
      return 1
    fi

    action_path=$(printf '%s' "$login_page" | _sigaa_extract_form_action)
    lt=$(printf '%s' "$login_page" | _sigaa_extract_input_value lt)
    execution=$(printf '%s' "$login_page" | _sigaa_extract_input_value execution)

    if [[ -z "$action_path" || -z "$lt" || -z "$execution" ]]; then
      echo "ERROR: The SSO form did not contain the expected CAS fields" >&2
      sigaa_logout
      return 1
    fi

    full_action=$(python3 -c \
      'from urllib.parse import urljoin; import sys; print(urljoin(sys.argv[1], sys.argv[2]))' \
      "$initial_url" "$action_path")

    # The password goes through stdin ("@-"), so it never shows up in the
    # process list. printf is a shell builtin and adds no trailing newline.
    if ! result=$(printf '%s' "$SIGAA_PASSWORD" | curl --silent --show-error --location \
      --cookie-jar "$SIGAA_COOKIE_FILE" --cookie "$SIGAA_COOKIE_FILE" \
      --user-agent "$user_agent" \
      --data-urlencode "username=${SIGAA_USER}" \
      --data-urlencode "password@-" \
      --data-urlencode "lt=${lt}" \
      --data-urlencode "execution=${execution}" \
      --data "_eventId=submit" \
      "$full_action"); then
      echo "ERROR: SSO authentication request failed" >&2
      sigaa_logout
      return 1
    fi

    if printf '%s' "$result" | grep -qiE 'credenciais inv|invalid credential|login-error'; then
      echo "ERROR: Invalid credentials for user '${SIGAA_USER}'" >&2
      sigaa_logout
      return 1
    fi
  else
    if ! login_page=$(curl --silent --show-error \
      --cookie-jar "$SIGAA_COOKIE_FILE" --cookie "$SIGAA_COOKIE_FILE" \
      --user-agent "$user_agent" \
      "${sigaa_url}/sigaa/verTelaLogin.do"); then
      echo "ERROR: Could not load the SIGAA login form" >&2
      sigaa_logout
      return 1
    fi

    view_state=$(printf '%s' "$login_page" | \
      _sigaa_extract_input_value javax.faces.ViewState)
    if [[ -z "$view_state" ]]; then
      echo "ERROR: The login form did not contain a JSF ViewState" >&2
      sigaa_logout
      return 1
    fi

    # Same as above: the password goes through stdin, not the command line.
    if ! result=$(printf '%s' "$SIGAA_PASSWORD" | curl --silent --show-error --location \
      --cookie-jar "$SIGAA_COOKIE_FILE" --cookie "$SIGAA_COOKIE_FILE" \
      --user-agent "$user_agent" \
      --data "dispatch=logOn" \
      --data-urlencode "user.login=${SIGAA_USER}" \
      --data-urlencode "user.senha@-" \
      --data-urlencode "javax.faces.ViewState=${view_state}" \
      "${sigaa_url}/sigaa/logar.do"); then
      echo "ERROR: Direct authentication request failed" >&2
      sigaa_logout
      return 1
    fi

    if printf '%s' "$result" | grep -qiE 'senha ou login inv|Usuário e/ou Senha'; then
      echo "ERROR: Invalid credentials for user '${SIGAA_USER}'" >&2
      sigaa_logout
      return 1
    fi
  fi

  portal_html=$(curl --silent --show-error \
    --cookie-jar "$SIGAA_COOKIE_FILE" --cookie "$SIGAA_COOKIE_FILE" \
    --user-agent "$user_agent" \
    "${sigaa_url}/sigaa/portais/discente/discente.jsf" 2>/dev/null || true)
  if [[ -z "$portal_html" ]]; then
    portal_html=$(curl --silent --show-error \
      --cookie-jar "$SIGAA_COOKIE_FILE" --cookie "$SIGAA_COOKIE_FILE" \
      --user-agent "$user_agent" \
      "${sigaa_url}/sigaa/verPortalDiscente.do" 2>/dev/null || true)
  fi

  SIGAA_USER_ID=$(printf '%s' "$portal_html" | _sigaa_extract_input_value id)
  if [[ ! "$SIGAA_USER_ID" =~ ^[0-9]+$ ]]; then
    echo "ERROR: Authenticated session did not expose the expected numeric user ID" >&2
    sigaa_logout
    return 1
  fi

  SIGAA_BASE_URL="$sigaa_url"
  export SIGAA_COOKIE_FILE SIGAA_USER_ID SIGAA_BASE_URL
  unset SIGAA_PASSWORD

  echo "OK: SIGAA session created for user ID ${SIGAA_USER_ID}" >&2
  return 0
}

if _sigaa_login; then
  _sigaa_login_status=0
else
  _sigaa_login_status=$?
fi
unset -f _sigaa_login _sigaa_extract_input_value _sigaa_extract_form_action

if [[ $_sigaa_login_status -ne 0 ]]; then
  unset _sigaa_login_status
  return 1
fi
unset _sigaa_login_status
