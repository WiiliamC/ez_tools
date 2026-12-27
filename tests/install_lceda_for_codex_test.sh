#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "$0")/.." && pwd)/install_lceda_for_codex.sh"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export HOME="$work" PATH="$work/bin:$PATH"
mkdir -p "$work/bin" "$work/pkg/DEBIAN"
cat > "$work/pkg/DEBIAN/control" <<'CONTROL'
Package: lceda-pro
Version: 4.1.128
Architecture: amd64
Maintainer: Test <test@example.org>
Description: Offline fixture
CONTROL
dpkg-deb --build "$work/pkg" "$work/client.deb" >/dev/null

cat > "$work/bin/dpkg-query" <<'MOCK'
#!/bin/bash
cat "$HOME/status"
MOCK
cat > "$work/bin/curl" <<'MOCK'
#!/bin/bash
set -eu
[[ $1 == -q && $2 == --proxy && $3 == "$expected" ]]
[[ -z ${https_proxy:-}${HTTPS_PROXY:-}${ALL_PROXY:-} ]]
echo curl >> "$HOME/actions"
while [[ $1 != -o ]]; do shift; done
case "$3" in
  */client-version/) printf '%s\n' https://image.lceda.cn/files/lceda-pro_{4.1.128,4.1.99}_amd64.deb > "$2" ;;
  */lceda-pro_*_amd64.deb) cp "$HOME/client.deb" "$2" ;;
  *) exit 1 ;;
