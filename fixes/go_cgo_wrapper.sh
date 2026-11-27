#!/usr/bin/env bash
set -Eeuo pipefail
(($#)) || { echo "Usage: $0 command [args...]" >&2; exit 2; }
old="${GODEBUG:-}"
new=""
IFS=',' read -ra parts <<< "$old"
for p in "${parts[@]}"; do
  [[ -z "$p" || "$p" == netdns=* ]] && continue
  new="${new:+$new,}$p"
done
export GODEBUG="${new:+$new,}netdns=cgo"
exec "$@"
