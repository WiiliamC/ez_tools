#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export fixture
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
mkdir -p "$fixture/pkg/DEBIAN"
cat > "$fixture/pkg/DEBIAN/control" <<CONTROL
Package: wechat
Version: 2.0
Architecture: $(dpkg --print-architecture)
Maintainer: Test <test@example.org>
Description: Offline test fixture
CONTROL
dpkg-deb --build "$fixture/pkg" "$fixture/test.deb" >/dev/null
cat > "$fixture/dpkg-query" <<'MOCK'
#!/bin/bash
[[ ${!#} == "wechat:$(dpkg --print-architecture)" ]] || exit 1
[[ -n $local_version ]] || exit 1
echo "installed $local_version"
MOCK
cat > "$fixture/curl" <<'MOCK'
#!/bin/bash
set -eu
while [[ $1 != --output ]]; do shift; done
cp "$fixture/test.deb" "$2"
if [[ $3 == --range ]]; then
  echo 206
elif [[ ${broken:-} ]]; then
  truncate -s 10 "$2"
fi
echo download >> "$fixture/log"
MOCK
cat > "$fixture/sudo" <<'MOCK'
#!/bin/bash
exec "$@"
MOCK
cat > "$fixture/apt-get" <<'MOCK'
#!/bin/bash
set -eu
[[ $1 == --no-remove && $2 == install ]]
cmp "$3" "$fixture/test.deb"
echo install >> "$fixture/log"
MOCK
chmod +x "$fixture"/{curl,dpkg-query,sudo,apt-get}
export PATH="$fixture:$PATH"
run_case() {
  : > "$fixture/log"
  local_version=$1 ./install_wechat.sh "$2"
  [[ $(paste -sd, "$fixture/log") == "$3" ]]
}
run_case 1.0 status ''
run_case 1.0 check download
run_case 2.0 update download
run_case 3.0 install download
run_case '' install download,download,install
run_case 1.0 update download,download,install
: > "$fixture/log"
if broken=1 local_version=1.0 ./install_wechat.sh 2>/dev/null; then exit 1; fi
[[ $(paste -sd, "$fixture/log") == download,download ]]
echo 'PASS'
