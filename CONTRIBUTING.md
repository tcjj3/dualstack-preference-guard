# Contributing

DSPG treats address-family preference as an observable behavior problem. Reports are most useful when they distinguish:

1. the system resolver order (`getaddrinfo` / DSPG resolver baseline);
2. the application's actual connected remote address family;
3. whether IPv4-only and IPv6-only connectivity both work;
4. the exact application/runtime version and build mode;
5. whether a proxy, VPN, container, tunnel, or custom DNS resolver is involved.

## Adding a probe

A probe should print only the actual connected remote IP address on stdout. Diagnostics belong on stderr. Tests must not infer the family from DNS results alone.

## Adding a fix

A normal DSPG fix must preserve IPv6 fallback. An IPv4-only switch such as `-4` may be documented as a diagnostic/escape hatch, but is not equivalent to DSPG's default policy.

System-wide or source-level fixes need a guard that refuses unknown versions/layouts rather than patching heuristically.

## Before submitting

Run:

```bash
find . -type f -name '*.sh' -print0 | xargs -0 -n1 bash -n
python3 -m py_compile probes/*.py
./bin/dspg audit --json report.json
```

Redact public IPs and internal hostnames before attaching audit output if they are sensitive.
