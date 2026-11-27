# Compatibility matrix

Goal: **IPv4 preferred, IPv6 retained as fallback**, with the system resolver policy as the reference whenever practical.

| Component | Current behavior relevant to DSPG | `/etc/gai.conf` authority | DSPG action |
|---|---|---:|---|
| glibc `getaddrinfo()` | System destination-address selection | Yes | Baseline |
| GNU Wget | By default uses returned address order; also has `--prefer-family=IPv4` without disabling IPv6 | Usually yes | Test; no patch by default |
| Python `socket` / `asyncio` | `socket` wraps system `getaddrinfo()`; asyncio Happy Eyeballs interleaves from resolver order when configured | Yes on normal Unix builds | Baseline/test |
| curl/libcurl 8.10+ | Happy Eyeballs explicitly starts IPv6 first; curl lists failure to honor `gai.conf` as a known bug | No | Debian source patch available |
| Git over HTTP(S) | Uses libcurl | Inherits libcurl | Covered when dynamically using patched libcurl |
| Go `net` | Unix normally prefers pure-Go resolver; it has its own minimal RFC 6724 policy table | Often no | Test; per-process `GODEBUG=netdns=cgo` when supported |
| Node.js 20+ `net` | `autoSelectFamily` defaults true and attempts first AAAA, then first A | No for the connection ordering | Test/report; no exact safe global fix yet |
| Bun `fetch()` | 2026 reports show DNS result-order controls not reaching fetch; related issues remain relevant | No / path-dependent | Test/report |
| Java | Has explicit IPv4/IPv6 properties; `java.net.preferIPv6Addresses=system` preserves system order | Configurable | Test both default and `system` mode |
| Rust `std::net` | Tries `ToSocketAddrs` results sequentially | Resolver-dependent | Test |
| Rust `hyper-util` / `reqwest` | `hyper-util` 0.1.13 briefly forced IPv6-first, but 0.1.14 restored resolver order; current reqwest 0.13.5 with `hickory-dns` explicitly prefers IPv6 | Library/version-specific | Version-aware report; source-level guidance only |
| Chromium | Own Happy Eyeballs stack with IPv6 fallback timer | Browser stack decides | Observe/report only |
| Firefox | Own Happy Eyeballs implementation; current work uses dual-stack IPv6 preference | Browser stack decides | Observe/report only |

## Why Node is not auto-patched

Node's current `autoSelectFamily` behavior is not merely DNS ordering: with automatic family selection enabled, its documented connection sequence starts with an AAAA candidate and then an A candidate. Setting `--dns-result-order=ipv4first` therefore does not provide the same guarantee as “resolver order is authoritative”. Disabling family autoselection can make IPv4 first, but it also changes fallback semantics, so DSPG does not call that an equivalent fix.

## Why Go is conditional

Go can resolve through either its native Go resolver or the platform resolver. On Unix, the native resolver is normally preferred and applies Go's own RFC 6724 sorting. `GODEBUG=netdns=cgo` asks a cgo-capable binary to use the native platform resolver (`getaddrinfo`) instead. Statically built `netgo` binaries may not support that path; DSPG therefore exposes it as a wrapper rather than a global mutation.

## Research references

- curl known bugs: https://curl.se/docs/knownbugs.html
- curl Happy Eyeballs behavior: https://curl.se/libcurl/c/CURLOPT_HAPPY_EYEBALLS_TIMEOUT_MS.html
- GNU Wget `--prefer-family`: https://www.gnu.org/software/wget/manual/html_node/Download-Options.html
- Python socket/getaddrinfo: https://docs.python.org/3/library/socket.html
- Go resolver selection: https://go.dev/src/net/conf.go
- Go RFC 6724 table: https://go.dev/src/net/addrselect.go
- Node net autoSelectFamily: https://nodejs.org/api/net.html
- Node DNS result order: https://nodejs.org/api/dns.html
- Java networking properties: https://docs.oracle.com/en/java/javase/24/core/java-networking.html
- Bun issue #39902: https://github.com/oven-sh/bun/issues/39902
- Bun issue #40178: https://github.com/oven-sh/bun/issues/40178
- hyper-util releases/changelog (0.1.13 IPv6-first; 0.1.14 resolver-order restore): https://github.com/hyperium/hyper-util/releases
- reqwest changelog: https://github.com/seanmonstar/reqwest/blob/master/CHANGELOG.md
- Chromium Happy Eyeballs work: https://chromium.googlesource.com/chromium/src/+/afaaf04d7285de26209088c2fc336304276b7200
- Firefox Happy Eyeballs tracking example: https://bugzilla.mozilla.org/show_bug.cgi?id=2025276
