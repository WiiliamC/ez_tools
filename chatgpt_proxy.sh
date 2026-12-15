#!/usr/bin/env bash
set -euo pipefail

if [[ ${1:-} == '-h' || ${1:-} == '--help' ]]; then
    echo "Usage: $0 [PORT] [CHATGPT_ARGS...]"
    echo "Run clashon and launch chatgpt in the background (default: Clash HTTP port or 7890)."
    exit 0
fi

requested_port=${1:-}
port=${requested_port:-7890}
if (( $# > 0 )); then
    shift
fi

if [[ ! $port =~ ^[0-9]{1,5}$ ]]; then
    echo "Error: port must be an integer from 1 to 65535." >&2
    exit 1
fi
port=$((10#$port))
if (( port < 1 || port > 65535 )); then
    echo "Error: port must be an integer from 1 to 65535." >&2
    exit 1
fi

if ! command -v chatgpt >/dev/null 2>&1; then
    echo "Error: chatgpt command not found." >&2
    exit 1
fi

start_clash_proxy() {
    # Keep clashctl's non-strict shell settings local to this function.
    local -
    set +eu +o pipefail
    # shellcheck disable=SC1091
    source "$HOME/clashctl/scripts/cmd/clashctl.sh" || return 1
    unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY
    clashon
}

start_clash_proxy
if [[ -z $requested_port && ${http_proxy:-} =~ :([0-9]{1,5})/?$ ]]; then
    port=${BASH_REMATCH[1]}
fi

if [[ ${XDG_SESSION_TYPE:-} == wayland || ( -z ${XDG_SESSION_TYPE:-} && -n ${WAYLAND_DISPLAY:-} ) ]]; then
    use_wayland=true
    for arg in "$@"; do
        case $arg in
            --ozone-platform|--ozone-platform=*) use_wayland=false; break ;;
            --) break ;;
        esac
    done
    if $use_wayland; then
        set -- --ozone-platform=wayland "$@"
    fi
fi

nohup chatgpt "--proxy-server=http://127.0.0.1:$port" "$@" </dev/null >/dev/null 2>&1 &
echo "Started chatgpt in the background (PID: $!)."
