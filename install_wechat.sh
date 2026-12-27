#!/usr/bin/env bash
set -euo pipefail

die() {
  printf '[wechat] %s\n' "$*" >&2
  exit 1
}

action=${1:-install}
(( $# <= 1 )) || die "请运行 $0 --help 查看用法"
case "$action" in
  install|update|check|status) ;;
  help|-h|--help)
    echo "用法: $0 [install|update|check|status]"
    echo "默认安装或升级微信。check 联网检查版本，status 只查看本机版本。"
    exit 0 ;;
  *) die "未知命令 $action，请运行 $0 --help 查看用法" ;;
esac

arch=$(dpkg --print-architecture)
installed=
if info=$(dpkg-query -W -f='${db:Status-Status} ${Version}' "wechat:$arch" 2>/dev/null); then
  if [[ $info == "installed "* ]]; then
    installed=${info#* }
  fi
fi
echo "本机微信 ($arch)  ${installed:-未安装}"
[[ $action != status ]] || exit 0

case "$arch" in
  amd64) platform=x86_64 ;;
  arm64) platform=arm64 ;;
  loong64) platform=LoongArch ;;
  *) die "官网没有适用于 $arch 的 deb 包" ;;
esac
url="https://dldir1v6.qq.com/weixin/Universal/Linux/WeChatLinux_${platform}.deb"
work=$(mktemp -d /tmp/wechat.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
deb="$work/wechat.deb"

download() {
  curl -q --fail --location --proto '=https' --retry 2 --connect-timeout 15 \
    --progress-bar --output "$deb" "$@" "$url"
}

package_version() {
  [[ $(dpkg-deb -f "$deb" Package) == wechat ]] || die "微信安装包无效或包名不符"
  [[ $(dpkg-deb -f "$deb" Architecture) == "$arch" ]] || die "安装包架构不符"
  dpkg-deb -f "$deb" Version
}

# Debian 包的控制信息在数据归档之前。服务器忽略 Range 时复用完整响应。
http_code=$(download --range 0-65535 --write-out '%{http_code}')
version=$(package_version)
dpkg --validate-version "$version" || die "安装包版本无效"
echo "官网微信  $version"
if [[ -n $installed ]] && dpkg --compare-versions "$installed" ge "$version"; then
  echo "无需更新，保留本机版本。"
  exit 0
fi
echo "可安装微信 $version"
[[ $action != check ]] || exit 0

if [[ $http_code != 200 ]]; then
  download
  [[ $(package_version) == "$version" ]] || die "下载期间版本发生变化，请重新运行"
fi
dpkg-deb --contents "$deb" >/dev/null || die "安装包不完整或损坏"
chmod 711 "$work"
chmod 644 "$deb"
root=()
if (( EUID != 0 )); then
  root=(sudo)
fi
"${root[@]}" apt-get --no-remove install "$deb"
