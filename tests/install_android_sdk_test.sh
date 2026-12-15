#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/install_android_sdk.sh"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT

bash "$ROOT/install_android_sdk.sh" --help > "$TMP/help"
grep -q -- '--accept-licenses' "$TMP/help"
expect_error() {
  local expected=$1
  shift
  # Empty PATH stops installation at prerequisite checks if parsing regresses.
  if (PATH="$TMP/empty" HOME="$TMP" main "$@") > "$TMP/error" 2>&1 ||
      ! grep -Fxq -- "[android-sdk] ERROR: $expected" "$TMP/error"; then
    echo "Expected '$expected' for $*" >&2
    cat "$TMP/error" >&2
    exit 1
  fi
}
expect_error 'Unknown argument: --unknown' --unknown
expect_error 'Unknown argument: --skip-build' --skip-build
expect_error '--prefix requires a directory' --prefix
expect_error '--prefix requires a directory' --prefix --accept-licenses
expect_error '--sdk-proxy requires HOST PORT' --sdk-proxy
expect_error 'Proxy port must be 1-65535' --sdk-proxy localhost 0
expect_error 'Proxy port must be 1-65535' --sdk-proxy localhost 65536
expect_error 'Invalid proxy host or port' --sdk-proxy localhost invalid

(
  unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
  export GIT_CEILING_DIRECTORIES="$TMP"
  git init -q "$TMP/repo"
  git init -q --bare "$TMP/bare"
  check_outside_git "$TMP/outside/sdk"
  for dir in "$TMP/repo" "$TMP/repo/.git" "$TMP/bare"; do
    if (check_outside_git "$dir/new/sdk") > "$TMP/error" 2>&1 ||
        ! grep -Fq 'Install outside Git repositories' "$TMP/error"; then
      echo "Expected Git repository rejection for $dir" >&2
      exit 1
    fi
  done
)
printf 'PASS: CLI and proxy validation, Git repository exclusion\n'

printf 'fake tools archive' > "$TMP/tools.zip"
checksum=$(sha1sum "$TMP/tools.zip" | cut -d ' ' -f 1)
printf '<repository><archive><complete><url>%s</url><checksum>%s</checksum></complete></archive></repository>' "$TOOLS_ZIP" "$checksum" > "$TMP/repository.xml"
verify_tools "$TMP/repository.xml" "$TMP/tools.zip"
printf 'tampered' >> "$TMP/tools.zip"
if verify_tools "$TMP/repository.xml" "$TMP/tools.zip" > "$TMP/error" 2>&1; then
  echo 'Corrupt archive accepted' >&2; exit 1
fi
printf '<repository/>' > "$TMP/repository.xml"
if verify_tools "$TMP/repository.xml" "$TMP/tools.zip" > "$TMP/error" 2>&1; then
  echo 'Missing pinned version accepted' >&2; exit 1
fi
printf 'PASS: checksum and metadata rejection\n'

# Simulate interrupted transfers across separate calls, without network access.
(
  curl() {
    [[ " $* " == *' --continue-at - '* ]] || return 90
    local output=${!#}
    if [[ ! -f "$TMP/allow-complete" ]]; then
      printf 'partial' > "$output"
      return 18
    fi
    [[ $(cat "$output") == partial ]] || return 91
    printf '%s' '-complete' >> "$output"
  }
  if download https://example.com/tools.zip "$TMP/cached.zip"; then
    echo 'Interrupted download should fail' >&2; exit 1
  fi
  [[ -f "$TMP/cached.zip.part" && ! -e "$TMP/cached.zip" ]]
  touch "$TMP/allow-complete"
  download https://example.com/tools.zip "$TMP/cached.zip"
  [[ $(cat "$TMP/cached.zip") == partial-complete && ! -e "$TMP/cached.zip.part" ]]
  curl() { echo 'Cached download unexpectedly used network' >&2; return 92; }
  download https://example.com/tools.zip "$TMP/cached.zip"
)
printf 'PASS: interrupted download retention, resume, completed cache reuse\n'
