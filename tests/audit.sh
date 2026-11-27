#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
URL="https://ip.sb"; JSON_OUT=""; HOST=""; PORT=""
while (($#)); do
 case "$1" in
  --url) URL="$2"; shift 2;;
  --json) JSON_OUT="$2"; shift 2;;
  -h|--help) echo "Usage: $0 [--url https://ip.sb] [--json report.json]"; exit 0;;
  *) echo "Unknown option: $1" >&2; exit 2;;
 esac
done
read -r HOST PORT < <(python3 - "$URL" <<'PY'
from urllib.parse import urlsplit
import sys
u=urlsplit(sys.argv[1] if '://' in sys.argv[1] else 'https://'+sys.argv[1])
print(u.hostname or 'ip.sb', u.port or (443 if u.scheme=='https' else 80))
PY
)
family(){ python3 - "$1" <<'PY'
import ipaddress,sys
try: print(ipaddress.ip_address(sys.argv[1].strip().split('%')[0]).version)
except Exception: print('')
PY
}
version_one(){ "$@" 2>/dev/null | head -n1 | tr '\t|' '  '; }
BASE_JSON="$(python3 "$ROOT/probes/resolver_order.py" "$HOST" "$PORT" 2>/dev/null || echo '{"addresses":[]}')"
BASE_FAM="$(python3 - "$BASE_JSON" <<'PY'
import json,sys
x=json.loads(sys.argv[1]); print(x['addresses'][0]['family'] if x.get('addresses') else '')
PY
)"
printf 'DualStackPreferenceGuard audit\nTarget: %s (%s:%s)\nResolver first family: IPv%s\n\n' "$URL" "$HOST" "$PORT" "${BASE_FAM:-?}"
printf '%-16s %-10s %-45s %-20s %s\n' COMPONENT FAMILY REMOTE STATUS VERSION
printf '%-16s %-10s %-45s %-20s %s\n' '----------------' '--------' '---------------------------------------------' '--------------------' '-------'
TMP="$(mktemp)"; trap 'rm -f "$TMP" "${GO_TMP:-}" "${RUST_BIN:-}"' EXIT
record(){
 local comp="$1" ip="$2" ver="$3" note="${4:-}" fam status
 fam="$(family "$ip")"
 if [[ -z "$ip" || -z "$fam" ]]; then status="ERROR/UNKNOWN"; fam="-"
 elif [[ -n "$BASE_FAM" && "$fam" == "$BASE_FAM" ]]; then status="RESPECTS_BASELINE"
 else status="OVERRIDES_BASELINE"; fi
 printf '%-16s %-10s %-45s %-20s %s\n' "$comp" "IPv$fam" "${ip:-<none>}" "$status" "$ver"
 printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$comp" "$fam" "$ip" "$status" "$ver" "$note" >> "$TMP"
}
# libc/Python baseline socket
pyip="$(python3 - "$HOST" "$PORT" <<'PY' 2>/dev/null || true
import socket,sys
s=socket.create_connection((sys.argv[1],int(sys.argv[2])),8); print(s.getpeername()[0]); s.close()
PY
)"; record python "$pyip" "$(python3 --version 2>&1)" "socket.create_connection"
pyip="$(timeout 12 python3 "$ROOT/probes/python_asyncio.py" "$HOST" "$PORT" 2>/dev/null || true)"; record python-asyncio "$pyip" "$(python3 --version 2>&1)" "asyncio Happy Eyeballs, resolver-first interleave"
if command -v wget >/dev/null; then
 out="$(wget -S --spider --timeout=8 "$URL" 2>&1 || true)"; ip="$(printf '%s\n' "$out" | sed -nE 's/.*\|([^|]+)\|:[0-9]+.*/\1/p' | head -n1)"; record wget "$ip" "$(wget --version 2>/dev/null | head -n1)" "default address order"
 out="$(wget --prefer-family=IPv4 -S --spider --timeout=8 "$URL" 2>&1 || true)"; ip="$(printf '%s\n' "$out" | sed -nE 's/.*\|([^|]+)\|:[0-9]+.*/\1/p' | head -n1)"; record wget-pref-v4 "$ip" "$(wget --version 2>/dev/null | head -n1)" "IPv4 preferred, IPv6 still allowed"
