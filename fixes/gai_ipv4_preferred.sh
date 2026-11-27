#!/usr/bin/env bash
set -Eeuo pipefail
STATE_DIR=/var/lib/dspg
BACKUP_PTR="$STATE_DIR/gai.original"
TARGET=/etc/gai.conf
[[ ${EUID:-$(id -u)} -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
mkdir -p "$STATE_DIR"
case "${1:-apply}" in
  apply)
    if [[ ! -e "$BACKUP_PTR" ]]; then
      if [[ -e "$TARGET" ]]; then
        cp -a "$TARGET" "$STATE_DIR/gai.conf.original"
        printf '%s\n' "$STATE_DIR/gai.conf.original" > "$BACKUP_PTR"
      else
        printf '%s\n' "__ABSENT__" > "$BACKUP_PTR"
      fi
    fi
    cat > "$TARGET" <<'GAI'
# Managed by DualStackPreferenceGuard.
# IPv4 preferred while IPv6 remains available as fallback.
label       ::1/128        0
label       ::/0           1
label       2002::/16      2
label       ::/96          3
label       ::ffff:0:0/96  4
precedence  ::1/128        50
precedence  ::/0           40
precedence  2002::/16      30
precedence  ::/96          20
precedence  ::ffff:0:0/96  100
GAI
    echo "Applied IPv4-preferred gai.conf policy."
    ;;
  restore)
    [[ -f "$BACKUP_PTR" ]] || { echo "No DSPG backup recorded." >&2; exit 1; }
    src=$(cat "$BACKUP_PTR")
    if [[ "$src" == "__ABSENT__" ]]; then rm -f "$TARGET"; else cp -a "$src" "$TARGET"; fi
    rm -f "$BACKUP_PTR"
    echo "Restored pre-DSPG gai.conf state."
    ;;
  *) echo "Usage: $0 [apply|restore]" >&2; exit 2;;
esac
