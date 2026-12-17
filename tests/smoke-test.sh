#!/bin/bash
# Smoke test for the image: starts a container, checks the services, the web interface,
# the bundled plugins and a restart, then removes the container.
#
#   tests/smoke-test.sh [image] [extra docker run arguments...]
#
# Exits non-zero if any check fails. Used by the GitHub Actions workflow.

IMAGE=${1:-nagios:test}; shift
NAME=${SMOKE_NAME:-nagios-smoke}
PORT=${SMOKE_PORT:-8080}
AUTH=${SMOKE_AUTH:-nagiosadmin:nagios}
BASE="http://127.0.0.1:${PORT}"
FAIL=0

pass() { echo "  PASS $*"; }
fail() { echo "  FAIL $*"; FAIL=1; }
in_container() { docker exec "${NAME}" "$@"; }
http_code() { curl -s -o /dev/null -w '%{http_code}' -u "${AUTH}" "${BASE}$1"; }
json() { curl -s -u "${AUTH}" "${BASE}$1"; }

cleanup() { docker rm -f "${NAME}" >/dev/null 2>&1; }
trap cleanup EXIT
cleanup
docker run -d --name "${NAME}" -p "${PORT}:80" "$@" "${IMAGE}" >/dev/null || exit 1

wait_for_nagios() {
    for _ in $(seq 1 60); do
        json "/cgi-bin/statusjson.cgi?query=programstatus" | grep -q '"nagios_pid"' && return 0
        sleep 2
    done
    return 1
}

services_stable() {
    sleep 8
    local status
    status=$(in_container bash -c 'for s in /etc/service/*; do sv status "$s"; done')
    echo "${status}" | sed 's/^/    /'
    # every service up, and none restarted in the last few seconds
    ! echo "${status}" | grep -qv '^run:' && ! echo "${status}" | grep -qE ': \(pid [0-9]+\) [0-7]s'
}

echo "== start"
wait_for_nagios && pass "Nagios and Apache are up" || { fail "Nagios did not come up"; docker logs "${NAME}" | tail -30; exit 1; }
services_stable && pass "runit services stay up" || fail "a runit service is down or restarting"
in_container /usr/local/bin/healthcheck >/dev/null && pass "healthcheck" || fail "healthcheck"

echo "== versions"
in_container bash -c '
    . /etc/os-release; echo "    $PRETTY_NAME ($(uname -m))"
    echo "    $(/opt/nagios/bin/nagios -V | grep -m1 "^Nagios Core")"
    echo "    check_nrpe $(/opt/nagios/libexec/check_nrpe -V | grep -o "Version: .*")"
    echo "    PHP $(php -r "echo PHP_VERSION;"), $(python3 -V), Perl $(perl -e "print substr(\$^V,1)"), $(ruby -v | cut -d" " -f1-2)"'

echo "== configuration"
in_container /opt/nagios/bin/nagios -v /opt/nagios/etc/nagios.cfg >/dev/null && pass "nagios -v" || fail "nagios -v"

echo "== web interface"
for url in / /cgi-bin/status.cgi /cgi-bin/tac.cgi /cgi-bin/statusmap.cgi /cgi-bin/trends.cgi \
           "/cgi-bin/statusjson.cgi?query=servicelist&details=true" "/cgi-bin/objectjson.cgi?query=hostlist" \
           /cgi-bin/show.cgi /nagiostv/ /nagios/side.php; do
    code=$(http_code "${url}")
    [ "${code}" = 200 ] && pass "GET ${url}" || fail "GET ${url} returned ${code}"
done
code=$(curl -s -o /dev/null -w '%{http_code}' "${BASE}/cgi-bin/status.cgi")
[ "${code}" = 401 ] && pass "authentication required" || fail "unauthenticated request returned ${code}"
json /nagios/side.php | grep -q showhost.cgi && pass "Graphs links in the sidebar" || fail "Graphs links missing from the sidebar"

echo "== external commands and checks"
NOW=$(date +%s)
in_container bash -c "printf '[%s] SCHEDULE_FORCED_HOST_SVC_CHECKS;localhost;%s\n[%s] ADD_SVC_COMMENT;localhost;PING;1;smoke;smoke test comment\n' ${NOW} ${NOW} ${NOW} > /opt/nagios/var/rw/nagios.cmd"
checked=0; total=0
for _ in $(seq 1 30); do
    read -r checked total < <(json "/cgi-bin/statusjson.cgi?query=servicelist&details=true" | \
        jq -r '.data.servicelist.localhost | "\([.[] | select(.last_check > 0)] | length) \(length)"' 2>/dev/null)
    [ "${total:-0}" -gt 0 ] && [ "${checked}" = "${total}" ] && break
    sleep 3
