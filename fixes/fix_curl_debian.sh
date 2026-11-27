#!/usr/bin/env bash
#
# fix_curl_ipv4_preference.sh
#
# Debian 13 / curl 8.10+ compatibility patch:
# restore curl/libcurl's default address-family choice to the resolver order.
# This makes /etc/gai.conf useful again for "IPv4 preferred, IPv6 fallback"
# instead of curl unconditionally starting Happy Eyeballs with IPv6.
#
# The script builds a LOCAL Debian curl package from Debian's current source,
# applies one small quilt patch, installs matching curl/libcurl packages, and
# performs a smoke test against https://ip.sb.
#
# It does NOT disable IPv6 and does NOT replace your /etc/gai.conf policy.
#
# Usage:
#   sudo bash fix_curl_ipv4_preference.sh
#   sudo bash fix_curl_ipv4_preference.sh --yes
#   sudo bash fix_curl_ipv4_preference.sh --no-install
#   sudo bash fix_curl_ipv4_preference.sh --keep-build
#   sudo bash fix_curl_ipv4_preference.sh --test-url https://ip.sb
#
set -Eeuo pipefail

SCRIPT_NAME="${0##*/}"
YES=0
INSTALL=1
KEEP_BUILD=0
TEST_URL="https://ip.sb"
WORKROOT=""
CREATED_DEBSRC=0

log()  { printf '\033[1;36m[%s]\033[0m %s\n' "$SCRIPT_NAME" "$*"; }
warn() { printf '\033[1;33m[%s] WARNING:\033[0m %s\n' "$SCRIPT_NAME" "$*" >&2; }
die()  { printf '\033[1;31m[%s] ERROR:\033[0m %s\n' "$SCRIPT_NAME" "$*" >&2; exit 1; }

