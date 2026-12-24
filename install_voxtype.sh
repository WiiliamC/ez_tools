#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'HELP'
用法：./install_voxtype.sh [check|status] [--proxy URL | --no-proxy]
直接运行会安装或升级 Voxtype，配置中文 Whisper、OpenCC 繁转简、Vulkan、剪贴板及用户服务。
即使已是最新版也会应用配置。请以桌面用户运行。
  check             只查询本机和上游版本
  status            只查询本机 Debian 包版本
  --proxy URL       指定无凭据的 HTTP、HTTPS 或 SOCKS5H 代理
  --no-proxy        直连下载
默认沿用 curl 的代理环境变量和 APT 自身设置。
安装包保存在系统下载目录（回退到 ~/Downloads），中断后重新运行可续传。
HELP
}

die() { echo "install_voxtype: $*" >&2; exit 1; }

action=
proxy=
while (( $# )); do
  case "$1" in
    check|status)
      [[ -z $action ]] || die "只能指定一个操作"
      action=$1 ;;
    --proxy|--no-proxy)
      [[ -z $proxy ]] || die "只能指定一种代理模式"
      if [[ $1 == --proxy ]]; then
        [[ ${2:-} =~ ^(https?|socks5h)://[^/@[:space:]]+/?$ ]] || die "请提供不含凭据的代理 URL"
        proxy=$2
        shift
      else
        proxy=DIRECT
      fi ;;
    -h|--help|help) usage; exit 0 ;;
    *) die "未知参数，请查看 --help" ;;
  esac
  shift
done

for cmd in dpkg dpkg-query; do
  command -v "$cmd" >/dev/null || die "需要 Debian/Ubuntu 的 $cmd"