done
[ "${total:-0}" -gt 0 ] && [ "${checked}" = "${total}" ] && pass "all ${total} localhost services checked" || fail "${checked:-0} of ${total:-0} localhost services checked"
json "/cgi-bin/statusjson.cgi?query=servicelist&details=true" | \
    jq -r '.data.servicelist.localhost | to_entries[] | "    \(.key): \(.value.plugin_output[0:70])"' 2>/dev/null
json "/cgi-bin/statusjson.cgi?query=commentlist&details=true" | grep -q "smoke test comment" \
    && pass "comment added through the command pipe" || fail "comment not added"

echo "== plugins"
L=/opt/nagios/libexec
plugin() {
    local name=$1; shift
    local out rc
    out=$(in_container su -s /bin/bash nagios -c "$*" 2>&1); rc=$?
    if [ ${rc} -le 3 ] && ! echo "${out}" | grep -qiE "command not found|: not found|no such file or directory|traceback|can't locate|cannot execute|bad interpreter|modulenotfound|importerror"; then
        pass "${name}"
    else
        fail "${name} (rc=${rc}): $(echo "${out}" | head -2 | tr '\n' ' ')"
    fi
}
plugin check_ping          "$L/check_ping -H 127.0.0.1 -w 100,20% -c 200,50%"
plugin check_icmp          "$L/check_icmp -H 127.0.0.1"
plugin check_http          "$L/check_http -H 127.0.0.1"
plugin check_dns           "$L/check_dns -V"
plugin check_snmp          "$L/check_snmp -V"
plugin check_mysql         "$L/check_mysql -V"
plugin check_mysql_query   "$L/check_mysql_query -V"
plugin check_pgsql         "$L/check_pgsql -V"
plugin check_ldap          "$L/check_ldap -V"
plugin check_dbi           "$L/check_dbi -V"
plugin check_ifstatus      "$L/check_ifstatus -V"
plugin check_nrpe          "$L/check_nrpe -V"
plugin check_ncpa.py       "$L/check_ncpa.py -V"
plugin check_mem.pl        "$L/check_mem.pl -w 99 -c 100 -f"
plugin check-mqtt.py       "$L/check-mqtt.py --help"
plugin check_mssql_server  "$L/check_mssql_server.py --help"
plugin check_sql           "$L/check_sql -h"
plugin check_jenkins       "$L/check_jenkins -h"
plugin check_nwc_health    "$L/check_nwc_health --version"
plugin WL_check_netint     "/opt/WL-Nagios-Plugins/check_netint.pl --help"
plugin WL_check_netsnmp_memory "/opt/WL-Nagios-Plugins/check_netsnmp_memory.pl --help"
plugin qstat               "qstat -help"
plugin file                "file /bin/sh"

echo "== mail"
in_container bash -c 'echo smoke | mail -s smoke root@localhost'
delivered=no
for _ in $(seq 1 15); do
    in_container grep -q "status=sent (delivered to mailbox)" /var/mail/root 2>/dev/null && { delivered=yes; break; }
    docker logs "${NAME}" 2>&1 | grep -q "status=sent (delivered to mailbox)" && { delivered=yes; break; }
    sleep 2
done
[ "${delivered}" = yes ] && pass "Postfix delivers mail" || fail "mail was not delivered"

echo "== restart"
docker restart "${NAME}" >/dev/null
wait_for_nagios && pass "Nagios and Apache are up after a restart" || fail "Nagios did not come up after a restart"
services_stable && pass "runit services stay up after a restart" || fail "a runit service is down or restarting after a restart"
if docker logs "${NAME}" 2>&1 | grep -qiE "already running|bailing out|segmentation fault"; then
    fail "errors in the log:"; docker logs "${NAME}" 2>&1 | grep -iE "already running|bailing out|segmentation fault" | sort | uniq -c | head
else
    pass "no stale PID errors in the log"
fi

echo
if [ ${FAIL} = 0 ]; then echo "RESULT: PASS"; else echo "RESULT: FAIL"; fi
exit ${FAIL}