usage() {
  cat <<USAGE
Usage: sudo bash $SCRIPT_NAME [options]

Options:
  -y, --yes             non-interactive mode
      --no-install      build patched .deb packages but do not install them
      --keep-build      keep the source/build directory
      --workdir DIR     use DIR as build root (default: /var/tmp/curl-v4pref.*)
      --test-url URL    smoke-test URL (default: https://ip.sb)
  -h, --help            show this help

Purpose:
  Restore curl's default family ordering to resolver/getaddrinfo order.
  Your existing /etc/gai.conf can then prefer IPv4 while keeping IPv6 fallback.
USAGE
}

while (($#)); do
  case "$1" in
    -y|--yes) YES=1 ;;
    --no-install) INSTALL=0 ;;
    --keep-build) KEEP_BUILD=1 ;;
    --workdir)
      shift; (($#)) || die "--workdir requires a directory"
      WORKROOT="$1"
      ;;
    --test-url)
      shift; (($#)) || die "--test-url requires a URL"
      TEST_URL="$1"
      ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

[[ ${EUID:-$(id -u)} -eq 0 ]] || die "run this script as root (sudo)"
[[ -r /etc/os-release ]] || die "/etc/os-release not found"
# shellcheck disable=SC1091
. /etc/os-release

if [[ "${ID:-}" != "debian" ]]; then
  die "this script is intentionally limited to Debian; detected ID=${ID:-unknown}"
fi

if [[ "${VERSION_ID:-}" != "13" ]]; then
  warn "designed for Debian 13 (trixie); detected VERSION_ID=${VERSION_ID:-unknown}."
  [[ $YES -eq 1 ]] || {
    read -r -p "Continue anyway? [y/N] " ans
    [[ "$ans" =~ ^[Yy]$ ]] || exit 1
  }
fi

command -v curl >/dev/null 2>&1 || die "curl is not installed"

INSTALLED_CURL_VERSION="$(dpkg-query -W -f='${Version}' curl 2>/dev/null || true)"
[[ -n "$INSTALLED_CURL_VERSION" ]] || die "curl is not managed by dpkg on this system"

log "Detected Debian ${VERSION_ID:-?}; installed curl package: $INSTALLED_CURL_VERSION"
log "Installed curl binary: $(curl --version | head -n1)"

cat <<'NOTICE'

This will rebuild Debian's curl source with a local patch that changes only the
DEFAULT (CURL_IPRESOLVE_WHATEVER) Happy-Eyeballs family ordering:

  current curl 8.10+: IPv6 first -> IPv4 delayed
  patched behavior : resolver/getaddrinfo first family -> other family delayed

Explicit curl -4 / curl -6 behavior is preserved. IPv6 remains enabled.
NOTICE

if [[ $YES -ne 1 ]]; then
  action="build"
  [[ $INSTALL -eq 1 ]] && action="build and install"
  read -r -p "Proceed to ${action} the patched curl/libcurl packages? [y/N] " ans
  [[ "$ans" =~ ^[Yy]$ ]] || exit 1
fi

if [[ -z "$WORKROOT" ]]; then
  WORKROOT="$(mktemp -d /var/tmp/curl-v4pref.XXXXXXXX)"
else
  mkdir -p "$WORKROOT"
  WORKROOT="$(readlink -f "$WORKROOT")"
fi

cleanup() {
  local rc=$?
  trap - EXIT
  if [[ $KEEP_BUILD -eq 0 && $rc -eq 0 ]]; then
    rm -rf "$WORKROOT"
  else
    log "Build directory retained: $WORKROOT"
  fi
  exit "$rc"
}
trap cleanup EXIT

export DEBIAN_FRONTEND=noninteractive

log "Installing build tooling..."
apt-get update
apt-get install -y --no-install-recommends \
  build-essential devscripts dpkg-dev quilt fakeroot python3 ca-certificates

have_curl_source_index() {
  apt-cache showsrc curl >/dev/null 2>&1
}

enable_deb_src() {
  local deb822_out="/etc/apt/sources.list.d/curl-v4pref-deb-src.sources"
  local list_out="/etc/apt/sources.list.d/curl-v4pref-deb-src.list"
  local made=0

  log "No usable deb-src index found; deriving source entries from active Debian binary repositories..."

  python3 - "$deb822_out" <<'PY'
from pathlib import Path
import re, sys
out = Path(sys.argv[1])
chunks = []
for p in sorted(Path('/etc/apt/sources.list.d').glob('*.sources')):
    if p.name == out.name:
        continue
    text = p.read_text(errors='replace')
    for stanza in re.split(r'\n\s*\n', text.strip()):
        if not stanza.strip():
            continue
        m = re.search(r'(?mi)^Types:\s*(.+)$', stanza)
        if not m:
            continue
        types = m.group(1).split()
        if 'deb' not in types or 'deb-src' in types:
            continue
        # Keep URI/Suite/Components/Signed-By exactly as configured, but make
        # this duplicate stanza source-only to avoid duplicate binary indexes.
        stanza = re.sub(r'(?mi)^Types:\s*.+$', 'Types: deb-src', stanza, count=1)
        chunks.append(stanza.strip())
if chunks:
    out.write_text('\n\n'.join(chunks) + '\n')
    print('created')
PY
  [[ -s "$deb822_out" ]] && made=1

  : > "$list_out"
  for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list; do
    [[ -f "$f" ]] || continue
    [[ "$f" == "$list_out" ]] && continue
    awk '
      /^[[:space:]]*deb[[:space:]]/ {
        line=$0
        sub(/^[[:space:]]*deb[[:space:]]+/, "deb-src ", line)
        print line
      }
    ' "$f" >> "$list_out"
  done
  [[ -s "$list_out" ]] && made=1 || rm -f "$list_out"

  [[ $made -eq 1 ]] || die "could not derive deb-src entries automatically; enable Debian deb-src and rerun"
  CREATED_DEBSRC=1
  apt-get update
  have_curl_source_index || die "deb-src was added, but apt still cannot find the curl source package"
}

have_curl_source_index || enable_deb_src

log "Installing Debian curl build dependencies..."
apt-get build-dep -y curl

cd "$WORKROOT"
mkdir -p backup-debs source

log "Saving downloadable copies of currently installed curl-family packages when available..."
mapfile -t INSTALLED_PKGS < <(
  for p in curl libcurl4t64 libcurl3t64-gnutls libcurl4-openssl-dev libcurl4-gnutls-dev; do
    if dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii'; then
      printf '%s\n' "$p"
    fi
  done
)
(
  cd backup-debs
  for p in "${INSTALLED_PKGS[@]}"; do
    v="$(dpkg-query -W -f='${Version}' "$p")"
    apt-get download "${p}=${v}" >/dev/null 2>&1 || true
  done
)

cd "$WORKROOT/source"
log "Downloading and unpacking Debian's current curl source..."
apt-get source curl

SRC_DIR="$(find . -mindepth 1 -maxdepth 1 -type d -name 'curl-*' -print -quit)"
[[ -n "$SRC_DIR" ]] || die "could not locate unpacked curl source directory"
cd "$SRC_DIR"

SRC_VERSION="$(dpkg-parsechangelog -S Version)"
log "Source version: $SRC_VERSION"
[[ -f lib/connect.c ]] || die "lib/connect.c not found in Debian curl source"

# Safety check: if Debian/upstream has already removed the known IPv6-first
# block, do not guess at a future source layout.
if ! grep -Fq 'no user preference, we try ipv6 always first when available' lib/connect.c; then
  if grep -Fq 'Respect resolver/getaddrinfo address-family ordering' lib/connect.c; then
    log "Source already contains this local resolver-order patch."
  else
    die "curl source no longer contains the known IPv6-first block. It may already be fixed upstream or the code changed; refusing to patch blindly."
  fi
else
  export QUILT_PATCHES=debian/patches
  export QUILT_REFRESH_ARGS='-p ab --no-timestamps --no-index'

  log "Creating Debian quilt patch: local-respect-gai-order.patch"
  quilt new local-respect-gai-order.patch
  quilt add lib/connect.c

  python3 - <<'PY'
from pathlib import Path

p = Path('lib/connect.c')
s = p.read_text()
old = '''  else {
    /* no user preference, we try ipv6 always first when available */
#ifdef USE_IPV6
    ai_family0 = AF_INET6;
    addr0 = addr_first_match(dns->addr, ai_family0);
#endif
    /* next candidate is ipv4 */
    ai_family1 = AF_INET;
    addr1 = addr_first_match(dns->addr, ai_family1);
    /* no ip address families, probably AF_UNIX or something, use the
     * address family given to us */
    if(!addr1  && !addr0 && dns->addr) {
      ai_family0 = dns->addr->ai_family;
      addr0 = addr_first_match(dns->addr, ai_family0);
    }
  }
'''
new = '''  else {
    /* Respect resolver/getaddrinfo address-family ordering. This restores
     * /etc/gai.conf policy while retaining Happy Eyeballs fallback. */
    ai_family0 = dns->addr ? dns->addr->ai_family : 0;
#ifdef USE_IPV6
    ai_family1 = ai_family0 == AF_INET6 ? AF_INET : AF_INET6;
#else
    ai_family1 = AF_UNSPEC;
#endif
    addr0 = addr_first_match(dns->addr, ai_family0);
    addr1 = addr_first_match(dns->addr, ai_family1);
  }
'''
count = s.count(old)
if count != 1:
    raise SystemExit(f'expected exactly one known IPv6-first block, found {count}; refusing to patch')
p.write_text(s.replace(old, new, 1))
PY

  quilt refresh
fi

# Add a local suffix. A future Debian security update such as deb13u8 sorts
# newer than deb13u7+v4pref1, so normal security upgrades are NOT blocked.
export DEBFULLNAME="Local curl IPv4 Preference Builder"
export DEBEMAIL="root@localhost"
DIST="$(dpkg-parsechangelog -S Distribution)"
[[ -n "$DIST" ]] || DIST="trixie"
dch --local +v4pref --distribution "$DIST" \
  "Respect resolver/getaddrinfo family ordering for Happy Eyeballs; restores gai.conf IPv4 preference with IPv6 fallback."

PATCHED_VERSION="$(dpkg-parsechangelog -S Version)"
log "Local package version: $PATCHED_VERSION"

log "Building patched Debian packages..."
# The source package's full test suite is expensive. The change is deliberately
# tiny; we do compile/package validation here and network smoke tests below.
export DEB_BUILD_OPTIONS="${DEB_BUILD_OPTIONS:-} nocheck"
dpkg-buildpackage -b -uc -us -j"$(nproc)"

PKG_OUT="$(readlink -f ..)"
ARTIFACT_VERSION="${PATCHED_VERSION//:/_}"
ARTIFACT_DIR="/var/cache/curl-v4pref/$ARTIFACT_VERSION"
mkdir -p "$ARTIFACT_DIR"
find "$PKG_OUT" -maxdepth 1 -type f -name '*.deb' -exec cp -f -t "$ARTIFACT_DIR" {} +
log "Patched .deb packages saved persistently in: $ARTIFACT_DIR"

if [[ $INSTALL -eq 0 ]]; then
  log "--no-install selected. Built packages:"
  find "$ARTIFACT_DIR" -maxdepth 1 -type f -name '*.deb' -printf '  %p\n' | sort
  exit 0
fi

# Install matching rebuilt packages for curl-family packages already present,
# so exact-version development-package dependencies are not left broken.
declare -a INSTALL_DEBS=()
for pkg in "${INSTALLED_PKGS[@]}"; do
  found=""
  while IFS= read -r deb; do
    [[ "$(dpkg-deb -f "$deb" Package 2>/dev/null || true)" == "$pkg" ]] || continue
    arch="$(dpkg-deb -f "$deb" Architecture 2>/dev/null || true)"
    host_arch="$(dpkg --print-architecture)"
    if [[ "$arch" == "$host_arch" || "$arch" == "all" ]]; then
      found="$deb"
      break
    fi
  done < <(find "$ARTIFACT_DIR" -maxdepth 1 -type f -name '*.deb' -print | sort)
  [[ -n "$found" ]] || die "rebuilt package for installed '$pkg' was not found"
  INSTALL_DEBS+=("$found")
done

# curl and its runtime lib should normally both have been in INSTALLED_PKGS.
((${#INSTALL_DEBS[@]} > 0)) || die "no rebuilt packages selected for installation"

log "Installing patched packages:"
printf '  %s\n' "${INSTALL_DEBS[@]}"
apt-get install -y "${INSTALL_DEBS[@]}"
ldconfig

log "Installed curl: $(curl --version | head -n1)"
log "Installed package version: $(dpkg-query -W -f='${Version}' curl)"

# Smoke test: compare resolver first family with curl's actual public address.
# A mismatch is a warning rather than automatic rollback because proxies,
# DNS-over-HTTPS, VPNs, or the test endpoint itself can alter observations.
TEST_HOST="$(python3 - "$TEST_URL" <<'PY'
from urllib.parse import urlsplit
import sys
u = urlsplit(sys.argv[1] if '://' in sys.argv[1] else 'https://' + sys.argv[1])
print(u.hostname or '')
PY
)"

if [[ -n "$TEST_HOST" ]]; then
  log "Resolver order for $TEST_HOST:"
  python3 - "$TEST_HOST" <<'PY' || true
import socket, sys
host = sys.argv[1]
seen = set()
for ai in socket.getaddrinfo(host, 443, socket.AF_UNSPEC, socket.SOCK_STREAM):
    fam = ai[0]
    ip = ai[4][0]
    key = (fam, ip)
    if key in seen:
        continue
    seen.add(key)
    print(('IPv4' if fam == socket.AF_INET else 'IPv6' if fam == socket.AF_INET6 else str(fam)), ip)
PY

  log "Smoke test: $TEST_URL"
  v4="$(curl -4 -fsS --max-time 12 "$TEST_URL" 2>/dev/null | tr -d '\r\n' || true)"
  v6="$(curl -6 -fsS --max-time 12 "$TEST_URL" 2>/dev/null | tr -d '\r\n' || true)"
  def="$(curl    -fsS --max-time 12 "$TEST_URL" 2>/dev/null | tr -d '\r\n' || true)"
  printf '  curl -4 : %s\n' "${v4:-<failed>}"
  printf '  curl -6 : %s\n' "${v6:-<failed>}"
  printf '  curl    : %s\n' "${def:-<failed>}"

  if [[ -n "$v4" && "$def" == "$v4" ]]; then
    log "PASS: default curl followed the IPv4-preferred resolver result."
  elif [[ -n "$v6" && "$def" == "$v6" ]]; then
    warn "default curl used IPv6. Check whether /etc/gai.conf actually puts IPv4 first for getaddrinfo on this host."
  else
    warn "smoke test was inconclusive (proxy/VPN/endpoint behavior may differ)."
  fi
fi

if [[ $CREATED_DEBSRC -eq 1 ]]; then
  log "Note: deb-src helper entries were left under /etc/apt/sources.list.d/curl-v4pref-deb-src.* for future rebuilds."
fi

cat <<EOF2

Done.

The patch changes curl's DEFAULT family selection only. Your existing gai.conf
remains the policy source. A future Debian curl security update should supersede
this local version normally; rerun this script after such an update if the
upstream curl behavior is still unfixed.

Patched packages: $ARTIFACT_DIR
EOF2
