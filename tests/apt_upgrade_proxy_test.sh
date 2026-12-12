#!/usr/bin/env bash
set -euo pipefail

script="$(dirname "$0")/../apt_upgrade_proxy.sh"
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
mkdir -p "$fixture/clashctl/scripts/cmd"
cat > "$fixture/clashctl/scripts/cmd/clashctl.sh" <<'EOF'
clashon() {
    echo on >> "$HOME/events"
    [[ $failure != proxy ]] || return 0
    export http_proxy=http://127.0.0.1:8123 https_proxy=http://127.0.0.1:8123
}
clashoff() { echo off >> "$HOME/events"; }
sudo() {
    if [[ $1 == apt-config && $2 == dump ]]; then
        case $failure in
            config) return 1 ;;
            global) echo 'Acquire::http::Proxy http://proxy.example.org:8080' ;;
            direct) echo 'Acquire::HTTPS::Proxy::mirror.example.org DIRECT' ;;
            detect) echo 'Acquire::http::Proxy-Auto-Detect /example' ;;
            legacy) echo 'Binary::apt::Acquire::https::ProxyAutoDetect /example' ;;
            same)
                echo "Acquire::http::Proxy $http_proxy/"
                echo "Acquire::https::Proxy $https_proxy"
                echo "Acquire::https::Proxy::mirror.example.org $https_proxy"
                ;;
        esac
        return 0
    fi
    [[ $1 == --preserve-env=http_proxy,https_proxy && $2 == apt ]] || return 1
    [[ $http_proxy == http://127.0.0.1:8123 && $https_proxy == "$http_proxy" ]] || return 1
    case "${*:3}" in
        '-o APT::Update::Error-Mode=any update') step=update ;;
        '--simulate upgrade') step=preview ;;
        '--yes upgrade') step=install ;;
        *) return 1 ;;
    esac
    echo "$step" >> "$HOME/events"
    [[ $failure != "$step" ]]
}
EOF

check_run() {
    local status=0
    : > "$fixture/events"
    HOME="$fixture" failure="$1" http_proxy=stale https_proxy=stale \
        "$script" <<< "$2" >/dev/null || status=$?
    [[ $status == "$3" && $(paste -sd, "$fixture/events") == "$4" ]] || {
        echo "失败：failure=$1 answer=$2 status=$status" >&2
        cat "$fixture/events" >&2
        exit 1
    }
}

check_run proxy y 1 on
for conflict in config global direct detect legacy; do
    check_run "$conflict" y 1 on
done
check_run update y 1 on,update
check_run preview y 1 on,update,preview
check_run '' '' 0 on,update,preview
check_run '' n 0 on,update,preview
check_run same y 0 on,update,preview,install
check_run '' y 0 on,update,preview,install
check_run install y 1 on,update,preview,install
echo "APT 代理升级流程测试通过"
