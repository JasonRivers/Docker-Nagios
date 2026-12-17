# Docker-Nagios

Docker image for Nagios

[![Build](https://github.com/JasonRivers/Docker-Nagios/actions/workflows/build.yml/badge.svg?branch=master)](https://github.com/JasonRivers/Docker-Nagios/actions/workflows/build.yml)

Nagios Core running on Ubuntu 26.04 LTS with NagiosGraph, NRPE, NSCA and NagiosTV, for `amd64` and `arm64`.

| Product | Version |
| ------- | ------- |
| Nagios Core | 4.5.15 |
| Nagios Plugins | 2.5 |
| NRPE | 4.2.0 |
| NCPA | 3.5.1 |
| NSCA | 2.10.3 |
| NagiosTV | 0.10.0 |
| qstat | 2.18 |
| check_nwc_health | 12.17.2 |

### Configurations
Nagios Configuration lives in /opt/nagios/etc
NagiosGraph configuration lives in /opt/nagiosgraph/etc

### Install

```sh
docker pull jasonrivers/nagios:latest
```

### Running

Run with the example configuration with the following:

```sh
docker run --name nagios4 -p 0.0.0.0:8080:80 jasonrivers/nagios:latest
```

Then open <http://localhost:8080/> and log in with the [credentials](#credentials) below.

Alternatively you can use external Nagios configuration & log data with the following:

```sh
docker run --name nagios4  \
  -v /path-to-nagios/etc/:/opt/nagios/etc/ \
  -v /path-to-nagios/var:/opt/nagios/var/ \
  -v /path-to-custom-plugins:/opt/Custom-Nagios-Plugins \
  -v /path-to-nagiosgraph-var:/opt/nagiosgraph/var \
  -v /path-to-nagiosgraph-etc:/opt/nagiosgraph/etc \
  -p 0.0.0.0:8080:80 jasonrivers/nagios:latest
```

If any of these directories is empty when the container starts, the example data from the image is copied into it, so an empty volume or bind mount gets a working configuration. Directories that already contain files are left alone.

Note: The path for the custom plugins will be /opt/Custom-Nagios-Plugins, you will need to reference this directory in your configuration scripts.

Do not mount a volume over the whole of `/opt/nagios`: that hides the Nagios binaries and CGIs that live there. Mount `etc` and `var` separately as shown above.

A [docker-compose.yml](docker-compose.yml) example is included.

#### Environment variables

There are a number of environment variables that you can use to adjust the behaviour of the container:

| Environment Variable | Description |
|--------|--------|
| NAGIOSADMIN_USER | Name of the web interface admin user (default `nagiosadmin`). Also replaces `nagiosadmin` in the `authorized_for_*` settings of `cgi.cfg` |
| NAGIOSADMIN_PASS | Password of the admin user (default `nagios`). Only used when `htpasswd.users` does not exist yet |
| NAGIOS_FQDN | Set the server Fully Qualified Domain Name in Postfix and Apache; mail is sent from `nagios@NAGIOS_FQDN` |
| NAGIOS_TIMEZONE | Set the time zone of Nagios, Apache and PHP, e.g. `Europe/London` (default `UTC`) |
| NAGIOS_UID / NAGIOS_GID | Run Nagios as this user / group ID, e.g. to match the owner of bind-mounted directories |
| NAGIOS_NOFILE_LIMIT | Upper limit for open files inside the container (default `65536`, see [troubleshooting](#troubleshooting)) |
| MAIL_RELAY_HOST | Set Postfix relayhost, e.g. `[smtp.example.com]:587` |
| MAIL_RELAY_USERNAME | User name for an authenticated relay |
| MAIL_RELAY_PASSWORD | Password for an authenticated relay |
| MAIL_RELAY_TLS | `may` (default, STARTTLS when offered), `encrypt` (STARTTLS required), `wrapper` (implicit TLS, port 465) or `none` |
| MAIL_FROM | Rewrite the sender of all outgoing mail to this address |
| MAIL_INET_PROTOCOLS | Set the inet_protocols in Postfix |
| ENABLE_SSL | `true` to also serve the web interface over HTTPS on port 443 |
| APACHE_SSL_CERT / APACHE_SSL_KEY | Certificate and key for HTTPS; a self-signed certificate is created when they are not set |

For best results your Nagios image should have access to both IPv4 & IPv6 networks

#### Credentials

The default credentials for the web interface is `nagiosadmin` / `nagios`

Change them with `NAGIOSADMIN_USER` / `NAGIOSADMIN_PASS` on the first start, or later with `htpasswd`:

```sh
docker exec -it nagios4 htpasswd -B /opt/nagios/etc/htpasswd.users nagiosadmin
```

#### Web interfaces

| URL | What |
|-----|------|
| `/` or `/nagios/` | Nagios Core |
| `/nagiostv/` | NagiosTV dashboard |
| `/cgi-bin/show.cgi` | NagiosGraph (also linked in the sidebar under **Graphs**) |

### Sending mail

Nagios notifications are sent by Postfix inside the container. To send them through your mail server or a provider:

```sh
docker run --name nagios4 \
  -e NAGIOS_FQDN=nagios.example.com \
  -e MAIL_RELAY_HOST=[smtp.example.com]:587 \
  -e MAIL_RELAY_USERNAME=nagios@example.com \
  -e MAIL_RELAY_PASSWORD=secret \
  -e MAIL_FROM=nagios@example.com \
  -p 0.0.0.0:8080:80 jasonrivers/nagios:latest
```

The same works for Amazon SES (`[email-smtp.<region>.amazonaws.com]:587` with SMTP credentials), Gmail (`[smtp.gmail.com]:587` with an app password) and similar services. Postfix logs to the container log (`docker logs nagios4`).

### HTTPS

The simplest way to serve Nagios over HTTPS is a reverse proxy in front of the container (nginx, Traefik, HAProxy, a cloud load balancer). To terminate TLS in the container itself:

```sh
docker run --name nagios4 \
  -e ENABLE_SSL=true \
  -e APACHE_SSL_CERT=/certs/fullchain.pem \
  -e APACHE_SSL_KEY=/certs/privkey.pem \
  -v /path-to-certs:/certs:ro \
  -p 0.0.0.0:8443:443 jasonrivers/nagios:latest
```

Without `APACHE_SSL_CERT` / `APACHE_SSL_KEY` a self-signed certificate is generated on the first start.

### Custom MIBs

The bundled MIBs live in `/usr/share/snmp/mibs`. Mount your own MIBs in `/opt/Custom-MIBs` and they are loaded as well, without hiding the bundled ones:

```sh
  -v /path-to-mibs:/opt/Custom-MIBs:ro
```

### RADIUS checks

`check_radius` from Nagios Plugins is not included. Nagios Plugins builds it only against the old `freeradius-client` / `radiusclient-ng` libraries, which Ubuntu 26.04 no longer ships. Those libraries do not send the `Message-Authenticator` attribute (BlastRADIUS, CVE-2024-3596), so current RADIUS servers such as FreeRADIUS 3.2 drop their requests anyway.

Use `radclient` from FreeRADIUS instead. It is in the image and works with current servers:

```
define command {
    command_name    check_radius_auth
    command_line    printf 'User-Name = "%s"\nUser-Password = "%s"\n' '$ARG1$' '$ARG2$' | /usr/bin/radclient -q -r 1 -t 5 $HOSTADDRESS$:1812 auth '$ARG3$' && echo "RADIUS OK - Access-Accept for $ARG1$" || ( echo "RADIUS CRITICAL - no Access-Accept for $ARG1$" && exit 2 )
}

define service {
    use                     generic-service
    host_name               radius-server
    service_description     RADIUS
    check_command           check_radius_auth!monitor-user!password!shared-secret
}
```

Do not put a `;` in `command_line`: Nagios treats everything after it as a comment.

### Health check

The image has a Docker `HEALTHCHECK`: the container is reported `unhealthy` when the Nagios daemon is not running (for example because of a configuration error) or Apache does not answer. If the configuration is invalid, the errors are written to the container log and Nagios retries every 30 seconds.

To check a configuration change before restarting Nagios:

```sh
docker exec nagios4 nagios -v /opt/nagios/etc/nagios.cfg
```

### Troubleshooting

* **`Error: Failed to create IO broker set: Cannot allocate memory`** or very high CPU use: the Docker host gives containers a very large open file limit and Nagios allocates memory for every possible file descriptor. The container caps the limit at 65536 (`NAGIOS_NOFILE_LIMIT`); with older images use `--ulimit nofile=65536:65536`.
* **Permission denied on `/opt/nagios/var/rw/nagios.qh`** or similar with bind mounts: the container fixes the ownership of `/opt/nagios/var` on start. If your host needs a specific owner, set `NAGIOS_UID` / `NAGIOS_GID`.
* **Notification scripts do not see `$NAGIOS_*` environment variables**: `enable_environment_macros` is `0` in `nagios.cfg` for performance. Pass the macros as command arguments, or set it to `1`.
* **`check_nrpe` and NRPE**: the image contains the `check_nrpe` plugin, not the NRPE daemon. Install NRPE on the hosts you want to monitor.
* **NSCA**: the NSCA daemon listens on port 5667 when `/opt/nagios/etc/nsca.cfg` exists. Publish the port with `-p 5667:5667`.

### Extra Plugins

* Nagios nrpe [<http://exchange.nagios.org/directory/Addons/Monitoring-Agents/NRPE--2D-Nagios-Remote-Plugin-Executor/details>]
* Nagiosgraph [<http://exchange.nagios.org/directory/Addons/Graphing-and-Trending/nagiosgraph/details>]
* NCPA client check `check_ncpa.py` [<https://github.com/NagiosEnterprises/ncpa>]
* JR-Nagios-Plugins -  custom plugins I've created [<https://github.com/JasonRivers/nagios-plugins>]
* WL-Nagios-Plugins -  custom plugins from William Leibzon [<https://github.com/willixix/WL-NagiosPlugins>]
* JE-Nagios-Plugins -  custom plugins from Justin Ellison [<https://github.com/justintime/nagios-plugins>]
* DF-Nagios-Plugins - custom plugins from Dan Fruehauf (`check_sql`, `check_jenkins`, `check_vpn`) [<https://github.com/danfruehauf/nagios-plugins>]
* check_mssql_collection - MSSQL server and database checks [<https://github.com/NagiosEnterprises/check_mssql_collection>]
* check-mqtt - custom plugin for mqtt monitoring from Jan-Piet Mens [<https://github.com/jpmens/check-mqtt.git>]
* check_nwc_health - Swiss-army-knife plugin for checking many status and health aspects of network components [<https://github.com/lausser/check_nwc_health>]

Perl, Python 3 and Ruby are installed for plugins written in those languages.

### Building

```sh
git clone https://github.com/JasonRivers/Docker-Nagios.git
cd Docker-Nagios
./build.sh
```

`build.sh` builds the image and runs [tests/smoke-test.sh](tests/smoke-test.sh) against it, the same check that runs in CI for `amd64` and `arm64` on every pull request.

See [CHANGELOG.md](CHANGELOG.md) for the changes in each release.
