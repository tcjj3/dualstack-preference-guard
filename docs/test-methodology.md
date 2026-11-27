# Test methodology

DSPG separates three layers that are often incorrectly collapsed into one:

1. **Policy** — what `/etc/gai.conf` says.
2. **Resolver order** — what the system resolver actually returns first.
3. **Observed connection** — which family a concrete application actually connects with.

The audit uses Python's `socket.getaddrinfo()` as the Linux/glibc-oriented baseline and then opens real connections with installed runtimes. A result is marked `OVERRIDES_BASELINE` only when the runtime successfully connects using a different family from the resolver's first family.

This does **not** automatically mean the runtime is broken. It means that the runtime has an address-family policy independent of the host baseline. DSPG's repair policy is deliberately stricter: automatic repair is offered only when the goal can be restored without converting dual-stack fallback into IPv4-only behavior.

## External endpoints

The default endpoint is `https://ip.sb`. It can be changed:

```bash
./bin/dspg audit --url https://example-dual-stack-host/
```

For the most reproducible CI, use a controlled dual-stack endpoint whose A and AAAA paths are both known to be reachable.

## Proxy caveat

Low-level socket probes report the directly connected peer. HTTP-body probes (currently Bun fetch) may instead reveal proxy egress behavior when a runtime honors proxy settings. Such results are labeled in the report and should not be conflated with direct socket family selection.
