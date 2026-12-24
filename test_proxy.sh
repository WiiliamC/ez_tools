#!/usr/bin/env bash
set -eu

# 按 curl 的 HTTPS 代理优先级选择，避免无代理时直连误报成功。
export https_proxy="${https_proxy:-${HTTPS_PROXY:-${all_proxy:-${ALL_PROXY:-}}}}"
if [[ -z "$https_proxy" ]]; then
    echo "未设置 HTTPS_PROXY 或 ALL_PROXY（也支持小写）。" >&2
    exit 1
fi

result=$(curl -q --silent --show-error --noproxy '' --max-time 10 \
    --output /dev/null --write-out '%{http_code} %{time_total}' \
    https://www.google.com/generate_204)
read -r code seconds <<< "$result"
if [[ "$code" != 204 ]]; then
    echo "代理测试失败，Google 返回 HTTP $code，预期为 204。" >&2
    exit 1
fi
echo "代理测试成功，Google 返回 HTTP 204，耗时 ${seconds} 秒。"
