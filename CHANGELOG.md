# Changelog

## 0.1.0 - 2026-11-27

- Initial public-project scaffold.
- Preserve the original `ipv4_first.sh` as a legacy baseline.
- Add safe/idempotent `gai.conf` apply and restore.
- Add Debian curl/libcurl resolver-order patch builder.
- Add Go cgo-resolver wrapper.
- Add behavioral audit probes for Python socket/asyncio, Wget (default and explicit IPv4 preference), curl, Node.js, Go, Java, Bun and Rust std when installed.
- Add compatibility/research matrix for additional IPv4/IPv6 preference divergences.

- Add contribution guidance and a structured behavior-divergence issue template.
