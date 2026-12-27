#!/usr/bin/env bash
set -euo pipefail

repo=https://github.com/easyeda/easyeda-cli-skill.git
index=https://prodocs.lceda.cn/cn/faq/client-version/
skill_dir="$HOME/.agents/skills/easyeda-cli"
detector=scripts/detect-easyeda-cli.sh
minimum=4.1.118

die() { echo "Error: $*" >&2; exit 1; }

usage() {
  echo "Usage: $0 [--proxy [URL]] [--update] [--version X.Y.Z] | --check | --help"
  echo "Install missing LCEDA Pro (Ubuntu amd64) and easyeda-cli in ~/.agents/skills."
  echo "Downloads are direct by default. --proxy runs clashon when available, otherwise uses the environment."
  echo "--proxy URL uses a credential-free proxy directly, without starting Clash."
  echo "--update refreshes both, --version selects a client release (no downgrade)."
  echo "--check verifies installation. CLI startup and detector failures only warn (no downloads)."
}

resolve_proxy() {
  local -
  local loader="$HOME/clashctl/scripts/cmd/clashctl.sh"
  set +eu +o pipefail
  if [[ -f $loader ]]; then
    # shellcheck disable=SC1090
    source "$loader" >&2 || return 1
  fi
  if declare -F clashon >/dev/null; then
    unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy ALL_PROXY
    clashon >&2 || return 1
  elif [[ -f $loader ]]; then
    return 1
  fi
  printf '%s' "${https_proxy:-${HTTPS_PROXY:-${http_proxy:-${HTTP_PROXY:-${all_proxy:-${ALL_PROXY:-}}}}}}"
}

installed_version() {
  dpkg-query -W -f='${db:Status-Status} ${Version}\n' lceda-pro 2>/dev/null |
    awk '$1 == "installed" {print $2}' || true
}

validate_skill() {
  [[ -f "$1/$detector" && -s "$1/$detector" && -f "$1/SKILL.md" ]] &&
    grep -qx 'name: easyeda-cli' "$1/SKILL.md" &&
    bash -n "$1/$detector" || die "Invalid easyeda-cli skill: $1"
}

check_install() {
  local current cli
  current=$(installed_version)
  echo "lceda-pro: ${current:-missing}"
  echo "Skill: $skill_dir"
  dpkg --compare-versions "$current" ge "$minimum" || die "Need lceda-pro >= $minimum"
  cli=$(type -P lceda-pro) && [[ -f "$cli" && -x "$cli" ]] ||
    die "lceda-pro missing or not executable in PATH (check /usr/local/bin)"
  echo "$cli"
  validate_skill "$skill_dir"
  echo "Installation verified: lceda-pro and easyeda-cli."
}

# Even --help starts Electron. Only launch it for an explicit runtime check.
check_runtime() {
  local errors
  if ! errors=$(ulimit -c 0; { timeout 20 lceda-pro --help >/dev/null; } 2>&1); then
    if [[ $errors == *setuid_sandbox_host* || $errors == *sandbox_host_linux.cc* ]]; then
      echo "Warning: Chromium sandbox startup failed in this terminal. CLI unavailable here." >&2
    else
      echo "Warning: lceda-pro --help failed in this terminal." >&2
      [[ -z $errors ]] || printf '%s\n' "$errors" >&2
    fi
    return 0
  fi
  if ! bash "$skill_dir/$detector" --text; then
    echo "Warning: CLI started, but the official detector could not confirm usability here." >&2
  fi
}

download() {
  curl -q --proxy "$proxy" --fail --silent --show-error --location --proto '=https' --retry 2 -o "$2" "$1"
}

