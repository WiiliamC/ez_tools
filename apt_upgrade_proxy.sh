#!/usr/bin/env bash

# clashctl 的函数依赖宽松的 Bash 选项，逐步检查返回值。
if (( EUID == 0 )); then
    echo "请用普通用户运行脚本，APT 操作会自动调用 sudo。" >&2
    exit 1
fi

clashctl_script="$HOME/clashctl/scripts/cmd/clashctl.sh"
# shellcheck disable=SC1090
source "$clashctl_script" || exit 1
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY
clashon || exit 1
if [[ -z $http_proxy || -z $https_proxy ]]; then
    echo "clashon 未设置 HTTP/HTTPS 代理，请检查 clashproxy 状态。" >&2
    exit 1
fi

# APT 的显式代理优先于环境变量，同时检查 apt 专属配置。
check_apt_proxy() {
    local config key value expected
    config=$(sudo apt-config dump --no-empty --format '%f %v%n' \
        Acquire::http Acquire::https Binary::apt::Acquire::http Binary::apt::Acquire::https) || return 1
    while read -r key value; do
        key=${key,,}
        case ${key#binary::apt::} in
            acquire::http::proxy|acquire::http::proxy::*) expected=$http_proxy ;;
            acquire::https::proxy|acquire::https::proxy::*) expected=$https_proxy ;;
            acquire::*::proxy-auto-detect|acquire::*::proxyautodetect) return 1 ;;
            *) continue ;;
        esac
        [[ ${value%/} == "${expected%/}" ]] || return 1
    done <<< "$config"
}

if ! check_apt_proxy; then
    echo "无法确认 APT 使用 Clash，请检查 APT 代理配置及自动代理规则。" >&2
    exit 1
fi

# 仅向 APT 传递本次代理，不把可能含有凭据的地址放进命令行。
run_proxy_apt() {
    sudo --preserve-env=http_proxy,https_proxy apt "$@"
}

run_proxy_apt -o APT::Update::Error-Mode=any update || exit 1
run_proxy_apt --simulate upgrade || exit 1

printf '下载并安装以上升级？输入 y 确认，其他输入取消 [y/N] '
if ! IFS= read -r answer || [[ $answer != y ]]; then
    echo "已取消升级。"
    exit 0
fi
run_proxy_apt --yes upgrade
