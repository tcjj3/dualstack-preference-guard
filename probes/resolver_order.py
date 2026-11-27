#!/usr/bin/env python3
import json, socket, sys
host = sys.argv[1] if len(sys.argv) > 1 else "ip.sb"
port = int(sys.argv[2]) if len(sys.argv) > 2 else 443
seen = set(); out = []
for ai in socket.getaddrinfo(host, port, socket.AF_UNSPEC, socket.SOCK_STREAM):
    fam, ip = ai[0], ai[4][0]
    key = (fam, ip)
    if key in seen: continue
    seen.add(key)
    out.append({"family": 4 if fam == socket.AF_INET else 6 if fam == socket.AF_INET6 else fam, "address": ip})
print(json.dumps({"host": host, "port": port, "addresses": out}, ensure_ascii=False))
