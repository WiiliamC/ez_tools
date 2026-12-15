#!/usr/bin/env bash
# Ubuntu 24.04 x86_64: Android command-line development environment.
set -euo pipefail

TOOLS_ZIP=commandlinetools-linux-11076708_latest.zip

usage() {
  cat <<'HELP'
Usage: ./install_android_sdk.sh [--prefix DIR] [--accept-licenses]

Install an Android command-line development environment on Ubuntu 24.04 x86_64.
Run as your normal user; only APT uses sudo. Default: $HOME/Android/dev
  --prefix DIR        Dedicated installation directory (outside any Git repo)
  --accept-licenses   Automatically accept Android SDK package licenses
  --skip-system-packages  Verify existing APT dependencies without sudo
  --sdk-proxy HOST PORT  HTTP proxy for SDK Manager (curl uses HTTPS_PROXY)
  -h, --help          Show help

Installs OpenJDK 11/17, Android API 33, Build Tools 30.0.3, adb and Gradle 7.4.
Creates env.sh; leaves shell startup files alone.
Downloads require access to Google and Gradle distribution servers.
Does not download third-party SDKs or projects. Android Studio is not installed.
HELP
}
log() { printf '[android-sdk] %s\n' "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }
# Keep partial archives across invocations. Promote only completed transfers.
download() {
  local url=$1 destination=$2 attempt status
  [[ ! -f "$destination" ]] || { log "Using cached $(basename -- "$destination")"; return 0; }
  for attempt in 1 2 3; do
    log "Downloading $(basename -- "$destination") (attempt $attempt; resuming cached partial file)"
    if curl --fail --location --show-error --connect-timeout 20 \
        --speed-limit 1024 --speed-time 120 --continue-at - "$url" -o "$destination.part"; then
      mv -- "$destination.part" "$destination"
      return 0
    else
      status=$?
    fi
    # Server does not support the requested Range: restart once on the next attempt.
    if [[ $status == 33 || $status == 36 ]]; then rm -f -- "$destination.part"; fi
  done
  log "Download failed; partial file retained: $destination.part" >&2
  return 1
}

verify_tools() {
  python3 - "$1" "$2" "$TOOLS_ZIP" <<'PY'
import hashlib, sys, xml.etree.ElementTree as ET
from pathlib import Path
xml, archive, name = sys.argv[1:]
for item in ET.parse(xml).iter('archive'):
    if item.findtext('complete/url') == name:
        checksum = item.find('complete/checksum')
        algorithm = checksum.get('type', 'sha1').replace('-', '').lower()
        if algorithm not in ('sha1', 'sha256'):
            raise SystemExit('Unsupported Google archive checksum type')
        digest = hashlib.new(algorithm, Path(archive).read_bytes()).hexdigest()
        if digest != checksum.text.strip().lower():
            raise SystemExit('Android command-line tools checksum mismatch')
        break
else:
    raise SystemExit('Pinned command-line tools missing from Google metadata')
PY
}

run_sdkmanager() {
  JAVA_HOME="$tools_java" "$sdk/cmdline-tools/12.0/bin/sdkmanager" "--sdk_root=$sdk" "${sdk_proxy_args[@]}" "$@"
}

check_outside_git() {
  local ancestor=$1
  while [[ ! -d $ancestor ]]; do ancestor=$(dirname -- "$ancestor"); done
  if git -C "$ancestor" rev-parse --git-dir >/dev/null 2>&1; then
    die 'Install outside Git repositories to keep generated state private.'
  fi
}

main() {
  local prefix="${HOME}/Android/dev" accept=false skip_system=false
  local -a sdk_proxy_args=()
  while (($#)); do
    case "$1" in
      --prefix) (($# >= 2)) && [[ -n "$2" && "$2" != --* ]] || die '--prefix requires a directory'; prefix=$2; shift 2 ;;
      --accept-licenses) accept=true; shift ;;
      --skip-system-packages) skip_system=true; shift ;;
      --sdk-proxy)
        (($# >= 3)) || die '--sdk-proxy requires HOST PORT'
        [[ $2 =~ ^[a-zA-Z0-9.-]+$ && $3 =~ ^[0-9]{1,5}$ ]] || die 'Invalid proxy host or port'
        ((10#$3 >= 1 && 10#$3 <= 65535)) || die 'Proxy port must be 1-65535'
        sdk_proxy_args=(--proxy=http "--proxy_host=$2" "--proxy_port=$3")
        shift 3 ;;

      -h|--help) usage; return ;;
      *) die "Unknown argument: $1" ;;
    esac
  done
  local required
  for required in git flock realpath sudo; do
    command -v "$required" >/dev/null 2>&1 || die "Missing prerequisite: $required"
  done
  [[ $EUID -ne 0 ]] || die 'Run as your normal user, without sudo.'
  [[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || die 'Requires Linux x86_64.'
  # shellcheck disable=SC1091
  source /etc/os-release
  [[ ${ID:-} == ubuntu && ${VERSION_ID:-} == 24.04 ]] || die 'Requires Ubuntu 24.04.'
  [[ "$prefix" != *$'\n'* && "$prefix" != *$'\r'* && "$prefix" != *:* ]] || die 'Invalid installation path.'
  prefix=$(realpath -m -- "$prefix")
  [[ $prefix != / && $prefix != "$HOME" ]] || die 'Use a dedicated installation directory.'
  check_outside_git "$prefix"
  mkdir -p "$prefix"
  exec 9>"$prefix/.install.lock"
  flock -n 9 || die 'Another installation is running.'
  local sdk="$prefix/sdk" cache="$prefix/downloads"
  mkdir -p "$cache"
  local tools_java=/usr/lib/jvm/java-17-openjdk-amd64
  local build_java=/usr/lib/jvm/java-11-openjdk-amd64
  local gradle="$prefix/gradle-7.4/bin/gradle"
  local work
  work=$(mktemp -d "$prefix/.install.XXXXXX")
  cleanup_work=$work
  trap 'rm -rf -- "$cleanup_work"' EXIT
  local -a system_packages=(ca-certificates curl unzip git python3 openjdk-11-jdk openjdk-17-jdk android-sdk-platform-tools-common)
  if $skip_system; then
    local package
    for package in "${system_packages[@]}"; do
      [[ $(dpkg-query -W -f='${Status}' "$package" 2>/dev/null) == 'install ok installed' ]] || die "Missing system dependency: $package; run without --skip-system-packages."
    done
    log 'Existing system dependencies verified.'
  else
    log 'Installing system dependencies (sudo is used only for APT).'
    sudo apt-get update
    sudo apt-get install -y "${system_packages[@]}"
  fi

  if [[ ! -x "$sdk/cmdline-tools/12.0/bin/sdkmanager" ]]; then
    [[ ! -e "$sdk/cmdline-tools/12.0" ]] || die 'Incomplete tools directory; move it aside before retrying.'
    download https://dl.google.com/android/repository/repository2-1.xml "$work/repository.xml"
    download "https://dl.google.com/android/repository/$TOOLS_ZIP" "$cache/$TOOLS_ZIP"
    if ! verify_tools "$work/repository.xml" "$cache/$TOOLS_ZIP"; then
      rm -f -- "$cache/$TOOLS_ZIP"
      die 'Tools verification failed; removed cached archive. Rerun to download again.'
    fi
    unzip -q "$cache/$TOOLS_ZIP" -d "$work/tools"
    mkdir -p "$sdk/cmdline-tools"
    mv "$work/tools/cmdline-tools" "$sdk/cmdline-tools/12.0"
  fi
  if $accept; then
    # yes exits with SIGPIPE when sdkmanager closes stdin; retain sdkmanager's status.
    local statuses
    set +e
    yes | run_sdkmanager --licenses
    statuses=("${PIPESTATUS[@]}")
    set -e
    [[ ${statuses[1]} == 0 ]] || die 'SDK license acceptance failed.'
  else
    run_sdkmanager --licenses
  fi
  run_sdkmanager 'platform-tools' 'platforms;android-33' 'build-tools;30.0.3'

  if [[ ! -x "$gradle" ]]; then
    [[ ! -e "$prefix/gradle-7.4" ]] || die 'Incomplete Gradle directory; move it aside before retrying.'
    download https://repo.huaweicloud.com/gradle/gradle-7.4-bin.zip "$cache/gradle-7.4-bin.zip"
    download https://services.gradle.org/distributions/gradle-7.4-bin.zip.sha256 "$work/gradle.sha256"
    local checksum
    checksum=$(tr -d '\r\n' < "$work/gradle.sha256")
    [[ $checksum =~ ^[[:xdigit:]]{64}$ ]] || die 'Invalid Gradle checksum.'
    if ! printf '%s  %s\n' "$checksum" "$cache/gradle-7.4-bin.zip" | sha256sum --check --status; then
      rm -f -- "$cache/gradle-7.4-bin.zip"
      die 'Gradle checksum mismatch; removed cached archive. Rerun to download again.'
    fi
    unzip -q "$cache/gradle-7.4-bin.zip" -d "$work/gradle"
    mv "$work/gradle/gradle-7.4" "$prefix/gradle-7.4"
  fi

  {
    printf 'export JAVA_HOME=%q\n' "$build_java"
    printf 'export ANDROID_HOME=%q\n' "$sdk"
    printf 'export ANDROID_SDK_ROOT=%q\n' "$sdk"
    printf 'export PATH=%q:"$PATH"\n' "$build_java/bin:$prefix/gradle-7.4/bin:$prefix/bin:$sdk/platform-tools"
  } > "$work/env.sh"
  mkdir -p "$prefix/bin"
  # sdkmanager 12 uses Java 17; Java 11 is the default for legacy Gradle projects.
  {
    printf '#!/usr/bin/env bash\n'
    printf 'export JAVA_HOME=%q\n' "$tools_java"
    printf 'exec %q --sdk_root=%q' "$sdk/cmdline-tools/12.0/bin/sdkmanager" "$sdk"
    if ((${#sdk_proxy_args[@]})); then printf ' %q' "${sdk_proxy_args[@]}"; fi
    printf ' "$@"\n'
  } > "$prefix/bin/sdkmanager"
  chmod +x "$prefix/bin/sdkmanager"
  mv "$work/env.sh" "$prefix/env.sh"
  export JAVA_HOME="$build_java" ANDROID_HOME="$sdk" ANDROID_SDK_ROOT="$sdk"
  "$sdk/platform-tools/adb" version
  "$gradle" --version
  run_sdkmanager --version
  [[ -s "$sdk/platforms/android-33/android.jar" && -x "$sdk/build-tools/30.0.3/aapt2" ]] || die 'Required Android platform or Build Tools are missing.'
  log 'Development tools installed and checked. No project was downloaded or built.'
  printf 'Enable this environment: source %q\n' "$prefix/env.sh"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