esac
MOCK
cat > "$work/bin/sudo" <<'MOCK'
#!/bin/bash
set -eu
echo sudo >> "$HOME/actions"
case "$1" in
  debconf-set-selections) grep -qx 'lceda-pro lceda-pro/reboot boolean false' && touch "$HOME/no-reboot" ;;
  DEBIAN_FRONTEND=noninteractive)
    [[ -f "$HOME/no-reboot" && $2 == apt-get && -f ${!#} ]]
    deb=${!#}
    [[ $(stat -c %a "$deb") == 644 && $(stat -c %a "${deb%/*}") == 711 ]]
    [[ $3 == -o && $4 == "Acquire::http::Proxy=${expected:-DIRECT}" ]]
    [[ $5 == -o && $6 == "Acquire::https::Proxy=${expected:-DIRECT}" ]]
    echo 'installed 4.1.128' > "$HOME/status" ;;
  *) exit 1 ;;
esac
MOCK
cat > "$work/bin/git" <<'MOCK'
#!/bin/bash
set -eu
echo git >> "$HOME/actions"
if [[ $1 == -C ]]; then
  if [[ $3 == status && ${fail_status:-} == yes ]]; then exit 1; fi
  [[ $3 != remote ]] || echo https://github.com/easyeda/easyeda-cli-skill.git
  exit 0
fi
[[ $1 == -c && $2 == "http.proxy=$expected" && $6 == "remote.origin.proxy=$expected" ]]
if [[ -n $expected ]]; then [[ -z ${no_proxy:-}${NO_PROXY:-} ]]; else [[ $no_proxy == "*" ]]; fi
shift 6
if [[ $1 == -C ]]; then
  [[ $3 == pull ]]
  echo pull >> "$HOME/actions"
  exit 0
fi
[[ $1 == clone && $2 == https://github.com/easyeda/easyeda-cli-skill.git ]]
mkdir -p "$3/scripts"
echo 'name: easyeda-cli' > "$3/SKILL.md"
echo 'echo detector >> "$HOME/probes"; [[ $1 == --text ]]' > "$3/scripts/detect-easyeda-cli.sh"
MOCK
printf '%s\n' '#!/bin/bash' 'echo cli >> "$HOME/probes"' '[[ $1 == --help ]]' > "$work/bin/lceda-pro"
chmod +x "$work/bin/"*
expect_failure() {
  if "$script" "$@" >/dev/null 2>&1; then
    echo "Unexpected success: $*" >&2
    exit 1
  fi
}

export expected= https_proxy=http://proxy.example.org:8080 HTTPS_PROXY=http://other.example.org:8080
export NO_PROXY='*' no_proxy='*'
expect_failure --proxy invalid
expect_failure --proxy --check
expect_failure --check
expect_failure --version invalid
[[ ! -e "$work/actions" ]]
"$script"
skill="$HOME/.agents/skills/easyeda-cli"
[[ -f "$skill/SKILL.md" && ! -e "$HOME/probes" ]]
: > "$work/actions"
"$script" --check
[[ $(cat "$HOME/probes") == $'cli\ndetector' ]]
# Isolate PATH so a real installation cannot mask a missing or non-executable CLI.
mkdir "$work/check"
for cmd in bash cat awk dpkg dpkg-query grep timeout; do
  ln -s "$(type -P "$cmd")" "$work/check/$cmd"
done
PATH="$work/check" expect_failure --check
cp "$work/bin/lceda-pro" "$work/check/"
PATH="$work/check" "$script" --check
chmod -x "$work/check/lceda-pro"
PATH="$work/check" expect_failure --check
"$script"
expect_failure --version 4.1.120
expect_failure --update --version 4.1.128
[[ ! -s "$work/actions" ]]
expect_failure --version 4.1.129
[[ $(cat "$work/actions") == curl ]]
mkdir "$skill/.git"
fail_status=yes expected="$https_proxy" expect_failure --proxy --update
if grep -qx pull "$work/actions"; then exit 1; fi
expected="$https_proxy" "$script" --proxy --update
grep -qx pull "$work/actions"

for mode in environment explicit; do
  export HOME="$work/$mode"
  mkdir -p "$HOME"
  cp "$work/client.deb" "$HOME/"
  if [[ $mode == environment ]]; then
    expected="$https_proxy" "$script" --proxy
  else
    expected=http://manual.example.org:8090
    "$script" --proxy "$expected"
  fi
  [[ -f "$HOME/.agents/skills/easyeda-cli/SKILL.md" ]]
done
mkdir -p "$HOME/clashctl/scripts/cmd"
cat > "$HOME/clashctl/scripts/cmd/clashctl.sh" <<'MOCK'
clashon() {
  echo clashon >> "$HOME/actions"
  [[ ${fail_clash:-} != yes ]] || return 1
  export https_proxy=http://clash.example.org:8080
  echo "Clash started"
}
MOCK
: > "$HOME/actions"
"$script"
"$script" --proxy "$expected"
expect_failure --proxy --check
[[ ! -s "$HOME/actions" ]]
mkdir "$HOME/.agents/skills/easyeda-cli/.git"
expected=http://clash.example.org:8080 "$script" --proxy --update
[[ $(head -1 "$HOME/actions") == clashon ]]
grep -qx pull "$HOME/actions"
: > "$HOME/actions"
fail_clash=yes expect_failure --proxy --update
[[ $(cat "$HOME/actions") == clashon ]]

printf '%s\n' '#!/bin/bash' 'echo setuid_sandbox_host.cc >&2' 'exit 1' > "$work/bin/lceda-pro"
"$script" > "$work/installed"
grep -q 'CLI startup was not tested' "$work/installed"
"$script" --check > "$work/probe" 2>&1
grep -q 'Installation verified' "$work/probe"
grep -q '^Warning: Chromium sandbox startup failed' "$work/probe"
if grep -q 'setuid_sandbox_host' "$work/probe"; then exit 1; fi
printf '%s\n' '#!/bin/bash' 'exit 1' > "$work/bin/lceda-pro"
"$script" --check 2> "$work/probe"
grep -q '^Warning: lceda-pro --help failed' "$work/probe"
printf '%s\n' '#!/bin/bash' 'exit 0' > "$work/bin/lceda-pro"
echo 'exit 1' >> "$HOME/.agents/skills/easyeda-cli/scripts/detect-easyeda-cli.sh"
"$script" --check 2> "$work/probe"
grep -q '^Warning: CLI started' "$work/probe"
detector="$HOME/.agents/skills/easyeda-cli/scripts/detect-easyeda-cli.sh"
: > "$detector"
expect_failure
expect_failure --check
echo 'exit 0' > "$detector"
printf 'broken\n' > "$HOME/.agents/skills/easyeda-cli/SKILL.md"
expect_failure
expect_failure --check
echo "LCEDA installer tests passed"
