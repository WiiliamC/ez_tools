#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export fixture
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
mkdir -p "$fixture/pkg/DEBIAN"
cat > "$fixture/pkg/DEBIAN/control" <<'CONTROL'
Package: voxtype
Version: 2.0.0-1
Architecture: amd64
Maintainer: Test <test@example.org>
Description: Offline test fixture
CONTROL
dpkg-deb --build "$fixture/pkg" "$fixture/test.deb" >/dev/null
sha=$(sha256sum "$fixture/test.deb")
cat > "$fixture/release" <<JSON
{"tag_name":"v2.0.0","assets":[
{"name":"voxtype_2.0.0-1_amd64.deb.asc"},
{"name":"voxtype_2.0.0-1_amd64.deb","size":$(stat -c %s "$fixture/test.deb"),"digest":"sha256:${sha%% *}"}]}
JSON
cat > "$fixture/dpkg" <<'MOCK'
#!/bin/bash
if [[ $1 == --print-architecture ]]; then echo amd64; else exec /usr/bin/dpkg "$@"; fi
MOCK
cat > "$fixture/dpkg-query" <<'MOCK'
#!/bin/bash
if [[ ${!#} == wl-clipboard ]]; then
  [[ -z ${missing_clipboard:-} ]] || exit 1
  echo installed
  exit 0
fi
[[ -n ${version:-} ]] || exit 1
echo "installed $version"
MOCK
cat > "$fixture/xdg-user-dir" <<'MOCK'
#!/bin/bash
[[ $1 == DOWNLOAD && -z ${fallback:-} ]] || exit 1
echo "$fixture/我的 下载"
MOCK
cat > "$fixture/curl" <<'MOCK'
#!/bin/bash
set -eu
echo "$*" >> "$fixture/downloads"
args=" $* "
while [[ $1 != -o ]]; do shift; done
case "$3" in
  https://api.github.com/repos/peteonrails/voxtype/releases/latest) cp "$fixture/release" "$2" ;;
  https://github.com/peteonrails/voxtype/releases/download/v2.0.0/voxtype_2.0.0-1_amd64.deb)
    if [[ -n ${interrupt:-} ]]; then
      head -c 100 "$fixture/test.deb" > "$2"
      exit 18
    elif [[ $args == *" -C - "* && -s $2 ]]; then
      [[ -z ${no_range:-} ]] || exit 33
      offset=$(stat -c %s "$2")
      echo "$offset" > "$fixture/resumed"
      tail -c "+$((offset + 1))" "$fixture/test.deb" >> "$2"
    else
      cp "$fixture/test.deb" "$2"
    fi ;;

  *) exit 1 ;;
esac
MOCK
cat > "$fixture/apt-get" <<'MOCK'
#!/bin/bash
[[ ${!#} == wl-clipboard || -f ${!#} ]] || exit 1
echo "$*" >> "$fixture/installs"
MOCK
printf '%s\n' '#!/bin/bash' 'exec "$@"' > "$fixture/sudo"
chmod +x "$fixture"/{xdg-user-dir,dpkg,dpkg-query,curl,apt-get,sudo}
export PATH="$fixture:$PATH"
export HOME="$fixture/home" version='' NO_PROXY='*' HTTPS_PROXY=http://proxy.example.org:8080
script=./install_voxtype.sh
name=voxtype_2.0.0-1_amd64.deb
deb="$fixture/我的 下载/$name"
if interrupt=1 "$script" --no-proxy; then exit 1; fi
[[ ! -e $deb && ! -e $fixture/installs && $(stat -c %s "$deb.part") == 100 ]]
[[ $(grep -Fc -- '--noproxy *' "$fixture/downloads") == 2 ]]
version=1.9-1 "$script" --proxy "$HTTPS_PROXY"
[[ $(grep -Fc -- "--proxy $HTTPS_PROXY --noproxy " "$fixture/downloads") == 2 ]]
[[ $(cat "$fixture/resumed") == 100 && ! -e $deb.part ]]
cmp "$fixture/test.deb" "$deb"
"$script" --no-proxy
[[ $(grep -c 'releases/download/' "$fixture/downloads") == 2 ]]
grep -Fq 'Acquire::https::Proxy=DIRECT' "$fixture/installs"
grep -Fq "Acquire::http::Proxy=$HTTPS_PROXY" "$fixture/installs"
missing_clipboard=1 "$script" status
missing_clipboard=1 "$script" check
[[ $(wc -l < "$fixture/installs") == 2 ]]
missing_clipboard=1 version=2.0.0-1 "$script" --proxy "$HTTPS_PROXY"
grep -Fq "Acquire::https::Proxy=$HTTPS_PROXY install -y wl-clipboard" "$fixture/installs"
version=2.1.0-1 "$script"
for removed in install update; do
  if "$script" "$removed"; then exit 1; fi
done
if "$script" --proxy "$HTTPS_PROXY" --no-proxy; then exit 1; fi
[[ $(wc -l < "$fixture/downloads") == 8 ]]
mkdir -p "$HOME/Downloads"
head -c 80 "$fixture/test.deb" > "$HOME/Downloads/$name.part"
fallback=1 no_range=1 "$script"
cmp "$fixture/test.deb" "$HOME/Downloads/$name"
[[ $(grep -c -- '--progress-bar .*releases/download/' "$fixture/downloads") == 4 ]]
if grep -q -- '--progress-bar .*releases/latest' "$fixture/downloads"; then exit 1; fi
rm "$deb"
printf x | dd of="$fixture/test.deb" conv=notrunc status=none
if "$script"; then exit 1; fi
[[ $(wc -l < "$fixture/installs") == 4 && ! -e $deb.part && ! -e $deb ]]
echo 'Voxtype tests passed'
