#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'HELP'
用法：./install_voxtype.sh [check|status] [--proxy URL | --no-proxy]
直接运行会自动补装 wl-clipboard，并安装或升级 Voxtype，不降级。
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

root=()
if (( EUID != 0 )); then root=(sudo); fi
if [[ -z $action && $(dpkg-query -W -f='${db:Status-Status}' wl-clipboard 2>/dev/null) != installed ]]; then
  echo "正在安装 Wayland 剪贴板依赖 wl-clipboard"
  "${root[@]}" apt-get "${apt_args[@]}" install -y wl-clipboard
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
if [[ -n $installed ]] && dpkg --compare-versions "$installed" ge "$version"; then
  echo "无需升级"
  exit 0
fi
[[ $action != check ]] || exit 0

download_dir=$(xdg-user-dir DOWNLOAD 2>/dev/null) || download_dir=
[[ $download_dir == /* ]] || download_dir=$HOME/Downloads
mkdir -p -- "$download_dir"
cached=$download_dir/$filename
part=$cached.part
url=$repo/releases/download/$tag/$filename

verified() {
  [[ -f $1 && $(stat -c %s -- "$1") == "$size" ]] &&
    [[ $(sha256sum < "$1") == "$sha  -" ]]
}

for path in "$cached" "$part"; do
  [[ ! -L $path && ( ! -e $path || -f $path ) ]] || die "下载路径异常：$path"
done
if verified "$cached"; then
  echo "复用已校验的安装包：$cached"
else
  if [[ ! -f $part || $(stat -c %s -- "$part") -lt $size ]]; then
    echo "下载或续传至 $part"
    curl_args+=(--progress-bar)
    curl "${curl_args[@]}" -C - -o "$part" "$url" || {
      rc=$?
      if (( rc != 33 )); then exit "$rc"; fi
      echo "服务器不支持续传，重新下载"
      curl "${curl_args[@]}" -o "$part" "$url"
    }
  fi
  if ! verified "$part"; then
    rm -f -- "$part"
    die "安装包校验失败，已清除损坏的分片，请重试"
  fi
  mv -fT -- "$part" "$cached"
fi

# 避免为 _apt 放宽用户下载目录的访问权限。
deb=$tmp/$filename
cp --reflink=auto -- "$cached" "$deb"
verified "$deb" || die "安装副本校验失败"
[[ $(dpkg-deb -f "$deb" Package) == voxtype &&
   $(dpkg-deb -f "$deb" Architecture) == "$arch" &&
   $(dpkg-deb -f "$deb" Version) == "$version" ]] || die "安装包信息不匹配"

# 允许 APT 的 _apt 用户读取已验证的包。
chmod 711 "$tmp"
chmod 644 "$deb"
"${root[@]}" apt-get "${apt_args[@]}" install "$deb"