install_client() {
  local current target deb
  current=$(installed_version)
  target=$version
  if [[ -z "$target" ]]; then
    if [[ "$update" == no ]] && dpkg --compare-versions "$current" ge "$minimum"; then
      return
    fi
    download "$index" "$tmp/releases"
    target=$(grep -oE 'https://image\.lceda\.cn/files/lceda-pro_[0-9]+\.[0-9]+\.[0-9]+_amd64\.deb' "$tmp/releases" |
      cut -d_ -f2 | sort -Vu | tail -1) || die "Cannot parse release list. Try --version X.Y.Z"
  fi
  dpkg --compare-versions "$target" ge "$minimum" || die "Need version >= $minimum"
  if dpkg --compare-versions "$current" ge "$target"; then
    [[ -z "$version" || "$current" == "$target" ]] || die "Refusing downgrade from $current"
    return
  fi

  deb="$tmp/lceda-pro_${target}_amd64.deb"
  echo "Downloading LCEDA Pro $target"
  download "https://image.lceda.cn/files/${deb##*/}" "$deb"
  [[ $(dpkg-deb -f "$deb" Package) == lceda-pro &&
     $(dpkg-deb -f "$deb" Version) == "$target" &&
     $(dpkg-deb -f "$deb" Architecture) == amd64 ]] || die "Unexpected package metadata"

  # Let APT's _apt user traverse the temporary directory to read the public DEB.
  chmod 711 "$tmp"
  chmod 644 "$deb"
  # The vendor postinst can reboot immediately if this debconf value is true.
  printf '%s\n' 'lceda-pro lceda-pro/reboot boolean false' | sudo debconf-set-selections
  sudo DEBIAN_FRONTEND=noninteractive apt-get "${apt_args[@]}" install -y --no-remove "$deb"
  chmod 700 "$tmp"
  [[ $(installed_version) == "$target" ]] || die "Failed to install $target"
}

install_skill() {
  local status
  if [[ -e "$skill_dir" || -L "$skill_dir" ]]; then
    if [[ "$update" == yes ]]; then
      [[ -d "$skill_dir/.git" && $(git -C "$skill_dir" remote get-url origin) == "$repo" ]] ||
        die "Only official Git installations can be updated: $skill_dir"
      status=$(git -C "$skill_dir" status --porcelain) ||
        die "Cannot check Git status: $skill_dir"
      [[ -z "$status" ]] ||
        die "Only clean official Git installations can be updated: $skill_dir"
      git "${git_args[@]}" -C "$skill_dir" pull --ff-only origin HEAD
    fi
    return
  fi
  git "${git_args[@]}" clone "$repo" "$tmp/skill"
  validate_skill "$tmp/skill"
  mkdir -p "${skill_dir%/*}"
  mv -T "$tmp/skill" "$skill_dir"
}

proxy=
update=no
version=
while (( $# )); do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --check) [[ $# == 1 && "$update" == no && -z "$version$proxy" ]] || die "Use --check alone"
             check_install; check_runtime; exit 0 ;;
    --proxy)
      proxy=auto
      if [[ $# -gt 1 && $2 != -* ]]; then
        proxy=$2
        [[ $proxy == *://* ]] || die "Expected --proxy URL"
        shift
      fi
      ;;
    --update) update=yes ;;
    --version) [[ ${2:-} =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Expected X.Y.Z"
               version=$2; shift ;;
    *) usage >&2; exit 1 ;;
  esac
  shift
done

(( EUID != 0 )) || die "Run as your normal user, without sudo"
[[ $(dpkg --print-architecture) == amd64 ]] || die "Only amd64 is supported"
if [[ $proxy == auto ]]; then
  proxy=$(resolve_proxy) || die "Unable to load clashctl or start Clash"
  [[ -n $proxy ]] || die "No proxy configured. Check clashproxy or use --proxy URL"
fi
if [[ -n $proxy && ! $proxy =~ ^(https?|socks5h)://[^/@?#[:space:]]+/?$ ]]; then
  die "Expected HTTP, HTTPS or SOCKS5H proxy URL without credentials"
fi
# Keep the selected route local to this process, including git pull and sudo APT.
unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy ALL_PROXY no_proxy NO_PROXY
if [[ -z "$proxy" ]]; then
  export no_proxy='*' NO_PROXY='*'
fi
git_args=(-c "http.proxy=$proxy" -c "http.$repo.proxy=$proxy" -c "remote.origin.proxy=$proxy")
apt_args=(-o "Acquire::http::Proxy=${proxy:-DIRECT}" -o "Acquire::https::Proxy=${proxy:-DIRECT}")

missing=()
for cmd in git curl debconf-set-selections; do
  command -v "$cmd" >/dev/null || missing+=("${cmd/debconf-set-selections/debconf}")
done
if (( ${#missing[@]} )); then
  sudo apt-get "${apt_args[@]}" install -y --no-remove "${missing[@]}"
fi

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
install_client
install_skill
check_install
echo "Restart Codex to load easyeda-cli. CLI startup was not tested. Run: $0 --check"
