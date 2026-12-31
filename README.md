# ez_tools

A collection of utility tools for Linux systems.

## install_wechat.sh

在 Ubuntu / Debian 上从[微信 Linux 官网](https://linux.weixin.qq.com/)安装或更新微信。需要 curl、dpkg 和 APT。支持 amd64、arm64 和 loong64。

```bash
./install_wechat.sh status  # 只查看本机版本
./install_wechat.sh check   # 联网比较版本，不安装
./install_wechat.sh         # 首次安装或更新，也可使用 update 命令
```

更新前请从托盘退出微信。脚本优先读取官方 deb 包头，若服务器忽略范围请求则下载完整包。本机版本相同或更高时跳过安装。安装前检查包名、架构、版本和归档可读性，仅在调用 APT 安装时使用 sudo。离线测试可运行 `bash tests/install_wechat_test.sh`。

## install_voxtype.sh

在 Debian/Ubuntu 桌面上安装或更新 [Voxtype](https://github.com/peteonrails/voxtype/releases/latest)，并配置 Qwen3-ASR 1.7B 本地中文听写。
需要 Bash、curl、Python 3.11+、APT、systemd 用户会话及支持 Vulkan 的 GPU 和驱动。
Voxtype 1.4.0 的 x86-64 Vulkan 后端还要求 CPU 支持 AVX2。
官方最新稳定版须提供本机架构的 `.deb` 包。请以桌面用户运行，脚本在安装系统包和切换系统后端时调用 sudo。

```bash
./install_voxtype.sh                              # 沿用 curl 代理环境变量和 APT 自身设置
./install_voxtype.sh --no-proxy                   # 直连
./install_voxtype.sh --proxy http://127.0.0.1:7890
./install_voxtype.sh check                        # 联网查版本，不下载安装包
./install_voxtype.sh status                       # 只查本机 Debian 包
```

**直接运行会应用配置并重启用户服务，即使 Voxtype 已是最新版。** `check` 和 `status` 只读。

- 补装 Wayland 剪贴板依赖 `wl-clipboard`，只在需要时下载安装或升级 Voxtype，不降级。
- 依次测试系统和 `~/.local/bin` 下的 OpenCC，均不可用时通过 APT 安装 `opencc`。
  将现有听写后处理命令替换为 OpenCC（`t2s.json`），写入剪贴板前将繁体转为简体。
  转换失败或超过 3 秒时，Voxtype 会输出原文。
- 从 Hugging Face 下载 `Qwen3-ASR-1.7B-Q8_0.gguf`（约 2.19 GB）并校验大小和 SHA-256，存放在
  `${XDG_DATA_HOME:-$HOME/.local/share}/voxtype/models/`，校验通过的已有模型直接复用。
- 更新 `${XDG_CONFIG_HOME:-$HOME/.config}/voxtype/config.toml`，有变化时先在同目录备份原文件。
  新装和升级均选择本地 GGUF 引擎（`architecture = "qwen3_asr"`、`language = "zh"`、`gguf_backend = "vulkan"`），
  常驻加载模型，关闭流式识别，使用剪贴板输出并关闭自动提交。已有的 Whisper 模型和配置会保留。
- 保留已有的 `[hotkey]`。缺少该节时默认按住左 Alt + 左 Shift 说话，松开后将文字写入剪贴板。
  内置热键需要输入设备读取权限，脚本不会自动加入 `input` 组。也可在桌面快捷键中绑定 `voxtype record toggle`。
- 必要时通过 `sudo /usr/bin/voxtype setup gpu --enable` 切换系统级 Vulkan 后端（影响其他用户）。
  启用并重启 `voxtype.service` 用户服务，验证实际 GPU 加速状态。不会重置 GPU 崩溃保护。
  如验证失败，请查看 `voxtype info accel` 和 `journalctl --user -u voxtype`。

安装包默认保存在系统下载目录（`xdg-user-dir DOWNLOAD`，不可用时使用 `~/Downloads`）。
下载和续传时默认显示进度条。中断后保留 `.deb.part`，重新运行即可续传同一版本，也可以切换代理或直连。
若服务器拒绝续传，脚本会从头下载。校验通过的 `.deb` 会保留，重试安装时自动复用。
脚本会校验 GitHub 提供的 SHA-256、包名、版本及架构，再调用 sudo apt-get 安装。
显式代理或直连选项同时应用于发布查询、包下载和本次 APT 的通用 HTTP/HTTPS 代理设置。
代理 URL 支持 `http://`、`https://` 和 `socks5h://`，请勿包含凭据。
模型下载同样支持代理、直连、进度显示和断点续传。离线测试可运行 `bash tests/install_voxtype_test.sh`。

## install_android_sdk.sh

为 **Ubuntu 24.04 x86_64** 准备 Android 命令行开发环境。
脚本只安装开发工具，不下载第三方 SDK、示例或项目，也不修改或构建业务代码。
以普通用户在本工具仓库目录运行，仅安装 APT 依赖时会调用 `sudo`：

```bash
./install_android_sdk.sh
# 阅读并同意 Android SDK 许可后，也可选择自动接受：
# ./install_android_sdk.sh --accept-licenses
source "$HOME/Android/dev/env.sh"
```

默认安装到 `$HOME/Android/dev`，可用 `--prefix /opt/example/android-dev`
指定当前用户可写的独立目录（必须在 Git 仓库外）。需要系统已提供 Bash、Git、
`flock`、`realpath` 和 sudo；APT 源需包含 Ubuntu `universe`。

系统依赖已安装时，可用 `--skip-system-packages` 跳过 APT；脚本会逐项检查依赖，缺失时退出。

安装内容：OpenJDK 11 和 17、Android Command-line Tools 12.0、API 33、
Build Tools 30.0.3、最新稳定版 Platform Tools / ADB、Gradle 7.4。
这组固定版本用于兼容较旧的 Android 项目，并非最新 Android 工具链。
环境文件默认使用 Java 11，SDK Manager 启动脚本独立使用 Java 17。
项目需要其他版本时，按项目要求选择 JDK，并通过 `sdkmanager` 补充平台和构建工具；
项目已有完整 Gradle Wrapper 时优先使用项目的 `./gradlew`。
Android Studio、模拟器和 NDK 不在安装范围内。

工具 ZIP 使用 Google HTTPS 元数据中的校验值验证，Gradle ZIP 从华为云镜像下载，使用 Gradle 官方站点的 SHA-256 验证。
安装最后检查 Java/Gradle、ADB、SDK Manager 是否能启动，以及平台和构建工具文件
是否存在；不执行任何项目构建。可重复运行，复用已安装的工具。
脚本不修改 `.bashrc`；每个开发终端需先 source 环境文件。
不要手动移动安装目录，否则路径配置需要重新生成。

```bash
source "$HOME/Android/dev/env.sh"
java -version
gradle --version
sdkmanager --list_installed
adb devices
```

若使用已有 Android Studio，将 SDK 路径指向 `$HOME/Android/dev/sdk`，
并根据项目要求选择 Gradle JDK。手机需开启 USB 调试并确认授权；Ubuntu 的
USB 规则由 `android-sdk-platform-tools-common` 提供。遇到设备权限问题时，
检查 `plugdev` 组并重新登录、插拔设备。

下载缓存保存在安装目录的 `downloads/`，未完成文件以 `.part` 结尾。
中断后用相同 `--prefix` 重跑可续传，下载完成且校验通过的安装包会复用。
已取消单次下载 30 分钟总时限；连接超时或连续 120 秒低于 1 KB/s 会触发重试，
最多尝试三次后退出并保留部分文件。校验失败会删除损坏安装包，下次重新下载。
这些缓存/续传规则适用于脚本用 curl 下载的文件；SDK 组件由 SDK Manager 自行管理。

网络需能访问 Google、华为云和 Gradle 官方校验文件地址。
Google 命令行工具下载沿用 curl 的 `HTTPS_PROXY` 配置；SDK Manager 通过
`--sdk-proxy HOST PORT` 单独指定 HTTP 代理，例如（端口需替换为实际代理端口）：

```bash
HTTPS_PROXY=http://127.0.0.1:8080 ./install_android_sdk.sh --sdk-proxy 127.0.0.1 8080
```

SDK Manager 代理会写入生成的启动脚本，后续运行 `sdkmanager` 时继续生效；
不带 `--sdk-proxy` 重跑安装脚本会清除该启动脚本中的代理参数。
这不会配置项目 Gradle 的 Maven 下载代理。不要将代理凭据、本地配置或构建日志提交 Git。
SDK 管理用法参考 [Android 官方文档](https://developer.android.com/tools/sdkmanager)。

离线检查（不安装软件、不联网）：`bash tests/install_android_sdk_test.sh`。

## apt_upgrade_proxy.sh

以普通用户运行 `./apt_upgrade_proxy.sh`。脚本加载
`$HOME/clashctl/scripts/cmd/clashctl.sh` 并执行 `clashon`，通过代理运行
`sudo apt update`。索引更新成功后显示模拟升级计划，只有输入小写 `y`
才下载并安装软件。回车或其他输入取消升级，Clash 继续运行。
更新前脚本会检查 APT 的 HTTP/HTTPS 代理配置。若全局或按主机设置的代理
与 Clash 不同（含 `DIRECT`）、启用了自动代理检测或无法读取配置，
脚本会停止。脚本不修改 APT 配置，也不会改变当前终端的代理环境变量。

## install_clash_server.sh

在 **Ubuntu 24.04 云服务器**上安装 Shadowsocks 服务，生成 PC / 手机可用的
Clash YAML 配置和 `ss://` 导入链接。使用 Ubuntu APT 的 `shadowsocks-libev`，
加密方式为 `chacha20-ietf-poly1305`，支持 TCP / UDP，无需 Docker、域名或证书。
服务端监听 IPv4；云服务器必须有客户端可访问的公网 IPv4，或映射到服务器的公网端口。
这是基础 Shadowsocks 方案，不带 TLS 伪装；网络若屏蔽此协议，安装成功也不代表能连通。

### 安装与放行端口

在**云服务器的仓库目录**手动执行（将示例域名替换为服务器真实公网 IPv4 或 DNS 名称）：

```bash
sudo ./install_clash_server.sh install --server proxy.example.com
# 自定义端口（1024–65535，默认 18443）：
# sudo ./install_clash_server.sh install --server proxy.example.com --port 23456
./install_clash_server.sh status
```

仅支持 Ubuntu 24.04 + systemd，需要已有 `python3`、`iproute2` 和 `flock`（util-linux）。
脚本从已配置的 Ubuntu 软件源安装包；若提示找不到包，请先启用 Ubuntu `universe`
软件源，再重试。安装创建独立的 `ez-clash-server.service` 并设置开机启动，
以 systemd 动态非特权用户运行，通过 systemd credential 读取密码。
APT 可能启动软件包自带的默认服务；本脚本不覆盖其配置，也不停止已有服务。
端口被占用时会报错退出，可换一个端口重试。

在云厂商安全组 / 防火墙中放行入站 **TCP 18443 和 UDP 18443**；自定义端口时对应替换。
服务器出站也需要允许访问目标网站及 DNS。脚本不会修改系统防火墙。
若服务器 UFW 已启用，在**云服务器任意目录**执行：

```bash
sudo ufw status
sudo ufw allow 18443/tcp
sudo ufw allow 18443/udp
```

无需为了此脚本开启 UFW；如果要自行开启，先确认 SSH 端口已获放行。

### PC 与手机连接

生成的三个文件均保存在 `/etc/ez-clash-server/`，目录权限 `0700`、文件权限 `0600`：

- `server.json`：服务端配置，含随机密码。
- `clash.yaml`：完整客户端配置，默认将进入 Clash 的流量交给 `Cloud-SS` 节点。
- `share-uri.txt`：同一节点的 `ss://` 链接，适合支持 Shadowsocks 导入的手机客户端。

在**云服务器任意目录**查看客户端配置，再通过可信渠道保存到 PC / 手机本地文件：

```bash
sudo cat /etc/ez-clash-server/clash.yaml
# 手机客户端支持 ss:// 时，可复制此链接导入：
sudo cat /etc/ez-clash-server/share-uri.txt
```

也可以在 **PC 的 Bash 终端、仓库外的私人目录**通过 SSH 保存配置，示例用户和主机需替换。
重定向使配置不回显到终端；要求该账户能通过 `sudo -n` 读取文件，否则使用上面的服务器端方法：

```bash
(umask 077; ssh admin@proxy.example.com 'sudo -n cat /etc/ez-clash-server/clash.yaml' > clash.yaml)
```

PC 上使用兼容 Clash / Mihomo YAML 的客户端，导入本地 `clash.yaml`，选中该配置与
`PROXY → Cloud-SS`，启动连接并启用“系统代理”。需要接管不遵循系统代理的程序或 UDP
流量时，使用客户端的 TUN 功能；具体权限和 DNS 接管由客户端设置。
Android 上使用兼容此配置的客户端，导入后启动并允许系统 VPN 授权。
iPhone / iPad 需确认所用客户端支持 Clash YAML；若只支持 Shadowsocks，则使用 `ss://`
链接导入同一个节点，不能假定所有 iOS 代理应用都能导入 Clash 配置。

PC 和手机可使用同一节点同时连接。配置只绑定客户端本机，不向局域网开放代理端口。
默认规则不做国内外分流，也不保证未进入代理的流量或系统 DNS 被接管；需要时在客户端
配置分流与 DNS/TUN。配置及导入链接包含密码，请勿提交 Git、公开发布或上传公开订阅转换网站。
本脚本不提供公开订阅服务。

### 运维、恢复与移除

在**云服务器任意目录**执行：

```bash
sudo systemctl restart ez-clash-server.service
sudo systemctl status ez-clash-server.service --no-pager
sudo journalctl -u ez-clash-server.service -n 50 --no-pager
sudo ss -lntu 'sport = :18443'
```

安装会拒绝覆盖已有配置，避免重跑时更换密码导致客户端失效。如果在配置生成后失败，
先根据日志修复，再执行 `sudo systemctl daemon-reload` 和
`sudo systemctl enable --now ez-clash-server.service`。脚本不自动回滚已安装的软件包或配置。
服务运行但客户端无法连接时，检查公网地址、TCP/UDP 安全组、主机防火墙和客户端密码；
再分别测试 PC 与手机蜂窝网络。配置为代理流量全走节点，可通过浏览器出口 IP 变化验证 TCP；
UDP 需客户端支持并通过实际 UDP 应用另行验证。

完全移除此脚本创建的服务和凭据（执行前保存仍需使用的配置）：

```bash
sudo systemctl disable --now ez-clash-server.service
sudo rm -f /etc/systemd/system/ez-clash-server.service
sudo systemctl daemon-reload
sudo rm -rf /etc/ez-clash-server
```

随后可重新安装生成新密码，并重新导入所有客户端。软件包和其他 Shadowsocks 服务保留；
如曾添加安全组或 UFW 放行规则，移除服务后自行删除对应规则。

离线配置测试（需要 Python 3 和 PyYAML；不安装服务或修改系统）：

```bash
bash -n install_clash_server.sh
PATH=/usr/bin:/bin bash tests/install_clash_server_test.sh
```

配置依据：[Ubuntu 24.04 软件包](https://packages.ubuntu.com/noble/shadowsocks-libev)、
[ss-server 手册](https://manpages.ubuntu.com/manpages/noble/man1/ss-server.1.html)、
[Mihomo Shadowsocks 配置](https://wiki.metacubex.one/en/config/proxies/ss/)。

## chatgpt_proxy.sh

Load `$HOME/clashctl/scripts/cmd/clashctl.sh`, run `clashon`, and launch
`chatgpt` in the background using Clash's local HTTP port (fallback `7890`).
Clash stays running. The optional first argument overrides the port. Remaining arguments are passed to
`chatgpt`. The script prints the process ID and returns immediately. Closing the
terminal does not stop the process; its output is discarded.

```bash
./chatgpt_proxy.sh              # Use the Clash HTTP port
./chatgpt_proxy.sh 8080         # Custom port
./chatgpt_proxy.sh 8080 --help  # Pass an argument to chatgpt
```

## system_blackbox.py / system_blackbox.sh

Records Linux system activity for investigating abrupt shutdowns. Uses Python 3
standard-library code and independent collector processes, so a stalled GPU or
hardware query does not stop other metrics from being written. No packages are
installed automatically. Intended for Ubuntu with systemd; NVIDIA telemetry
requires `nvidia-smi`, and optional disk health collection requires `smartctl`.

Defaults: **one sample per second, two local calendar days of logs** (today and
yesterday), under `/var/log/system-blackbox/`. Files are named `YYYY-MM-DD.jsonl`.
The collector writes compact JSONL, syncs the file after each sample, and syncs
the directory when creating a daily file. Directory/file permissions are
`0700`/`0600`. Actual hardware power loss can still lose the final sample.

Run privileged installation commands yourself in a terminal, from the repository:

```bash
sudo ./system_blackbox.sh install
# Customize retention, sampling interval, and dedicated log directory:
sudo ./system_blackbox.sh install --retention-days 3 --interval 1 --log-dir /var/log/system-blackbox
./system_blackbox.sh status
sudo python3 /usr/local/lib/system-blackbox/system_blackbox.py status
sudo python3 /usr/local/lib/system-blackbox/system_blackbox.py report
# Inspect this boot, without querying journal:
sudo python3 /usr/local/lib/system-blackbox/system_blackbox.py report --boot-id current --no-journal
sudo ./system_blackbox.sh uninstall
```

Installation copies the collector into `/usr/local/lib/system-blackbox`, writes
`/etc/default/system-blackbox` and a systemd unit, then enables and restarts the
service. Reinstall replaces the service configuration with supplied options and
defaults. For a custom log directory, also pass `--log-dir` to Python `status` and
`report`. Uninstall stops the service but preserves logs and configuration.
The root service is needed for restricted energy counters and process I/O;
unprivileged foreground runs work with unavailable metrics explicitly marked.

For a bounded local trial without installing a service:

```bash
python3 system_blackbox.py run --log-dir /tmp/blackbox-example --duration 60
python3 system_blackbox.py status --log-dir /tmp/blackbox-example
python3 system_blackbox.py report --log-dir /tmp/blackbox-example --boot-id current --no-journal
python3 tests/system_blackbox_test.py
```

Metrics and cadence:

| Cadence | Recorded data |
| --- | --- |
| Every sample (default 1 second) | Overall/per-core CPU usage and available frequency, load, memory/swap, PSI, physical-disk I/O rates/latency/queues, interface traffic/errors, readable hwmon temperatures/fans/power, RAPL domain power, NVIDIA GPU utilization/memory/temperature/power/clocks/active clock-event mask |
| Every 10 seconds | Union of top 10 processes by CPU, RSS, and disk I/O; PID, short process name, and metrics only |
| Every 60 seconds | Root/log-filesystem free space, optional SMART/NVMe health summaries |

Every row includes a schema version (`1`), timestamp with UTC offset, boot ID,
monotonic time, uptime, source results, scheduling lag, and the preceding
write-and-sync duration. Numeric units are in field names;
NVIDIA fields retain its query names (memory in MiB, power in W, temperature in
degrees C, clocks in MHz). CPU process percentages may exceed 100% for multiple
cores. I/O represents physical-device counters, not partitions or loop devices.
CPU power is average energy-counter change over the actual sample interval,
including single counter wraparound; it is not whole-machine wall power.

Source results carry `status`, collection time, age, and `data`. Startup and
first-difference values can be null; failed, timed-out, exited, or stale sources
are explicit. Sparse process/health payloads appear only when freshly collected;
other rows still carry their status. Hardware `unreadable` lists failed sensor
reads, absent sensors have no entries, and unsupported GPU values are null.
Data from dead workers is unavailable until service restart. A stuck worker is
not repeatedly replaced, preventing accumulation of blocked processes. The
main writer has no dependency on the completion of any particular collector.

Retention is configurable with `--retention-days N`, a positive integer. Cleanup
runs at startup, date rollover, and hourly; it only removes recognized dated
regular files older than the retained local dates. It does not follow symlinks
or remove unrelated files. After a clock rollback, future-dated files remain
until the calendar catches up, so the file count can temporarily exceed N.
Restart appends to the current date and removes an incomplete trailing line,
recording the number of recovered bytes. A lock prevents concurrent writers.
Write or sync failures exit with an error; systemd retries after five seconds,
with a five-starts-per-minute limit. After correcting a persistent failure, use
`sudo systemctl reset-failed system-blackbox` and
`sudo systemctl restart system-blackbox` in your terminal.

Budget roughly **380–760 MiB/day, or 0.74–1.48 GiB for two days**; reserve at least
2 GiB. This is an estimate, not a hard size limit. Device counts and process
names affect the result. Files are uncompressed. `status` shows measured file
sizes; a bounded trial can be extrapolated to 86,400 seconds. Journal storage is
separate and is not included. Existing sysstat remains unchanged; atop is not
required or recorded redundantly.

`report` selects the latest retained boot other than the current boot, summarizes
its final ten minutes (`--minutes` changes this), and reports temperature/power/
load peaks, sampling gaps, source health and top processes. It queries existing
journal messages for that boot and time window, including 60 seconds after the
final sample, with up to 200 matching entries. Use `--boot-id BOOT_ID` to select a
specific retained boot. Missing historical journal data is not proof that no
error occurred. Inspect `journalctl --list-boots` separately; installation does
not change global journald settings. No kernel logs are duplicated into JSONL.

An abrupt log ending does not establish a PSU fault. Second-scale telemetry
cannot capture millisecond supply transients or reliably distinguish a power
interruption from hardware protection. These tools never change power limits,
fans, or shutdown policy. Logs and reports can reveal workloads and must remain
outside this public repository; do not commit real captures or local settings.

## commit_by_codex.sh

Generates a commit message with Codex, then asks for confirmation unless `-y`
is supplied. Includes all tracked changes, deletions, and non-ignored new files,
even when files are only partially staged. Defaults to the current directory's
Git repository and `gpt-5.6-luna`.

```bash
./commit_by_codex.sh
./commit_by_codex.sh --repo ./example-project
./commit_by_codex.sh --model gpt-5.6-luna
./commit_by_codex.sh -y
```

Requires Bash, Git with `--path-format` support, Python 3, an authenticated Codex
CLI supporting `exec --json --ephemeral --sandbox read-only`, and an interactive
terminal unless `-y` is supplied. The selected model must be available to your account; failures do not
silently select another model. Use `--help` for options.

The prompt embeds the Quick Commit skill body verbatim, followed by script
integration instructions that limit Codex to read-only commit-subject generation
with JSON output. The script owns repository checks and the actual commit.
Codex receives the candidate diff and three recent subjects. It is instructed to
read applicable project `AGENTS.md` / `AGENTS.override.md` files and follow their
commit and privacy requirements; explicit repository commit rules take precedence
over recent commit style. It requests one concise subject and skips code review,
tests, lint, and builds.
It must report blocked if required checks cannot be completed, sensitive data
is found, or the changes cannot be fully analyzed. Binary changes are described
from metadata. The script does not run a separate test or review loop.

The confirmation displays the file list, change statistics, and full message.
Without `-y`, only lowercase `y` commits; any other answer, an empty answer, or
EOF cancels. With `-y`, the same details are displayed and the script proceeds
without reading confirmation input. Git hooks and signing may still require
interaction. There are no editing or regeneration options. The
message stays in a Bash variable and is passed to `git commit -F -` on stdin;
no temporary message file is created by the script. Git itself still manages
its normal commit-message files. Codex events are parsed in memory, and the
script requests an ephemeral session instead of persisting a session log.

A private directory under `/tmp` holds alternate Git indexes. These construct
an immutable candidate tree without replacing your staging area. The script
checks branch, HEAD, index bytes, and candidate tree before showing the message
and before committing, including with `-y`. Changes cause an exit and require a fresh run; a mere
file timestamp change does not. Git clean filters and attributes apply when
building trees, and candidate blobs may remain as unreachable Git objects until
Git garbage collection. Temporary indexes are removed on normal exit or handled
interruption.

The actual commit uses the confirmed index snapshot. Later working-tree edits
remain uncommitted. Normal Git hooks and signing still run and can change the
message or candidate content; a failing hook is not bypassed. The real index is
locked during commit and synchronized to the resulting commit on success. If it
was changed despite the lock, the commit is reported successful but index
synchronization is skipped. Cancellation or commit failure preserves the real
index and does not undo changes made by other processes or hooks.

Resolve active merge, rebase, cherry-pick, revert, bisect, or conflict states
first. Sparse checkouts, assume-unchanged/skip-worktree entries, and changed submodules
are not supported. Do not run
with Git repository/index override environment variables. Avoid concurrent
branch/HEAD changes during the final Git commit; consistency checks do not lock
all repository operations.

Run isolated tests with `bash tests/commit_by_codex_test.sh`. Tests use temporary
repositories, a pseudo-terminal, and a mock Codex without calling a real model.

## review_and_commit.sh

Runs `review_changes_untill_satisfied.sh` by default, or
`review_pr_untill_satisfied.sh` with `--review-scope branch`, then automatically
calls `commit_by_codex.sh -y` only when review succeeds. Review failure, exhaustion, or interruption prevents
the commit step. The wrapper preserves the failing step's exit code.

```bash
./review_and_commit.sh
./review_and_commit.sh --review-scope branch --repo ./example-project
./review_and_commit.sh --repo ./example-project --max-loops 3 --fast
./review_and_commit.sh --repo ./example-project --model gpt-5.6-luna
./review_and_commit.sh --resume ./review-logs/original-run.log
./review_and_commit.sh --repo ./example-project --resume --allow-worktree-changes
```

All arguments except `--review-scope`, `--model` and help are forwarded unchanged to the review
script, which owns argument validation and repository selection. `--model`
selects only the commit-message model. Relative paths are interpreted from the
caller's working directory. By default review uses the current directory's Git
repository; explicit `--resume LOG` (also `--resume=LOG`) can select the repository
from the saved run even outside a Git directory. An explicit `--repo` must match
that run. Bare `--resume` selects the newest eligible incomplete run for the
selected repository. The commit always targets the repository reported by a
successful review. All review resume constraints apply, including the restriction
on `--fast` and the rejection of already passed runs;
resume branch runs with `--review-scope branch`. A scope mismatch is rejected; resume cannot retry only a
failed commit. Use `--help` for options. Dependencies are those of both child scripts;
Git hooks and signing retain their normal behavior.

Run isolated wrapper tests with `bash tests/review_and_commit_test.sh`.

## rsync_backup.sh

Backs up the contents of local directory A into B using rclone. The script name
is retained for compatibility. New files are copied and changed files are
updated; files deleted from A remain in B.
Unchanged files are skipped by comparing size and modification time. Use
`--checksum` to compare contents instead, which requires reading both copies.
Updated files replace the previous version; this does not keep version history.

```bash
./rsync_backup.sh ./source ./backup
./rsync_backup.sh --jobs 4 ./source ./backup
./rsync_backup.sh -j 1 ./source ./backup
./rsync_backup.sh --dry-run ./source ./backup
./rsync_backup.sh --checksum ./source ./backup
```

Runs one `rclone copy` process with up to **8 concurrent file transfers**.
Override with `-j N`, `--jobs N`, or `--jobs=N` (a positive integer without
leading zeros), mapped to rclone's `--transfers`. Single-file threading uses
rclone defaults. Failed transfers return rclone's nonzero status; signals go
directly to rclone. Completed copies remain after interruption.

Progress is enabled automatically: when stderr is a terminal, live statistics
show transferred bytes, percentage, speed and estimated remaining time. When
redirected, a single-line summary is logged to stderr every 10 seconds and at
completion. Totals may change as rclone discovers files. `--dry-run` prints a
preview without transfer statistics, writing files or creating directories.

B and its missing parent directories are created automatically. A's contents
go directly into B, regardless of trailing slashes. Hidden files, subdirectories
and empty directories are included. `--links` preserves symlinks rather than
following their targets; rclone reserves the `.rclonelink` suffix for its link
translation, so ordinary files with that suffix are not handled as ordinary
files. `--metadata` preserves supported file attributes, including permissions
and modification times, subject to filesystem support and user privileges.
This is not full `rsync -a` compatibility: directory attributes, special files
and attribute-only updates follow rclone behavior, without permission repair.
See [rclone's local backend documentation](https://rclone.org/local/) for details.

Identical or nested source/destination paths are rejected after resolving
symlinks. Destination symlinks conflicting with source directories are rejected
before copying. Only local paths (including mounted storage) are supported. Requires
rclone with `--metadata` support (verified with 1.60.1) and GNU `realpath`/`find`.
No rsync, worker processes or temporary file lists are needed.

Run isolated tests with `bash tests/rsync_backup_test.sh` (also requires Python 3).

## install_nvidia_container_toolkit.sh

Installs NVIDIA Container Toolkit from NVIDIA's stable APT repository on
Ubuntu/Debian and configures system Docker using `nvidia-ctk`. Requires Docker
and a working NVIDIA GPU driver to be installed beforehand. Rootless Docker
and other container engines are not supported. Uses root or `sudo` as needed.
Installation follows the [NVIDIA installation guide](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html).

```bash
./install_nvidia_container_toolkit.sh                      # install and restart Docker
./install_nvidia_container_toolkit.sh install --no-restart  # defer restart
./install_nvidia_container_toolkit.sh status
./install_nvidia_container_toolkit.sh help
```

The default Docker restart may interrupt running containers. With `--no-restart`,
run `sudo systemctl restart docker` when ready. Existing `daemon.json` is backed
up beside the original as `.bak.<timestamp>` before configuration; recovery
instructions are printed. Configuration and restart failures return nonzero;
installed packages and repository changes are not automatically rolled back.
Repeating installation updates packages to the current APT candidates and
replaces the dedicated repository file without appending duplicate entries.

`status` queries the local system Docker socket, ignoring remote contexts. Socket
permission errors are reported; use `sudo ./install_nvidia_container_toolkit.sh status`
if needed. Runtime registration does not prove GPU access. After restarting,
verify manually (this downloads an image if needed):

```bash
sudo docker --host unix:///var/run/docker.sock run --rm --runtime=nvidia --gpus all ubuntu:24.04 nvidia-smi
```

Run isolated tests with `bash tests/install_nvidia_container_toolkit_test.sh`.

## mp4_to_gif.sh

Converts an MP4 video to a looping GIF with FFmpeg. The frame rate defaults to
15 FPS, while the source resolution is preserved unless `--resolution` is
specified. Existing output files are not overwritten unless `--overwrite` is
used.

```bash
./mp4_to_gif.sh video.mp4
./mp4_to_gif.sh --resolution 640x360 --fps 12 video.mp4 preview.gif
./mp4_to_gif.sh --overwrite video.mp4 existing.gif
```

## install_fcitx5_pinyin.sh

Installs Ubuntu/Debian's Fcitx5, Rime and Lua support, downloads
[Rime Ice (雾凇拼音)](https://github.com/iDvel/rime-ice), and sets full Pinyin as
the default with the Mellow Vermilion (朱砂, light) theme. Existing input methods,
including built-in Pinyin, remain available as fallbacks.
Run it as the logged-in desktop user, not through `sudo`:

```bash
./install_fcitx5_pinyin.sh          # same as install
./install_fcitx5_pinyin.sh status
./install_fcitx5_pinyin.sh help
fcitx5-config-qt                    # optional GUI configuration
```

Downloads and dictionary compilation finish in a temporary directory before
changing the running session. When Fcitx5 is running, the script asks you to
commit pending input and close its configuration windows, then requests a normal
exit. It waits for both the process and D-Bus service to stop before reading and
backing up the latest configuration. It then applies the changes, starts Fcitx5,
selects Rime, and checks the live input method and disk profile. It never forces
termination. Every install or configure run selects Mellow Vermilion, including
upgrades from an existing theme. Candidate font size is set to 1.6 times its first
configured value, keeping the font family and style; absent a font setting,
`Sans 10` becomes `Sans 16`. The original and target font are recorded in
`${XDG_CONFIG_HOME:-$HOME/.config}/fcitx5/candidate-font.json`, so later runs
reuse the target instead of scaling again. Existing 2x baseline records are
automatically migrated to 1.6x (80% of the previously enlarged size). Invalid font sizes or baseline
records cause an error. Other appearance settings,
built-in Pinyin cloud settings and learned data are preserved; changed
configuration is backed up. New configurations use a horizontal candidate list.

While Rime Ice shows candidates, comma (`,`) turns to the previous page and
period (`.`) turns to the next page. These keys are reserved for paging even on
the first/last page; without candidates they retain normal punctuation behavior.
The installer merges these bindings into `rime_ice.custom.yaml`, retaining other
custom settings and shortcuts. Conflicting comma/period bindings are replaced.
Unsupported complex key-binding patches or invalid YAML cause installation to
stop before publishing changes; they require manual merging. YAML comments and
formatting may be normalized when the custom patch changes.

To repair an existing installation without APT, downloads or compilation:
Mellow resources and compiled paging rules must already be present. For an older
installation, first run `install` to migrate; `configure` reports missing
prerequisites instead of downloading or compiling them.

```bash
./install_fcitx5_pinyin.sh configure
```

Noninteractive runs that need a restart must pass `--yes`, which confirms that
pending input has been committed and authorizes the restart. Configuration
windows must still be closed. Without a desktop session, the script writes the
configuration only after checking that Fcitx5 is stopped, and reports activation
as pending login. Both `install` and `configure` set Fcitx5 as the current
user's default input framework using `im-config`, and select Rime Ice.
They also set `[Behavior] ActiveByDefault=True` in the Fcitx5 global configuration,
so input starts active after login instead of requiring an initial toggle from
English. This setting is backed up and restored on configuration write failure;
other global settings and manual switching remain available.
Log out and back in so applications inherit the framework setting.
Run `status` after login and verify typing and the Rime Ice
schema in the desktop UI, including typing in a newly focused ordinary text field
and manually switching back to English. `status` reports the configured default
activation separately from the live input method.

Run `install` again to update Rime Ice and Mellow upstream resources.
Only Mellow's Vermilion theme and its license are installed, under
`${XDG_DATA_HOME:-$HOME/.local/share}/fcitx5/themes/mellow-vermilion`;
no upstream installation scripts are executed. If Mellow references missing menu
checkbox or submenu icons, installation copies `radio.png` or `arrow.png` from
the system Fcitx5 default theme (`fcitx5-data`) and updates those references in
the staged theme, logging each substitution. Existing icons and empty references
are retained. All referenced images must then be nonempty files; other missing
resources fail with the configuration section and filename. Run `install` to
repair an older incomplete theme; `configure` only checks existing resources.
Existing Material theme packages
are not removed. Rime data lives in
`${XDG_DATA_HOME:-$HOME/.local/share}/fcitx5/rime`. Custom patches (apart from
the managed paging bindings), phrases and learned dictionaries are retained. Changed files receive adjacent
`.bak.<timestamp>` backups; identical files are left alone. Rime directories
containing symlinks are rejected. Concurrent installer runs are rejected too.

A theme/Rime download, resource validation or compilation failure leaves the
existing input configuration intact (APT packages may already have been installed). A configuration-write
failure restores the pre-write configuration where possible and attempts to
restart the previous session. Published resources remain installed. Startup or
verification failures return a nonzero status and explicitly report that
activation is unconfirmed; use `configure` to retry.

To restore configuration manually, close configuration windows, exit Fcitx5 and
wait for it to stop **before** copying the desired backups over their originals;
then start `fcitx5 -d`. If restoring Rime schema resources, redeploy Rime as well.
`status` distinguishes installed resources, disk defaults, the live input method,
Rime's recorded schema selection, Mellow resource availability and compiled
comma/period bindings. The recorded schema is not proof of which
schema is currently active.

### Alternative Fcitx5 themes

These skins change the candidate window and can be used with Rime Ice:

| Theme | Style and previews |
| --- | --- |
| [Mellow](https://github.com/sanweiya/fcitx5-mellow-themes#screenshots) | Rounded corners; 釉蓝, 灰樱, 朱砂, 微言 and 石墨, with light/dark variants. This script selects **朱砂 light**. Chinese documentation. |
| [WeChat-style](https://github.com/witt-bit/fcitx5-theme-wechat) | A candidate window inspired by WeChat input. Chinese documentation. |
| [Fluent](https://github.com/Reverier-Xu/Fluent-fcitx5) | Fluent Design with shadow and blur effects; actual effects depend on the desktop. |
| [Catppuccin](https://github.com/catppuccin/fcitx5) | Soft palettes, light/dark variants and optional rounded borders. |

Mellow's upstream notes that X11 with HiDPI may scale poorly; Wayland HiDPI
is supported. Its KWin blur variant is no longer published. See the
[upstream compatibility notes](https://github.com/sanweiya/fcitx5-mellow-themes#注意).
Select other installed themes using Fcitx5 Configuration → Addons → Classic User
Interface. A later `install` or `configure` run selects Mellow Vermilion again.

## safe_ssh.sh

Creates isolated, public-key-only SSH access profiles. Server management is
limited to Ubuntu/Debian systems using systemd and OpenSSH. It never edits
unrelated SSH configuration. Client keys are managed directly in the remote
`~/.ssh/authorized_keys`, preserving unrelated keys, options, and comments.
Before each actual add or removal it permanently saves the prior file under
remote `~/.safe_ssh/backup/` (or creates a private `.absent` marker when the
file did not exist). Repeating an already-applied operation creates no backup.

```bash
# 1. On the client, as the login user (never through sudo), install a dedicated
# key using existing SSH access.
./safe_ssh.sh client_add home alice@ssh.example.com --port 2222
./safe_ssh.sh client_add home alice@ssh.example.com \
  --port 2222 --bootstrap-identity ~/.ssh/existing_key

# 2. Prove that the dedicated key can connect without fallback authentication.
./safe_ssh.sh client_test home

# 3. Optionally, back on the server, require public-key authentication. Only do
# this after the separate client_test above has succeeded. Confirm the warning
# with an exact lowercase y; disabling password and keyboard-interactive
# authentication can lock you out.
sudo ./safe_ssh.sh server_on

sudo ./safe_ssh.sh server_status
sudo ./safe_ssh.sh server_off
./safe_ssh.sh client_status
./safe_ssh.sh client_status home
./safe_ssh.sh client_delete home
./safe_ssh.sh client_delete home --local-only
```

Each client name gets its own unencrypted Ed25519 key, dedicated `known_hosts`,
metadata, and `Host NAME` snippet under
`${XDG_CONFIG_HOME:-$HOME/.config}/safe_ssh/`. The one marked `Include` at the
top of `~/.ssh/config` exposes those aliases without changing unrelated hosts
or identity selection. First use asks you to confirm the host key. A later host
key mismatch is refused and is never automatically replaced.

`client_status` reports `ready`, `local-only`, `host-key-error`, `unreachable`,
or `unauthorized` so local configuration failures can be distinguished from
network and authentication failures.

`client_add` uses your existing SSH access to install the new public key. It
refuses a name already defined explicitly in your `~/.ssh/config` or its
included files, so it never silently takes over an existing SSH alias.
An `Include` inside a `Match` block is rejected because its applicability
cannot be checked safely without executing the conditional configuration.
`client_test` separately verifies that the dedicated identity works with
public-key authentication only. Repeating the same name and target is safe;
reusing a name for another target is refused. `client_delete` revokes the exact
public key remotely before deleting local files, so local recovery state is
retained if revocation fails. If initial authorization never succeeded and the
target cannot be reached, `client_delete NAME --local-only` explicitly removes
only the local profile without attempting remote revocation.

`server_on` does not inspect `AuthorizedKeysFile`, local key files, or attempt
an SSH login. Verifying a separate public-key-only client login before enabling
the policy is the operator's responsibility. The first enable requires an exact
lowercase `y`; any other response or end-of-input cancels without changing the
configuration or reloading SSH. Repeating `server_on` after the managed policy
is effectively enabled is idempotent and does not prompt again.

Upgrade note: there is no automatic migration from older `server_prepare`
installations. Re-run each client profile with `client_add`, verify it with
`client_test`, run `sudo ./safe_ssh.sh server_off` to remove the legacy managed
drop-in, then optionally run the new `server_on`. `server_status` reports old
prepared/enabled managed drop-ins as `legacy`; `server_on` will not overwrite
them.

The aliases work with standard tools:

```bash
ssh home
scp ./backup.tar home:/srv/backups/
rclone copy ./photos :sftp:/data/photos \
  --sftp-host ssh.example.com \
  --sftp-user alice \
  --sftp-port 2222 \
  --sftp-key-file ~/.config/safe_ssh/clients/home/id_ed25519 \
  --sftp-known-hosts-file ~/.config/safe_ssh/clients/home/known_hosts
```

### Windows client

Run `safe_ssh_client.ps1` in PowerShell as the Windows login user, not as
Administrator. If the OpenSSH client is unavailable, install it from Windows
Optional Features or run this once in an Administrator PowerShell:

```powershell
Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0
```

Generate or reuse the named key and local SSH alias (this does not connect to
or modify the server):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\safe_ssh_client.ps1 `
  home alice@ssh.example.com -Port 2222
```

When prompted, press Enter twice to leave the new key's passphrase empty,
then append the complete public-key line printed by the script as one new line
to that Linux user's `~/.ssh/authorized_keys` without overwriting its existing
keys. On the server, set the usual permissions:

```bash
chmod 700 ~/.ssh
chmod 600 ~/.ssh/authorized_keys
```

Then use the alias. Verify the server's host-key fingerprint before accepting
it on the first connection:

```powershell
ssh home
```

Every `safe_ssh.sh` invocation writes a complete private log under the
initiating user's `~/.safe_ssh/logs/`. With `sudo`, that user and home are
resolved from `SUDO_USER` via the passwd database. Logs contain phases, command
output, rollback and exit status, but redact secrets and record only key type
and fingerprint.

## publish_ssh_by_cpolar.sh

`publish_ssh_by_cpolar.sh` uses cpolar's installed `cpolar.service`; it does
not start a separate foreground process or manage a PID file. Before enabling
the service, it validates `/usr/local/etc/cpolar/cpolar.yml` with
`cpolar list -config=...` and requires the following named tunnel. Add it to
the existing configuration,
preserving its existing `authtoken` rather than copying it into commands or
documentation:

```yaml
tunnels:
  ssh:
    proto: tcp
    addr: "22"
```

Then run the no-argument wrapper on the SSH server. It enables and restarts
`cpolar.service` (with `sudo` when needed), so configuration changes take
effect even if the service is already active:

```bash
./publish_ssh_by_cpolar.sh
systemctl status cpolar
journalctl -u cpolar
sudo tail -f /var/log/cpolar/access.log
```

Use the public hostname and port shown by cpolar as the `USER@HOST` and
`--port` values:

```bash
./safe_ssh.sh client_add tunneled alice@example.cpolar.cn --port 12345
ssh tunneled
```

## until_success.sh
 
Repeatedly executes a command until it succeeds.
 
```bash
./until_success.sh <command>
```
 
Useful when a command may temporarily fail (e.g., network issues, service not ready) but will eventually succeed.

## run_in_backend.sh

Runs a command in the background and redirects stdout/stderr to a log file.

```bash
./run_in_backend.sh <command> [args...] <log_file>
```

The last argument is treated as the log file path. For shell syntax such as pipes or redirection, run through a shell:

```bash
./run_in_backend.sh bash -lc 'npm run dev | cat' /tmp/dev.log
```

## review_changes_untill_satisfied.sh

Runs Codex review/fix cycles against a Git repository until the review is
satisfied or the configured loop limit is reached.

Reviews use ordinary `codex exec` with a read-only sandbox and an adapted copy of
the [official Codex review guidelines](https://github.com/openai/codex/blob/a8964cb1bad67bc26a826fb07d1bef99c6a3f008/codex-rs/prompts/templates/review/rubric.md),
synced on 2026-09-15. This is a custom review workflow, not the built-in `/review`
command. The guidelines require actionable bugs introduced by the changes,
supported by evidence, with standards appropriate to the repository.

The review JSON protocol requires `review_completed`, `satisfied`, `summary`,
and `findings: [{"issue": "..."}]`. Each issue includes a P0-P3 priority, file and line
location, trigger conditions, and impact; findings based on project-specific
rules also cite their source. Separate official priority, location, confidence,
and overall-correctness fields are not used. Any qualifying finding, including
P3, requests another fix. Passing requires `review_completed=true`,
`satisfied=true`, and an empty findings array. If sandbox initialization,
permissions, or tool failures prevent completing the review, the reviewer must
return `review_completed=false`, `satisfied=false`, and empty findings, with the
obstacle in the summary. The script exits with status `2`, without fixing or
committing; repair the environment and use `--resume` to rerun that review.
Invalid or contradictory output also stops the workflow. There is no automatic
retry or permission escalation.

The prompt is embedded in the shared `review_until_common.sh` engine and requires no runtime download. To update
it manually, compare the pinned upstream rubric with a new upstream commit,
adapt its review criteria while keeping the output protocol above, and
update the source commit and sync date in the script and this section. Run the
review loop and review-and-commit tests after updating. On resume, reviews that
need execution receive the current prompt; valid completed saved results are consumed
as before. Older completed review results missing `review_completed` must be
reviewed again. Existing fix checkpoints retain their resume behavior, and
already passed runs remain non-resumable.

```bash
./review_changes_untill_satisfied.sh --repo ../my-project/
./review_changes_untill_satisfied.sh --repo ../my-project/ --fast
./review_changes_untill_satisfied.sh --resume /path/to/original-run.log
./review_changes_untill_satisfied.sh --repo ../my-project/ --resume
```

The script explicitly uses the default Codex service tier, even if Fast is
enabled in user or project configuration. Pass `--fast` to use the Fast service
tier for both review and fix steps.

Logs default to
`${XDG_STATE_HOME:-$HOME/.local/state}/review_changes_untill_satisfied/<repo>/logs/`.
The log directory is kept outside the target repository so review/fix agents
cannot treat the active log as a repository artifact or delete it. You can
override the location with `--log-dir PATH`, but the resolved path must remain
outside the target repository. Existing logs from older versions are not moved
or deleted automatically. Logs in the former `review_untill_satisfied` directory
can still be resumed with an explicit `--resume LOG`; bare `--resume` searches
the new default directory.

Every new log has private `.state.json`, `.review.json`, and `.events.jsonl`
sidecars. They preserve loop/phase checkpoints, structured review output, the
raw Codex event stream, and the Codex session needed to continue a failed or
interrupted phase. `--resume LOG` appends to that original log. Bare `--resume`
selects the newest incomplete run for the repository (and searches `--log-dir`
when one is provided). Logs created before these sidecars were introduced
cannot be resumed.

Resume rejects repository changes made after the saved checkpoint by default.
Use `--allow-worktree-changes` only after checking that the drift is expected.
The saved service tier is always reused, so `--fast` is not accepted on resume.
`--max-loops` may keep or increase the original total, but never reduce it; an
exhausted run requires a larger total before it can continue. Each run is
locked so only one process can resume it at a time.

If Codex emits a structured stdout error event whose message contains `request
timed out`, the current review or fix phase is stopped immediately and the
script exits with status `124`. The failed phase, captured session, and
worktree checkpoint remain resumable with `--resume`; this avoids waiting for
Codex's internal reconnect attempts.

## review_pr_untill_satisfied.sh

Runs the same review/fix loop for the current branch's full changes using the
installed `$review-changes` skill. It selects the local `main` branch, falling
back to local `master` only when `main` does not exist. Remote branches are not
used and nothing is fetched. Missing baselines or a missing merge-base stop the
run with status `2`.

The scope combines committed changes from the fixed merge-base to HEAD with
staged, unstaged, and relevant untracked changes, including each loop's fixes.
Review uses the skill's independent sub-agent, defect review, simplification
review, and evidence verification. Both P0-P3 defects and actionable
behavior-preserving simplifications prevent passing. Simplification findings
start with `[Simplify]` and retain the proposed operation, contracts, evidence,
benefits, and risks. Suggestions changing functionality or scope are reported
in `summary` as advisory and are not automatically applied. Verification
results and limitations also appear in `summary`.

The skill, its `simplify-changes` dependency, and independent delegation must
be available to the invoked Codex. Missing capabilities or incomplete review
must return `review_completed=false`; the loop stops without applying fixes.
The final output uses the same JSON protocol as the local changes script.

```bash
./review_pr_untill_satisfied.sh --repo ../my-project/ --max-loops 3
./review_pr_untill_satisfied.sh --repo ../my-project/ --fast
./review_pr_untill_satisfied.sh --repo ../my-project/ --resume
```

All options, exit codes, timeout handling, and checkpoint rules match
`review_changes_untill_satisfied.sh`. The two entrypoints share
`review_until_common.sh` and `terminal_tab_spinner.sh`; keep those files beside
the entrypoints when copying them. Neither entrypoint accepts a PR URL or
number. `review_and_commit.sh` continues to use local uncommitted review.

Logs default to
`${XDG_STATE_HOME:-$HOME/.local/state}/review_pr_untill_satisfied/<repo>/logs/`.
New checkpoints record their review mode; branch checkpoints also record the
baseline branch, commit, and merge-base. Explicit resume rejects another mode's
log. Older checkpoints without a mode are accepted only by the local changes
entrypoint. Branch review pins its original baseline throughout the run; if
that local branch moves or disappears, start a new run, even when
`--allow-worktree-changes` is supplied.

Run mock-only tests with `bash tests/review_changes_untill_satisfied_test.sh`,
`bash tests/review_pr_untill_satisfied_test.sh`, and
`bash tests/review_and_commit_test.sh`.

## repeat_task.sh

Runs a command at a fixed interval using persistent entries in the current user's crontab.

```bash
./repeat_task.sh add <task_name> <interval> <command> [args...]
./repeat_task.sh list
./repeat_task.sh delete <task_name>
./repeat_task.sh -h
```

For example, run a report every hour:

```bash
./repeat_task.sh add report 1h /usr/bin/python3 /opt/tasks/report.py
./repeat_task.sh add shell_job 90m bash -lc 'date >> ~/repeat.txt'
./repeat_task.sh list
./repeat_task.sh delete report
```

Intervals are positive integers with a unit: `m` for minutes, `h` for hours, or `d` for 24-hour days. Examples include `1m`, `90m`, `7h`, and `2d`. The minimum interval is one minute; fractional, zero, negative, unitless, and overflowing values are rejected. The maximum normalized interval is 9223372036854775807 minutes.

The schedule is anchored to the minute when the task is added. Adding `1h` at 10:23:45 schedules the first run at 11:23 and subsequent runs at 12:23, 13:23, and so on. Each minute, cron invokes a standalone wrapper that checks the saved anchor and interval; arbitrary intervals continue across hour and day boundaries. Wall-clock adjustments affect the schedule.

Tasks continue after logout and reboot, provided cron is installed, running, and enabled at boot, and the task files, working directory, and executables remain accessible without an interactive login. The script does not install or configure the system cron service. No repository checkout or original terminal session is needed to execute registered tasks. Missed runs during downtime are skipped; after reboot, the task waits for its next scheduled minute instead of catching up.

Commands retain their argument boundaries and run from the add-time working directory. Use an explicit shell such as `bash -lc` for pipes or redirections, and absolute executable paths when programs are not on cron's `PATH`. The cron environment applies; the adding shell's environment is not saved.

The wrapper appends start records, command stdout/stderr, and exit status to `~/.repeat_task/logs/{task}/{YYYY-MM-DD}.log`, with wrapper-owned records prefixed by `[repeat_task]`. A per-task `flock` prevents overlapping executions: a still-running task causes the next due run to be skipped with exit status 75, without queueing. Failures do not cancel future runs. Different tasks can run concurrently.

Task names may contain only letters, digits, underscore, dot, and hyphen, and cannot be `.` or `..`. Duplicate names are rejected. `list` shows each task's interval, wrapper status, and command. `delete` removes its managed cron entry and wrapper, preserves logs, and allows any running command to finish. Management operations are serialized across both task scripts and preserve unrelated crontab entries.

## daily_task.sh

Manages daily cron tasks for the current user. This compatibility entrypoint calls `repeat_task.sh --daily`, sharing task management, wrapper generation, logging, and locking. Keep both scripts in the same directory when installing them.

```bash
./daily_task.sh add <task_name> <HH:MM> <command> [args...]
./daily_task.sh delete <task_name>
./daily_task.sh list
./daily_task.sh -h
```

Examples:

```bash
./daily_task.sh add backup 02:30 /usr/local/bin/backup --full
./daily_task.sh add shell_job 18:15 bash -lc 'date >> ~/daily.txt && echo done'
./daily_task.sh list
./daily_task.sh delete backup
```

Task names may contain only letters, digits, underscore, dot, and hyphen. Times use 24-hour `HH:MM` format from `00:00` through `23:59`. Commands are stored as argument arrays, so shell syntax is interpreted only when you explicitly run a shell such as `bash -lc '...'`. Tasks run from the add-time working directory, so relative command paths and relative arguments are resolved from that directory at run time.

The script tags its crontab entries with clear markers and only modifies those managed entries. Logs are appended under `~/.daily_task/logs/{task}/{YYYY-MM-DD}.log`. Existing daily tasks, wrappers, and logs remain compatible without migration. Daily and interval tasks have separate namespaces, so the same task name can exist in both; each script lists and deletes only its own tasks.

Daily execution follows cron's timezone and requires cron to be running and enabled at boot, with task files and commands accessible after reboot. As with interval tasks, overlapping runs are skipped, failures do not cancel scheduling, and deletion preserves logs and lets an active command finish.

## port_forward.sh

Manages TCP port forwarding rules on Linux with `iptables` DNAT/MASQUERADE. The target may be an IPv4 address or a host from the invoking user's SSH configuration.

```bash
sudo ./port_forward.sh add <local_port> <target_host> <target_port>
sudo ./port_forward.sh remove <local_port>
sudo ./port_forward.sh list
sudo ./port_forward.sh flush
```

Example:

```bash
sudo ./port_forward.sh add 8080 10.0.0.5 80
sudo ./port_forward.sh add 8080 ms5090 80
```

These examples forward TCP traffic received by the forwarding server on port `8080` to port `80` on the target. For an SSH host such as `ms5090`, the script runs `ssh -G` as the user who invoked `sudo`, reads its `HostName`, and resolves it to a fixed IPv4 address before creating the rules. `User`, `Port`, and identity settings from SSH configuration are not used, and aliases that require `ProxyJump` or `ProxyCommand` are rejected because this is not an SSH tunnel. The script enables IPv4 forwarding when needed and tags its `iptables` rules so `list`, `remove`, and `flush` only operate on rules it manages.

Lifecycle:

The forwarding rules do not expire on their own and are not tied to the script process after `add` finishes. They remain active while the corresponding `iptables` rules and IPv4 forwarding setting remain in place. SSH host names are resolved only when a rule is added, so later SSH configuration or DNS changes do not update existing rules; `list` shows the IPv4 address actually stored in iptables.

Forwarding is closed when you run `remove <local_port>` for that port, run `flush` for all rules managed by this script, manually delete or replace the related `iptables` rules, disable IPv4 forwarding, or when another firewall manager such as `ufw` or `firewalld` reloads and rewrites the rules. The rules added by this script are not persisted with `iptables-save`, `netfilter-persistent`, or a systemd startup unit, so they usually do not survive a system reboot unless the host has separate `iptables` persistence configured.

## check_port.sh

Checks whether a TCP port has a listener in the current network namespace.

```bash
./check_port.sh <port>
```

Example:

```bash
./check_port.sh 8080
```

The script validates that the port is between `1` and `65535`, then reports whether a TCP listener exists. It prefers `ss`, falling back to `netstat` if needed. Process details from `lsof` are optional: missing permissions to inspect another user's process do not imply that the port has no listener. If only `lsof` can run, a visible listener confirms listening, but an empty result leaves the state unknown.

Exit codes are `0` for a determined listening or non-listening state, `1` for invalid arguments, and `2` when the state cannot be determined (including missing tools or failed queries). Query failures produce diagnostics on standard error. This checks IPv4 and IPv6 TCP listeners only; it does not test UDP, other network namespaces, or guarantee that an application can bind the port.

## csv_view.sh

Views CSV data as aligned terminal columns with horizontal scrolling.

```bash
./csv_view.sh <csv_file>
cat data.csv | ./csv_view.sh
```

Examples:

```bash
./csv_view.sh data.csv
cat data.csv | ./csv_view.sh
```

The script parses CSV with Python's standard `csv` module, aligns fields into terminal columns, and opens the output in `less -S`, so long rows stay on one line and can be scrolled horizontally.

## kill_process.sh

Finds processes whose full command line contains a keyword, shows the matching process information, and asks for confirmation before sending `TERM`.

```bash
./kill_process.sh <process_command_keyword>
```

Example:

```bash
./kill_process.sh "python -m service"
```

The script excludes its own process and ancestor shell/wrapper processes from matches. If no processes match, it prints a clear message and exits successfully. Only `y` or `yes` confirms termination.

## hf_mirror_download.sh

Downloads a Hugging Face model, dataset, or space through a mirror endpoint. Defaults to `https://hf-mirror.com`.

```bash
./hf_mirror_download.sh [options] <repo_id>
```

Examples:

```bash
./hf_mirror_download.sh Qwen/Qwen2.5-7B-Instruct
./hf_mirror_download.sh -o ./models/qwen -r main Qwen/Qwen2.5-7B-Instruct
./hf_mirror_download.sh --include '*.safetensors' --include '*.json' meta-llama/Llama-3.1-8B
```

Requires the Hugging Face `hf` CLI:

```bash
python3 -m pip install -U huggingface_hub
```

## ez_cc_switch.sh

Manages model configurations for Claude Code and OpenCode.

```bash
./ez_cc_switch.sh {add|list|rm|edit|switch|sync-opencode} [args]
```

- `add <model> <url>`: Add or update a model configuration.
- `list`: List all saved models.
- `rm <model>`: Remove a model configuration.
- `edit <model> <url>`: Edit a model's URL.
- `switch <model>`: Switch Claude Code to the specified model.
- `sync-opencode`: Sync all models to OpenCode config.

## fix_codex_for_ubuntu.sh

Installs an AppArmor profile for the Codex native binary on Ubuntu/Debian-like systems.

```bash
./fix_codex_for_ubuntu.sh
# Optionally restart an already-running app-server daemon after verification:
./fix_codex_for_ubuntu.sh --restart-daemon
```

Useful when Codex fails to start or run commands because unprivileged user namespaces are restricted by AppArmor. The script locates the installed Codex native binary, writes `/etc/apparmor.d/codex-native`, validates and reloads the profile, and prints the current user namespace settings.

For Codex releases that use Bubblewrap, the profile grants `userns` to Codex and exact `ix` execution rules for an executable `bwrap` found on `PATH` and/or `codex-resources/bwrap` beside the resolved native binary. It does not install a global Bubblewrap profile or change kernel user-namespace sysctls. The script then checks `codex sandbox -- /usr/bin/true` as the invoking non-root user (using `SUDO_USER` when run through `sudo`); a direct root invocation warns that this check is not meaningful.

Requires `sudo` when not run as root. By default it leaves the app-server daemon running and prints restart guidance. `--restart-daemon` restarts only a daemon already reported as running, and only after sandbox verification succeeds. Run `./fix_codex_for_ubuntu.sh --help` for usage.

## install_gh_for_ubuntu.sh

Installs GitHub CLI `gh` on Ubuntu/Debian APT systems from the official GitHub CLI APT repository.

```bash
./install_gh_for_ubuntu.sh
./install_gh_for_ubuntu.sh install
./install_gh_for_ubuntu.sh status
./install_gh_for_ubuntu.sh help
```

`install` writes the official GitHub CLI keyring to `/etc/apt/keyrings/githubcli-archive-keyring.gpg`, writes `/etc/apt/sources.list.d/github-cli.list`, updates APT package lists, and installs `gh`.

Requires `sudo` when not run as root. The script installs `gh` only; run `gh auth login` separately if you want to authenticate.

## install_lceda_for_codex.sh

Installs [嘉立创 EDA Pro](https://prodocs.lceda.cn/cn/faq/client-version/) on Ubuntu amd64 and the official [easyeda-cli skill](https://github.com/easyeda/easyeda-cli-skill) in `~/.agents/skills/easyeda-cli` for the current user. Run as a regular user. The script uses sudo for APT and sets the client's debconf reboot answer to no.

```bash
./install_lceda_for_codex.sh
./install_lceda_for_codex.sh --proxy
./install_lceda_for_codex.sh --proxy http://proxy.example.org:8080 --update
./install_lceda_for_codex.sh --check
./install_lceda_for_codex.sh --update
./install_lceda_for_codex.sh --version 4.1.128
```

Downloads via curl and Git default to direct connections. For APT, the script sets only the general HTTP and HTTPS proxy options to `DIRECT` by default or to the selected proxy. Existing host-specific proxy settings or automatic proxy detection may take precedence. `--proxy` loads `~/clashctl/scripts/cmd/clashctl.sh` when present and runs `clashon` before downloading. Clash may remain running afterwards. If clashctl is unavailable, the script selects one proxy from HTTPS_PROXY, HTTP_PROXY or ALL_PROXY (in that order, lowercase first). `--proxy URL` skips Clash startup and overrides the environment. Use HTTP, HTTPS or SOCKS5H URLs without credentials. These settings apply only to this run.

The first run selects the highest amd64 DEB version listed by the vendor. Subsequent runs keep clients at 4.1.118 or later and reuse existing skills. Use `--update` to refresh both components (only clean official Git clones can be fast-forwarded), or `--version X.Y.Z` to select a specific client without downgrading. The installer checks package name, version and architecture before installation.

Installation verifies the installed package version, CLI path and skill files without launching Electron. Restart Codex to load the skill.

Run `--check` in the intended terminal to additionally test CLI startup and the official skill detector. A missing or outdated package, missing CLI command or invalid skill fails the check. Runtime probe failures print a warning and leave the installation check successful (exit 0). A successful exit alone does not confirm editor connectivity. If installation passes but Chromium reports a sandbox failure, reinstalling the skill will not fix it. Check the client permissions and [Ubuntu user namespace restrictions](https://documentation.ubuntu.com/release-notes/24.04/) before changing system settings. To verify a live editor connection, open the desktop client and run `lceda-pro doctor`. No MCP configuration or separate API skill is required.

Offline tests: `bash tests/install_lceda_for_codex_test.sh`.

## install_atlassian_mcp_for_codex.sh

Configures the official Atlassian Rovo MCP server in the current user's global Codex configuration, then starts the interactive OAuth login flow.

```bash
./install_atlassian_mcp_for_codex.sh
```

The script requires the `codex` CLI and configures the MCP server as `atlassian` using `https://mcp.atlassian.com/v1/mcp/authv2`. If an MCP server with that name already exists, the script exits without replacing it. Remove the existing entry explicitly before retrying if replacement is intended.

OAuth login normally opens a browser. Access may be restricted by your Atlassian organization's Rovo MCP, domain, or IP allowlist policies. If configuration succeeds but login fails, retry with:

```bash
codex mcp login atlassian
```

## config_earlyoom.sh

Installs and enables `earlyoom` on Ubuntu/Debian APT systems using the package defaults.

```bash
./config_earlyoom.sh
./config_earlyoom.sh install
./config_earlyoom.sh status
./config_earlyoom.sh help
```

`install` runs `apt-get update`, installs the `earlyoom` package, and enables/starts `earlyoom.service` through `systemctl`. It does not write `/etc/default/earlyoom` or systemd overrides, so the distribution package's default configuration remains active.

Requires `sudo` when not run as root.

## kernel_auto_upgrade.sh

Manages kernel package auto-upgrades through Ubuntu/Debian `apt` and `unattended-upgrades` configuration.

```bash
./kernel_auto_upgrade.sh status
./kernel_auto_upgrade.sh disable
./kernel_auto_upgrade.sh enable
./kernel_auto_upgrade.sh help
```

`disable` writes `/etc/apt/apt.conf.d/52-disable-kernel-auto-upgrades` with:

```aptconf
Unattended-Upgrade::Package-Blacklist { "linux-"; };
```

This blocks unattended upgrades for packages matching `linux-` without disabling the system's overall security updates. `enable` removes only that managed file and leaves any other user-managed APT configuration unchanged. `status` reports whether the effective `Unattended-Upgrade::Package-Blacklist` contains `linux-`, and whether it was detected in the managed file or in non-managed APT configuration.

Requires `sudo` for `disable` and `enable` when not run as root.

## install_agent_reach_douyin.sh

Installs or reuses Agent Reach and OpenCLI for Douyin search, then adds a managed Douyin routing section to the Agent Reach skill while preserving custom skill content. Uses user-local paths only; it does not install system dependencies or edit shell profiles.

```bash
./install_agent_reach_douyin.sh          # default: install
./install_agent_reach_douyin.sh install
./install_agent_reach_douyin.sh check
./install_agent_reach_douyin.sh check --query "keyword"
./install_agent_reach_douyin.sh help
```

Requires Node.js >=20.18.1; installing Agent Reach requires Python >=3.10 with `venv`, and installing OpenCLI requires `npm`. Python is also used to update the skill and validate search results. Existing working tools are reused; repeat runs do not implicitly upgrade them. Missing Agent Reach is installed from its [official source archive](https://github.com/Panniantong/agent-reach/archive/main.zip) into `~/.agent-reach-venv`; missing OpenCLI is installed as `@jackwener/opencli` under `~/.agent-reach/tools/opencli`. Managed tools receive wrappers in `~/.local/bin`; unrelated same-name entries are rejected. If necessary, add wrappers to your current shell:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

The official Agent Reach skill is registered in an isolated temporary HOME only when `~/.agents/skills/agent-reach/SKILL.md` is missing. Its missing files are copied into that target without replacing custom files or other clients' skills. Repeated installs update only the marked Douyin routing section.

Install and enable the [official OpenCLI Chrome extension](https://chromewebstore.google.com/detail/opencli/ildkmabpimmkaediidaifkhjpohdnifk), keep Chrome running, open [Douyin](https://www.douyin.com/), and log in manually in that browser. The extension daemon starts on demand; no cookie export is needed. Software installation alone does not verify search access. `check` validates binaries, the Douyin adapter, and `opencli doctor` connectivity; `check --query` additionally performs a real search and requires nonempty valid JSON with usable video results. Bridge, authentication, timeout, empty-result, and invalid-output failures return nonzero with diagnostics. Agent Reach doctor does not include a Douyin channel, and unrelated channel failures do not need to pass.

For direct search and adapter discovery:

```bash
opencli list
opencli douyin search --help
opencli douyin search "keyword" --limit 10 -f json
```

`--limit` supports 1..30. Search plays, comments, and shares are placeholder zeros, not measured metrics.
