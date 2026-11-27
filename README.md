# DualStackPreferenceGuard

**Keep dual stack. Make address-family preference observable and enforceable.**

DualStackPreferenceGuard (DSPG) is a small Linux toolkit for environments where the intended policy is:

> Prefer IPv4 when both families are usable, but keep IPv6 available as a fallback.

Modern applications increasingly implement their own DNS, RFC 6724 sorting, or Happy Eyeballs logic. A correct `/etc/gai.conf` therefore no longer guarantees that every application will choose the same address family. DSPG treats this as an **observable behavior problem**, not a one-line sysctl problem.

## What it does

- safely applies/restores an IPv4-preferred `gai.conf` policy without disabling IPv6;
- audits the *actual* remote family selected by installed runtimes/tools, including synchronous and Happy-Eyeballs paths where practical;
- detects applications that override the resolver's first-family policy;
- repairs Debian curl/libcurl 8.10+ behavior by rebuilding Debian's current source with a minimal resolver-order patch;
- provides a per-process Go cgo-resolver wrapper;
- records components that cannot yet be repaired safely instead of pretending `-4` is equivalent to fallback-capable IPv4 preference.

## Quick start

```bash
./bin/dspg audit
sudo ./bin/dspg apply-gai
./bin/dspg audit --json report.json
sudo ./bin/dspg fix-curl --yes
./bin/dspg audit --json report-after.json
```

Run a cgo-capable Go program through the system resolver:

```bash
./bin/dspg go-cgo your-go-program args...
```

Restore the prior `gai.conf`:

```bash
sudo ./bin/dspg restore-gai
```

## Audit status meanings

- `RESPECTS_BASELINE`: the actual connection family matches the first family returned by the system resolver.
- `OVERRIDES_BASELINE`: the application connected with the other family.
- `ERROR/UNKNOWN`: no reliable connection-family observation was obtained.

The audit target defaults to `https://ip.sb`; use `--url` to select another dual-stack endpoint.

## Design rules

1. **IPv4 preferred is not IPv4-only.** Normal fixes must retain IPv6 fallback.
2. **Configuration success is not behavioral success.** Every fix is followed by an observable connection test.
3. **No blind source patching.** The curl fixer checks for the exact known source block and aborts if upstream changed it.
4. **Security updates stay enabled.** The curl patch uses a local Debian version suffix; it does not `apt-mark hold` curl.
5. **Runtime-specific behavior is recorded separately.** Host policy, resolver policy and application behavior are not conflated.

## Layout

```text
bin/dspg                         CLI
fixes/gai_ipv4_preferred.sh      safe gai.conf apply/restore
fixes/fix_curl_debian.sh         Debian curl/libcurl source patch + rebuild
fixes/go_cgo_wrapper.sh          per-process Go native-resolver wrapper
probes/                          runtime connection probes
tests/audit.sh                   cross-runtime behavioral audit
docs/compatibility-matrix.md     researched behavior and repair tiers
legacy/ipv4_first.sh             original baseline script, preserved unchanged
```

## Current repair tiers

**Automatic repair:** glibc policy management; Debian curl/libcurl.

**Conditional/per-process repair:** Go when the binary has cgo resolver support.

**Detect/report for now:** Node.js automatic family selection, Bun fetch, version-sensitive Rust resolver/Happy-Eyeballs paths (notably reqwest+hickory), Chromium and Firefox networking stacks. DSPG also records upstream reversals such as hyper-util 0.1.14 restoring resolver order.

See `docs/compatibility-matrix.md` for rationale and upstream references.

## License

MIT.