done
arch=$(dpkg --print-architecture)
installed=$(dpkg-query -W -f='${db:Status-Status} ${Version}' "voxtype:$arch" 2>/dev/null || true)
if [[ $installed == 'installed '* ]]; then
  installed=${installed#installed }
else
  installed=
fi
echo "本机 voxtype ($arch)：${installed:-未安装}"
[[ $action != status ]] || exit 0

curl_args=(-q -fL --proto '=https' --retry 2 --connect-timeout 15)
apt_args=()
if [[ -n $proxy ]]; then
  unset no_proxy NO_PROXY
  if [[ $proxy == DIRECT ]]; then
    curl_args+=(--noproxy '*')
  else
    curl_args+=(--proxy "$proxy" --noproxy '')
  fi
  apt_args+=(-o "Acquire::http::Proxy=$proxy" -o "Acquire::https::Proxy=$proxy")
fi

opencc_bin=/usr/bin/opencc
opencc_works() {
  local converted
  [[ -x $1 ]] || return 1
  converted=$(printf '語音輸入 GPU' | "$1" -c t2s.json) || return 1
  [[ $converted == '语音输入 GPU' ]]
}

if [[ -z $action ]]; then
  (( EUID != 0 )) || die "请以桌面用户运行，系统安装步骤会调用 sudo"
  python3 -c 'import tomllib' 2>/dev/null || die "配置 Voxtype 需要 Python 3.11+"
  systemctl --user show --property=Version >/dev/null || die "无法连接用户 systemd"
  if [[ $(dpkg-query -W -f='${db:Status-Status}' wl-clipboard 2>/dev/null) != installed ]]; then
    echo "正在安装 Wayland 剪贴板依赖 wl-clipboard"
    sudo apt-get "${apt_args[@]}" install -y wl-clipboard
  fi
  if ! opencc_works "$opencc_bin"; then
    if opencc_works "$HOME/.local/bin/opencc"; then
      opencc_bin="$HOME/.local/bin/opencc"
    else
      echo "正在安装繁转简工具 opencc"
      sudo apt-get "${apt_args[@]}" install -y opencc
      opencc_works "$opencc_bin" || die "OpenCC 繁转简测试失败，请检查 t2s.json 和词库"
    fi
  fi
fi

repo=https://github.com/peteonrails/voxtype
tmp=$(mktemp -d /tmp/voxtype.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
curl "${curl_args[@]}" -sS -o "$tmp/release.json" https://api.github.com/repos/peteonrails/voxtype/releases/latest
metadata=$(python3 - "$tmp/release.json" "$arch" <<'PY'
import json, re, sys

with open(sys.argv[1]) as f:
    release = json.load(f)
tag = release["tag_name"]
if not re.fullmatch(r"v?\d+(?:\.\d+)+", tag):
    sys.exit("无法识别 Voxtype 发布标签")
pattern = rf"voxtype_({re.escape(tag.lstrip('v'))}(?:-\d+)?)_{re.escape(sys.argv[2])}\.deb"
matches = [(m, a) for a in release["assets"] if (m := re.fullmatch(pattern, a["name"]))]
if len(matches) != 1:
    sys.exit(f"{tag} 未找到唯一匹配的 {sys.argv[2]} 安装包")
match, asset = matches[0]
digest = asset.get("digest") or ""
if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
    sys.exit("缺少有效的 SHA-256 校验值")
size = asset["size"]
if not isinstance(size, int) or size <= 0:
    sys.exit("无效的安装包大小")
print(tag, match[0], match[1], digest[7:], size)
PY
)
read -r tag filename version sha size <<< "$metadata"
echo "最新稳定版：$version"
upgrade=true
if [[ -n $installed ]] && dpkg --compare-versions "$installed" ge "$version"; then
  echo "无需升级"
  upgrade=false
fi
[[ $action != check ]] || exit 0

verified() {
  local sha=$2 size=$3
  [[ -f $1 && $(stat -c %s -- "$1") == "$size" ]] &&
    [[ $(sha256sum < "$1") == "$sha  -" ]]
}

download_verified() {
  local cached=$1 url=$2 sha=$3 size=$4 part=$1.part path rc
  local -a args=("${curl_args[@]}" --progress-bar)
  mkdir -p -- "$(dirname "$cached")"
  for path in "$cached" "$part"; do
    [[ ! -L $path && ( ! -e $path || -f $path ) ]] || die "下载路径异常：$path"
  done
  if verified "$cached" "$sha" "$size"; then
    echo "复用已校验的文件：$cached"
  else
    if [[ ! -f $part || $(stat -c %s -- "$part") -lt $size ]]; then
      echo "下载或续传至 $part"
      curl "${args[@]}" -C - -o "$part" "$url" || {
        rc=$?
        if (( rc != 33 )); then exit "$rc"; fi
        echo "服务器不支持续传，重新下载"
        curl "${args[@]}" -o "$part" "$url"
      }
    fi
    if ! verified "$part" "$sha" "$size"; then
      rm -f -- "$part"
      die "文件校验失败，已清除损坏的分片，请重试"
    fi
    mv -fT -- "$part" "$cached"
  fi
}

if $upgrade; then
  download_dir=$(xdg-user-dir DOWNLOAD 2>/dev/null) || download_dir=
  [[ $download_dir == /* ]] || download_dir=$HOME/Downloads
  cached=$download_dir/$filename
  download_verified "$cached" "$repo/releases/download/$tag/$filename" "$sha" "$size"
  # 避免为 _apt 放宽用户下载目录的访问权限。
  deb=$tmp/$filename
  cp --reflink=auto -- "$cached" "$deb"
  verified "$deb" "$sha" "$size" || die "安装副本校验失败"
  [[ $(dpkg-deb -f "$deb" Package) == voxtype &&
     $(dpkg-deb -f "$deb" Architecture) == "$arch" &&
     $(dpkg-deb -f "$deb" Version) == "$version" ]] || die "安装包信息不匹配"

  # 允许 APT 的 _apt 用户读取已验证的包。
  chmod 711 "$tmp"
  chmod 644 "$deb"
  sudo apt-get "${apt_args[@]}" install -y "$deb"
fi

model=ggml-large-v3-turbo.bin
model_sha=1fc70f774d38eb169993ac391eea357ef47c88757ef72ee5943879b7e8e2bc69
model_size=1624555275
download_verified "${XDG_DATA_HOME:-$HOME/.local/share}/voxtype/models/$model" \
  "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$model" "$model_sha" "$model_size"

# 与 Debian 用户服务的 ExecStart 保持一致，避免 PATH 中的其他版本干扰。
voxtype_bin=/usr/bin/voxtype
if systemctl --user is-active --quiet voxtype.service; then
  [[ $("$voxtype_bin" status) == idle ]] || die "Voxtype 正在使用或尚未就绪，请空闲后重试"
fi

config=${XDG_CONFIG_HOME:-$HOME/.config}/voxtype/config.toml
python3 - "$config" "$opencc_bin" <<'PY'
import json, os, shlex, sys, tempfile, tomllib
from pathlib import Path

path = Path(sys.argv[1])
if path.is_symlink():
    sys.exit("配置是符号链接，请先确认目标文件")
path.parent.mkdir(parents=True, exist_ok=True)
original = path.read_bytes() if path.exists() else b""
raw = original.decode()
try:
    expected = tomllib.loads(raw)
except tomllib.TOMLDecodeError as error:
    sys.exit(f"原配置 TOML 无效，未覆盖：{error}")
settings = {
    "": {"engine": "whisper"},
    "whisper": {
        "runtime": "legacy", "mode": "local", "model": "large-v3-turbo",
        "language": "zh", "translate": False, "streaming": False, "flash_attention": False,
        "on_demand_loading": False, "gpu_isolation": False,
        "initial_prompt": "简体中文，English，Python，GitHub，GPU，API，Voxtype。",
    },
    "output": {"mode": "clipboard", "fallback_to_clipboard": True, "auto_submit": False},
    "output.post_process": {
        "backend": "command", "command": shlex.join([sys.argv[2], "-c", "t2s.json"]),
        "timeout_ms": 3000, "edit_list": False,
    },
    "text": {"smart_auto_submit": False},
}
if "dictation" in expected:
    settings["dictation"] = {"source": "local", "local_engine": "whisper"}
if "hotkey" not in expected:
    settings["hotkey"] = {"enabled": True, "mode": "push_to_talk",
                          "key": "LEFTSHIFT", "modifiers": ["LEFTALT"]}
if not original:
    settings["output.notification"] = {"on_recording_start": False, "on_recording_stop": False,
                                       "on_transcription": True, "show_engine_icon": False}
    settings["text"]["spoken_punctuation"] = False
    settings["audio"] = {"device": "default", "sample_rate": 16000, "max_duration_secs": 60}

# 只更新普通表中的单行键值。比较完整解析结果，遇到不支持的布局绝不覆盖。
lines = raw.splitlines(keepends=True)
for section, values in settings.items():
    table = expected
    for name in section.split(".") if section else []:
        table = table.setdefault(name, {})
    changes = {k: f"{k} = {json.dumps(v, ensure_ascii=False)}\n" for k, v in values.items()
               if type(table.get(k)) is not type(v) or table[k] != v}
    table.update(values)
    if not changes:
        continue
    start = 0
    if section:
        header = f"[{section}]"
        for i, line in enumerate(lines):
            if line.split("#", 1)[0].strip() == header:
                start = i + 1
                break
        else:
            lines.append(f"\n{header}\n")
            start = len(lines)
        if not lines[start - 1].endswith("\n"):
            lines[start - 1] += "\n"
    for i in range(start, len(lines)):
        if lines[i].lstrip().startswith("["):
            break
        key = lines[i].partition("=")[0].strip()
        if key in changes:
            lines[i] = changes.pop(key)
    if changes:
        lines.insert(start, "".join(changes.values()))

updated = "".join(lines).encode()
if updated == original:
    print("Voxtype 配置已匹配")
    sys.exit()
try:
    valid = tomllib.loads(updated.decode()) == expected
except tomllib.TOMLDecodeError:
    valid = False
if not valid:
    sys.exit("无法安全更新此 TOML 布局，未覆盖原配置")
if path.exists():
    if path.read_bytes() != original:
        sys.exit("配置在更新期间发生变化，请重试")
    with tempfile.NamedTemporaryFile(dir=path.parent, prefix="config.toml.bak-", delete=False) as backup:
        backup.write(original)
        print("原配置备份：", backup.name)
with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
    out.write(updated)
os.replace(out.name, path)
print("已配置本地 Whisper 和剪贴板输出")
PY

# Debian 包通过系统级符号链接选择后端。不要反复清除 GPU 崩溃保护。
if [[ $(readlink -f "$voxtype_bin") != */voxtype-vulkan ]]; then
  sudo "$voxtype_bin" setup gpu --enable || die "无法启用 Vulkan，请检查显卡驱动和 Voxtype 后端"
fi
systemctl --user daemon-reload
systemctl --user enable voxtype.service
systemctl --user restart voxtype.service
gpu_ready() {
  local report
  report=$("$voxtype_bin" info accel --json) || return 1
  python3 -c '
import json, sys
info = json.load(sys.stdin)
sys.exit(0 if info["state"] == "gpu" and info["backend"] == "vulkan" else 1)
' <<< "$report"
}
for attempt in {1..30}; do
  if systemctl --user is-active --quiet voxtype.service && gpu_ready; then
    echo "Voxtype 已启动，Vulkan GPU 加速已生效"
    break
  fi
  (( attempt < 30 )) || die "未确认 Vulkan 加速，请检查 voxtype info accel 和 journalctl --user -u voxtype"
  sleep 1
done
if ! id -nG | grep -qw input; then
  echo "提示：如果内置热键无效，请检查输入设备权限，或在桌面快捷键绑定 voxtype record toggle。" >&2
fi
