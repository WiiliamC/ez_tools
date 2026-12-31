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
if [[ ${!#} == https://huggingface.co/* ]]; then
  echo "$*" >> "$fixture/models"
  while [[ $1 != -o ]]; do shift; done
  cp "$fixture/model" "$2"
  exit
fi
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
if [[ ${!#} == opencc ]]; then
  cp "$fixture/opencc" "$fixture/bin/opencc" || exit 1
else
  [[ ${!#} == wl-clipboard || -f ${!#} ]] || exit 1
fi
echo "$*" >> "$fixture/installs"
MOCK
cat > "$fixture/sudo" <<'MOCK'
#!/bin/bash
case "$1" in
  apt-get) exec "$@" ;;
  "$fixture/bin/voxtype")
    echo "$*" >> "$fixture/gpu"
    ln -sf voxtype-vulkan "$1" ;;
  *) exit 1 ;;
esac
MOCK
cat > "$fixture/systemctl" <<'MOCK'
#!/bin/bash
echo "$*" >> "$fixture/services"
MOCK
cat > "$fixture/voxtype" <<'MOCK'
#!/bin/bash
echo "意外调用了 PATH 中的 voxtype" >&2
exit 1
MOCK
mkdir -p "$fixture/bin"
cat > "$fixture/bin/voxtype-vulkan" <<'MOCK'
#!/bin/bash
case "$*" in
  status) echo "${status:-idle}" ;;
  "info accel --json") printf '{"state":"%s","backend":"vulkan"}\n' "${accel:-gpu}" ;;
  *) exit 1 ;;
esac
MOCK
chmod +x "$fixture/bin/voxtype-vulkan"
cp "$fixture/bin/voxtype-vulkan" "$fixture/bin/voxtype"
printf '%s\n' '#!/bin/bash' 'exit 0' > "$fixture/sleep"
chmod +x "$fixture/sleep"
chmod +x "$fixture"/{systemctl,voxtype,xdg-user-dir,dpkg,dpkg-query,curl,apt-get,sudo}
export PATH="$fixture:$PATH"
export HOME="$fixture/home" version='' NO_PROXY='*' HTTPS_PROXY=http://proxy.example.org:8080
mkdir -p "$HOME/.local/bin"
cat > "$fixture/opencc" <<'MOCK'
#!/bin/bash
[[ $* == '-c t2s.json' ]] || exit 1
sed 's/語音輸入/语音输入/g'
MOCK
chmod +x "$fixture/opencc"
cp "$fixture/opencc" "$HOME/.local/bin/opencc"
export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
config="$XDG_CONFIG_HOME/voxtype/config.toml"
model=Qwen3-ASR-1.7B-Q8_0.gguf
assert_qwen() {
  python3 - "$config" "$model" <<'CHECK'
import sys, tomllib
with open(sys.argv[1], "rb") as f:
    d = tomllib.load(f)
assert d["engine"] == "gguf"
g = d["gguf"]
assert g["model"] == sys.argv[2] and g["architecture"] == "qwen3_asr"
assert g["language"] == "zh" and g["gguf_backend"] == "vulkan"
assert g["streaming"] is False and g["on_demand_loading"] is False
assert d["output"]["mode"] == "clipboard" and d["output"]["auto_submit"] is False
CHECK
}
assert_post_process() {
  python3 - "$config" "$1" <<'CHECK'
import shlex, sys, tomllib
with open(sys.argv[1], "rb") as f:
    post = tomllib.load(f)["output"]["post_process"]
assert shlex.split(post.pop("command")) == [sys.argv[2], "-c", "t2s.json"]
assert post == {"backend": "command", "timeout_ms": 3000, "edit_list": False}
CHECK
}
printf test > "$fixture/model"
model_sha=$(sha256sum "$fixture/model")
script="$fixture/install_voxtype.sh"
sed -e "s/^model_sha=.*/model_sha=${model_sha%% *}/" -e 's/^model_size=.*/model_size=4/' \
    -e 's|^opencc_bin=/usr/bin/opencc$|opencc_bin="$fixture/bin/opencc"|' \
    -e 's|^voxtype_bin=/usr/bin/voxtype$|voxtype_bin="$fixture/bin/voxtype"|' install_voxtype.sh > "$script"
grep -Fxq 'opencc_bin="$fixture/bin/opencc"' "$script"
grep -Fxq 'voxtype_bin="$fixture/bin/voxtype"' "$script"
chmod +x "$script"
name=voxtype_2.0.0-1_amd64.deb
deb="$fixture/我的 下载/$name"
if interrupt=1 "$script" --no-proxy; then exit 1; fi
[[ ! -e $deb && ! -e $fixture/installs && $(stat -c %s "$deb.part") == 100 ]]
[[ $(grep -Fc -- '--noproxy *' "$fixture/downloads") == 2 ]]
version=1.9-1 "$script" --proxy "$HTTPS_PROXY"
[[ $(grep -Fc -- "--proxy $HTTPS_PROXY --noproxy " "$fixture/downloads") == 2 ]]
[[ $(cat "$fixture/resumed") == 100 && ! -e $deb.part ]]
cmp "$fixture/test.deb" "$deb"
grep -Fq -- "--proxy $HTTPS_PROXY" "$fixture/models"
grep -Eq "https://huggingface[.]co/handy-computer/Qwen3-ASR-1[.]7B-gguf/resolve/[0-9a-f]{40}/$model$" "$fixture/models"
cmp "$fixture/model" "$XDG_DATA_HOME/voxtype/models/$model"
assert_qwen
grep -Fq 'setup gpu --enable' "$fixture/gpu"
grep -Fq 'enable voxtype.service' "$fixture/services"
grep -Fq 'restart voxtype.service' "$fixture/services"
grep -q 'key = "LEFTSHIFT"' "$config"
grep -Fxq 'smart_auto_submit = false' "$config"
assert_post_process "$HOME/.local/bin/opencc"
cp "$config" "$fixture/defaults"
"$script" --no-proxy
[[ $(grep -c 'releases/download/' "$fixture/downloads") == 2 ]]
grep -Fq 'Acquire::https::Proxy=DIRECT' "$fixture/installs"
grep -Fq "Acquire::http::Proxy=$HTTPS_PROXY" "$fixture/installs"
cmp "$fixture/defaults" "$config"
[[ $(wc -l < "$fixture/gpu") == 1 ]]
[[ $(wc -l < "$fixture/models") == 1 ]]
cat > "$config" <<'TOML'
# keep me
engine = "whisper"
[dictation]
source = "cloud"
local_engine = "whisper"
cloud_engine = "deepgram"
[gguf]
model = "Qwen3-ASR-0.6B-Q8_0.gguf"
language = "en"
gguf_backend = "cpu"
threads = 3
streaming = true
on_demand_loading = true
[hotkey]
key = "F9"
[whisper]
model = "large-v3-turbo"
runtime = "native"
language = "en"
threads = 4
streaming = true
initial_prompt = "example"
[output]
mode = "type"
[output.post_process]
backend = "ollama"
command = "old-command"
edit_list = true
timeout_ms = 9000
[text]
smart_auto_submit = true
spoken_punctuation = true
TOML
cp "$config" "$fixture/original"
# 用户级 OpenCC 输出正确但退出失败时，仍应安装并使用系统版本。
echo 'exit 1' >> "$HOME/.local/bin/opencc"
cp "$fixture/services" "$fixture/before"
missing_clipboard=1 "$script" status
missing_clipboard=1 "$script" check
cmp "$fixture/before" "$fixture/services"
cmp "$fixture/original" "$config"
[[ $(wc -l < "$fixture/installs") == 2 ]]
missing_clipboard=1 version=2.0.0-1 "$script" --proxy "$HTTPS_PROXY"
grep -Fq "Acquire::https::Proxy=$HTTPS_PROXY install -y wl-clipboard" "$fixture/installs"
grep -Fq "Acquire::https::Proxy=$HTTPS_PROXY install -y opencc" "$fixture/installs"
cmp "$fixture/original" "$config".bak-*
grep -q '^# keep me' "$config"
assert_post_process "$fixture/bin/opencc"
assert_qwen
python3 - "$config" "$fixture/original" <<'CHECK'
import tomllib, sys
with open(sys.argv[1], "rb") as f:
    d = tomllib.load(f)
with open(sys.argv[2], "rb") as f:
    original = tomllib.load(f)
assert d["hotkey"]["key"] == "F9"
assert d["dictation"] == {"source": "local", "local_engine": "gguf", "cloud_engine": "deepgram"}
assert d["gguf"]["threads"] == 3
assert d["whisper"] == original["whisper"]
assert d["text"]["smart_auto_submit"] is False and d["text"]["spoken_punctuation"] is True
CHECK
version=2.1.0-1 "$script"
cmp "$fixture/original" "$config".bak-*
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
[[ $(wc -l < "$fixture/installs") == 5 && ! -e $deb.part && ! -e $deb ]]
cp "$fixture/services" "$fixture/before"
if version=2.0.0-1 status=recording "$script"; then exit 1; fi
if tail -n +$(( $(wc -l < "$fixture/before") + 1 )) "$fixture/services" | grep -q restart; then exit 1; fi
if version=2.0.0-1 accel=cpu-fallback "$script" 2>"$fixture/error"; then exit 1; fi
grep -q '未确认 Vulkan' "$fixture/error"
echo '[invalid' > "$config"
if version=2.0.0-1 "$script" 2>/dev/null; then exit 1; fi
grep -Fxq '[invalid' "$config"
echo 'Voxtype tests passed'
