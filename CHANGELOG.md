# Changelog

## Unreleased

### Updated
- Ubuntu 26.04 LTS base image (PHP 8.5, Python 3.14, Perl 5.40, Apache 2.4.66, Postfix 3.10)
- Nagios Core 4.5.15, NRPE 4.2.0, NCPA 3.5.1, NagiosTV 0.10.0, qstat 2.18 (now pinned)
- NSCA is now really built from the pinned 2.10.3 tag

### Added
- `arm64` builds; GitHub Actions builds and smoke-tests `amd64` and `arm64` on every pull request
  and can publish a multi-arch image (replaces Travis CI)
- `check_nwc_health` 12.17.2. 12.18 does not build: its GLPlugin submodule points to a commit from before the module that 12.18 needs (ACS 8000) was added
- Authenticated mail relay: `MAIL_RELAY_USERNAME`, `MAIL_RELAY_PASSWORD`, `MAIL_RELAY_TLS`, `MAIL_FROM`
- Optional HTTPS in the container: `ENABLE_SSL`, `APACHE_SSL_CERT`, `APACHE_SSL_KEY`
- `NAGIOS_UID` / `NAGIOS_GID` to run Nagios with a given user and group ID
- Docker `HEALTHCHECK`; the Nagios configuration is checked before Nagios starts and errors are logged
- Graphs section with the nagiosgraph pages in the Nagios sidebar
- `/opt/Custom-MIBs` for extra MIBs
- Apache `authnz_ldap` module enabled, security headers, `ServerTokens Prod`
- Ruby, `file`, `python` (Python 3) for plugins that need them

### Fixed
- Postfix did not create its queue directories, so no notification mail was ever sent
- `check_mysql` and `check_mysql_query` were not built (`mysql_config` was missing)
- `check_ncpa.py` and the MSSQL plugins failed with `python: not found`; `check_jenkins` needed Ruby
- WL plugins `check_netsnmp_memory*.pl` could not find their helper module
- Apache, NSCA and Nagios did not start after a container restart because of stale PID and lock files
- "Failed to create IO broker set: Cannot allocate memory" and high CPU on hosts with a huge open file limit
- `NAGIOS_TIMEZONE` only worked at build time; it is now applied when the container starts
- A custom `NAGIOSADMIN_USER` had no permissions in the web interface
- NSCA without a configuration logged a message every second
- runit's template `svlogd` service was started and restarted forever
- Missing `ngshared.pm` in a mounted nagiosgraph `etc` is restored from the image
- Ownership of a freshly mounted `/opt/nagios/var` is fixed on start
- Non-ASCII characters (e.g. umlauts) in host and service names were empty in the JSON CGIs, so the map showed nothing
- Mail is sent from `nagios@NAGIOS_FQDN` instead of `nagios@<container id>`
- Admin passwords are hashed with bcrypt instead of SHA-1

### Known limitations
- `check_radius` is not included: Nagios Plugins builds it only against `freeradius-client` / `radiusclient-ng`, which Ubuntu 26.04 no longer ships and which current RADIUS servers reject (no `Message-Authenticator`, BlastRADIUS). The README shows a `radclient`-based check instead

### Removed
- Editor swap files and an unused nagios-plugins 2.4.0 patch (already in 2.5)
- Nagios update check (`check_for_updates=0`): images are updated by pulling a new tag
