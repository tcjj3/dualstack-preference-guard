# Security and system-safety notes

DSPG can modify `/etc/gai.conf` and can rebuild/install Debian curl/libcurl packages. Treat these as privileged system changes.

- Review scripts before running them as root.
- The curl fixer intentionally refuses to patch unknown source layouts.
- DSPG does not hold curl packages, so Debian security updates can supersede local builds.
- `apply-gai` records the pre-DSPG state so it can be restored with `restore-gai`.
- Runtime probes open outbound TCP/HTTPS connections to the configured test target.

For security-sensitive reports, avoid publishing hostnames, IP addresses, proxy configuration, or audit JSON that could identify private infrastructure.