fi
if command -v curl >/dev/null; then
 ip="$(curl -fsS --connect-timeout 8 --max-time 10 -o /dev/null -w '%{remote_ip}' "$URL" 2>/dev/null || true)"; record curl "$ip" "$(curl --version 2>/dev/null | head -n1)" "libcurl actual remote_ip"
fi
if command -v node >/dev/null; then
 ip="$(timeout 12 node "$ROOT/probes/node_socket.js" "$HOST" "$PORT" 2>/dev/null || true)"; record node "$ip" "$(node --version 2>/dev/null)" "net.createConnection autoSelectFamily default"
fi
if command -v go >/dev/null; then
 ip="$(timeout 30 go run "$ROOT/probes/go_socket.go" "$HOST" "$PORT" 2>/dev/null || true)"; record go "$ip" "$(go version 2>/dev/null)" "net.Dial default resolver"
 ip="$(timeout 30 "$ROOT/fixes/go_cgo_wrapper.sh" go run "$ROOT/probes/go_socket.go" "$HOST" "$PORT" 2>/dev/null || true)"; record go-cgo "$ip" "$(go version 2>/dev/null)" "GODEBUG=netdns=cgo"
fi
if command -v java >/dev/null; then
 ip="$(timeout 20 java "$ROOT/probes/Probe.java" "$HOST" "$PORT" 2>/dev/null || true)"; record java "$ip" "$(java -version 2>&1 | head -n1)" "java.net.Socket"
 ip="$(timeout 20 java -Djava.net.preferIPv6Addresses=system "$ROOT/probes/Probe.java" "$HOST" "$PORT" 2>/dev/null || true)"; record java-system "$ip" "$(java -version 2>&1 | head -n1)" "preferIPv6Addresses=system"
fi
if command -v bun >/dev/null; then
 ip="$(timeout 12 bun "$ROOT/probes/node_socket.js" "$HOST" "$PORT" 2>/dev/null || true)"; record bun-net "$ip" "$(bun --version 2>/dev/null)" "node:net compatibility path"
 ip="$(timeout 12 bun "$ROOT/probes/bun_fetch.js" "$URL" 2>/dev/null || true)"; record bun-fetch "$ip" "$(bun --version 2>/dev/null)" "fetch egress body; proxy may affect result"
fi
if command -v rustc >/dev/null; then
 RUST_BIN="$(mktemp /tmp/dspg-rust.XXXXXX)"; rm -f "$RUST_BIN"
 if rustc -O "$ROOT/probes/rust_socket.rs" -o "$RUST_BIN" >/dev/null 2>&1; then ip="$(timeout 12 "$RUST_BIN" "$HOST" "$PORT" 2>/dev/null || true)"; record rust-std "$ip" "$(rustc --version 2>/dev/null)" "std::net sequential ToSocketAddrs"; fi
fi
printf '\nResolver order:\n'
python3 - "$BASE_JSON" <<'PY'
import json,sys
x=json.loads(sys.argv[1])
for i,a in enumerate(x.get('addresses',[]),1): print(f"  {i:2d}. IPv{a['family']} {a['address']}")
PY
if [[ -n "$JSON_OUT" ]]; then
 python3 - "$TMP" "$URL" "$HOST" "$PORT" "$BASE_JSON" "$JSON_OUT" <<'PY'
import csv,json,sys
p,url,host,port,base,out=sys.argv[1:]
rows=[]
with open(p,newline='') as f:
 for r in csv.reader(f,delimiter='\t'):
  if len(r)>=6: rows.append(dict(component=r[0],family=(int(r[1]) if r[1].isdigit() else None),remote=r[2],status=r[3],version=r[4],note=r[5]))
data={"target":{"url":url,"host":host,"port":int(port)},"resolver":json.loads(base),"results":rows}
with open(out,'w') as f: json.dump(data,f,indent=2,ensure_ascii=False)
print(f"\nJSON report: {out}")
PY
fi
