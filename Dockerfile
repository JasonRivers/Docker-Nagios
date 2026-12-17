FROM ubuntu:26.04
LABEL maintainer="Jason Rivers <jason@jasonrivers.co.uk>"

ENV NAGIOS_HOME            /opt/nagios
ENV NAGIOS_USER            nagios
ENV NAGIOS_GROUP           nagios
ENV NAGIOS_CMDUSER         nagios
ENV NAGIOS_CMDGROUP        nagios
ENV NAGIOS_FQDN            nagios.example.com
ENV NAGIOSADMIN_USER       nagiosadmin
ENV NAGIOSADMIN_PASS       nagios
ENV APACHE_RUN_USER        nagios
ENV APACHE_RUN_GROUP       nagios
ENV NAGIOS_TIMEZONE        UTC
ENV DEBIAN_FRONTEND        noninteractive
ENV NG_NAGIOS_CONFIG_FILE  ${NAGIOS_HOME}/etc/nagios.cfg
ENV NG_CGI_DIR             ${NAGIOS_HOME}/sbin
ENV NG_WWW_DIR             ${NAGIOS_HOME}/share/nagiosgraph
ENV NG_CGI_URL             /cgi-bin
ENV NAGIOS_BRANCH          nagios-4.5.15
ENV NAGIOS_PLUGINS_BRANCH  release-2.5
ENV NRPE_BRANCH            nrpe-4.2.0
ENV NCPA_BRANCH            v3.5.1
ENV NSCA_BRANCH            nsca-2.10.3
ENV NAGIOSTV_VERSION       0.10.0
ENV QSTAT_BRANCH           v2.18
ENV NWC_HEALTH_BRANCH      12.17.2


RUN echo postfix postfix/main_mailer_type string "'Internet Site'" | debconf-set-selections  && \
    echo postfix postfix/mynetworks string "127.0.0.0/8" | debconf-set-selections            && \
    echo postfix postfix/mailname string ${NAGIOS_FQDN} | debconf-set-selections             && \
    apt-get update && apt-get install -y    \
        apache2                             \
        apache2-utils                       \
        autoconf                            \
        automake                            \
        autotools-dev                       \
        bc                                  \
        bsd-mailx                           \
        build-essential                     \
        ca-certificates                     \
        curl                                \
        dnsutils                            \
        file                                \
        fping                               \
        freetds-dev                         \
        gettext                             \
        git                                 \
        gperf                               \
        iputils-ping                        \
        jq                                  \
        libapache2-mod-php                  \
        libcache-memcached-perl             \
        libcgi-pm-perl                      \
        libcrypt-des-perl                   \
        libcrypt-rijndael-perl              \
        libcrypt-x509-perl                  \
        libdbd-mysql-perl                   \
        libdbd-pg-perl                      \
        libdbi-dev                          \
        libdbi-perl                         \
        libdigest-hmac-perl                 \
        libfreeradius-dev                   \
        libfile-slurp-perl                  \
        libgd-dev                           \
        libgd-gd2-perl                      \
        libjson-perl                        \
        libjson-xs-perl                     \
        libldap2-dev                        \
        libmonitoring-plugin-perl           \
        libmariadb-dev                      \
        libmariadb-dev-compat               \
        libnagios-object-perl               \
        libnet-snmp-perl                    \
        libnet-tftp-perl                    \
        libnet-xmpp-perl                    \
        libpq-dev                           \
        libradsec-dev                       \
        libredis-perl                       \
        librrds-perl                        \
        libsasl2-modules                    \
        libssl-dev                          \
        libswitch-perl                      \
        libtext-glob-perl                   \
        libwww-perl                         \
        locales                             \
        m4                                  \
        netcat-traditional                  \
        parallel                            \
        php-cli                             \
        php-gd                              \
        postfix                             \
        python-is-python3                   \
        python3                             \
        python3-venv                        \
        python3-pip                         \
        python3-nagiosplugin                \
        rsync                               \
        rsyslog                             \
        ruby                                \
        runit                               \
        smbclient                           \
        snmp                                \
        snmpd                               \
        snmp-mibs-downloader                \
        ssl-cert                            \
        tzdata                              \
        unzip                               \
        wget                                \
                                                && \
    apt-get clean && rm -Rf /var/lib/apt/lists/*

# The CGIs fall back to the en_US.utf8 locale; without it non-ASCII characters (umlauts
# etc.) in host and service names come out empty in the JSON CGIs and break the map
RUN sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen && \
    locale-gen

RUN ( grep -E -i "^${NAGIOS_GROUP}"    /etc/group || groupadd $NAGIOS_GROUP    )                       && \
    ( grep -E -i "^${NAGIOS_CMDGROUP}" /etc/group || groupadd $NAGIOS_CMDGROUP )
RUN ( id -u $NAGIOS_USER    || useradd --system -d $NAGIOS_HOME -g $NAGIOS_GROUP    $NAGIOS_USER    )  && \
    ( id -u $NAGIOS_CMDUSER || useradd --system -d $NAGIOS_HOME -g $NAGIOS_CMDGROUP $NAGIOS_CMDUSER )

RUN cd /tmp                                           && \
    git clone https://github.com/multiplay/qstat.git -b $QSTAT_BRANCH  && \
    cd qstat                                          && \
    ./autogen.sh                                      && \
    ./configure                                       && \
    make                                              && \
    make install                                      && \
    make clean                                        && \
    cd /tmp && rm -Rf qstat

RUN cd /tmp                                                                          && \
    git clone https://github.com/NagiosEnterprises/nagioscore.git -b $NAGIOS_BRANCH  && \
    cd nagioscore                                                                    && \
    ./configure                                  \
        --prefix=${NAGIOS_HOME}                  \
        --exec-prefix=${NAGIOS_HOME}             \
        --enable-event-broker                    \
        --with-command-user=${NAGIOS_CMDUSER}    \
        --with-command-group=${NAGIOS_CMDGROUP}  \
        --with-nagios-user=${NAGIOS_USER}        \
        --with-nagios-group=${NAGIOS_GROUP}      \
                                                                                     && \
    make all                                                                         && \
    make install                                                                     && \
    make install-config                                                              && \
    make install-commandmode                                                         && \
    make install-webconf                                                             && \
    make clean                                                                       && \
    cd /tmp && rm -Rf nagioscore

RUN cd /tmp                                                                                   && \
    git clone https://github.com/nagios-plugins/nagios-plugins.git -b $NAGIOS_PLUGINS_BRANCH  && \
    cd nagios-plugins                                                                         && \
    ./tools/setup                                                                             && \
    ./configure                                                 \
        --prefix=${NAGIOS_HOME}                                 \
        --with-ipv6                                             \
        --with-ping-command="/usr/bin/ping -n -U -W %d -c %d %s"  \
        --with-ping6-command="/usr/bin/ping -6 -n -U -W %d -c %d %s"  \
                                                                                              && \
    make                                                                                      && \
    make install                                                                              && \
    make clean                                                                                && \
    mkdir -p /usr/lib/nagios/plugins                                                          && \
    ln -sf ${NAGIOS_HOME}/libexec/utils.pm /usr/lib/nagios/plugins                            && \
    chown root:root ${NAGIOS_HOME}/libexec/check_icmp                                         && \
    chmod u+s ${NAGIOS_HOME}/libexec/check_icmp                                               && \
    cd /tmp && rm -Rf nagios-plugins

RUN wget -O ${NAGIOS_HOME}/libexec/check_ncpa.py https://raw.githubusercontent.com/NagiosEnterprises/ncpa/${NCPA_BRANCH}/client/check_ncpa.py  && \
    chmod +x ${NAGIOS_HOME}/libexec/check_ncpa.py

# The OpenSSL library path depends on the architecture (x86_64-linux-gnu, aarch64-linux-gnu, ...)
RUN cd /tmp                                                                  && \
    git clone https://github.com/NagiosEnterprises/nrpe.git -b $NRPE_BRANCH  && \
    cd nrpe                                                                  && \
    ./configure                                                         \
        --with-ssl=/usr/bin/openssl                                     \
        --with-ssl-lib=/usr/lib/$(dpkg-architecture -qDEB_HOST_MULTIARCH)  \
                                                                             && \
    make check_nrpe                                                          && \
    cp src/check_nrpe ${NAGIOS_HOME}/libexec/                                && \
    make clean                                                               && \
    cd /tmp && rm -Rf nrpe

# NSCA ships config.guess/config.sub from 2006, which do not know aarch64 and other
# newer architectures; replace them with the current ones from autotools-dev
RUN cd /tmp                                                 && \
    git clone https://github.com/NagiosEnterprises/nsca.git -b $NSCA_BRANCH && \
    cd nsca                                                 && \
    cp /usr/share/misc/config.guess /usr/share/misc/config.sub . && \
    ./configure                                                \
        --prefix=${NAGIOS_HOME}                                \
        --with-nsca-user=${NAGIOS_USER}                        \
        --with-nsca-grp=${NAGIOS_GROUP}                     && \
    make all                                                && \
    cp src/nsca ${NAGIOS_HOME}/bin/                         && \
    cp src/send_nsca ${NAGIOS_HOME}/bin/                    && \
    cp sample-config/nsca.cfg ${NAGIOS_HOME}/etc/           && \
    cp sample-config/send_nsca.cfg ${NAGIOS_HOME}/etc/      && \
    sed -i 's/^#server_address.*/server_address=0.0.0.0/'  ${NAGIOS_HOME}/etc/nsca.cfg && \
    cd /tmp && rm -Rf nsca

RUN cd /tmp                                                          && \
    git clone https://git.code.sf.net/p/nagiosgraph/git nagiosgraph  && \
    cd nagiosgraph                                                   && \
    ./install.pl --install                                      \
        --prefix /opt/nagiosgraph                               \
        --nagios-user ${NAGIOS_USER}                            \
        --www-user ${NAGIOS_USER}                               \
        --nagios-perfdata-file ${NAGIOS_HOME}/var/perfdata.log  \
        --nagios-cgi-url /cgi-bin                               \
                                                                     && \
    cp share/nagiosgraph.ssi ${NAGIOS_HOME}/share/ssi/common-header.ssi && \
    cd /tmp && rm -Rf nagiosgraph

RUN cd /opt                                                                         && \
    pip install --break-system-packages pymssql paho-mqtt                           && \
    git clone https://github.com/willixix/naglio-plugins.git     WL-Nagios-Plugins  && \
    git clone https://github.com/JasonRivers/nagios-plugins.git  JR-Nagios-Plugins  && \
    git clone https://github.com/justintime/nagios-plugins.git   JE-Nagios-Plugins  && \
    git clone https://github.com/nagiosenterprises/check_mssql_collection.git   nagios-mssql  && \
    git clone https://github.com/jpmens/check-mqtt.git           jpmens-mqtt        && \
    git clone https://github.com/danfruehauf/nagios-plugins.git  DF-Nagios-Plugins  && \
    chmod +x /opt/WL-Nagios-Plugins/check*                                          && \
    chmod +x /opt/JE-Nagios-Plugins/check_mem/check_mem.pl                          && \
    chmod +x /opt/jpmens-mqtt/check-mqtt.py                                         && \
    chmod +x /opt/DF-Nagios-Plugins/check_sql/check_sql                             && \
    chmod +x /opt/DF-Nagios-Plugins/check_jenkins/check_jenkins                     && \
    chmod +x /opt/DF-Nagios-Plugins/check_vpn/check_vpn                             && \
    cp /opt/JE-Nagios-Plugins/check_mem/check_mem.pl ${NAGIOS_HOME}/libexec/        && \
    cp /opt/nagios-mssql/check_mssql_database.py ${NAGIOS_HOME}/libexec/            && \
    cp /opt/nagios-mssql/check_mssql_server.py ${NAGIOS_HOME}/libexec/              && \
    cp /opt/jpmens-mqtt/check-mqtt.py ${NAGIOS_HOME}/libexec/                       && \
    cp /opt/DF-Nagios-Plugins/check_sql/check_sql ${NAGIOS_HOME}/libexec/           && \
    cp /opt/DF-Nagios-Plugins/check_jenkins/check_jenkins ${NAGIOS_HOME}/libexec/   && \
    cp /opt/DF-Nagios-Plugins/check_vpn/check_vpn ${NAGIOS_HOME}/libexec/

# The WL plugins look for their helper modules (Naglio.pm, check_snmp_attributes.pl)
# and utils.pm in /usr/lib/nagios/plugins or /usr/local/nagios/libexec
RUN for f in Naglio.pm check_snmp_attributes.pl; do                                     \
        test -f /opt/WL-Nagios-Plugins/$f || { echo "WL-Nagios-Plugins/$f is missing"; exit 1; }; \
        ln -sf /opt/WL-Nagios-Plugins/$f /usr/lib/nagios/plugins/;                      \
    done                                                                              && \
    mkdir -p /usr/local/nagios/libexec                                                && \
    ln -sf ${NAGIOS_HOME}/libexec/utils.pm                  /usr/local/nagios/libexec/

RUN cd /tmp                                                                        && \
    git clone https://github.com/lausser/check_nwc_health.git -b $NWC_HEALTH_BRANCH && \
    cd check_nwc_health                                                            && \
    git submodule update --init                                                    && \
    autoreconf --force --install                                                   && \
    ./configure                                                                    && \
    make                                                                           && \
    cp plugins-scripts/check_nwc_health ${NAGIOS_HOME}/libexec/                    && \
    cd /tmp && rm -Rf check_nwc_health

RUN cd /tmp && \
    wget https://github.com/chriscareycode/nagiostv-react/releases/download/v${NAGIOSTV_VERSION}/nagiostv-${NAGIOSTV_VERSION}.tar.gz && \
    tar xf nagiostv-${NAGIOSTV_VERSION}.tar.gz -C /opt/nagios/share/ && \
    rm /tmp/nagiostv-${NAGIOSTV_VERSION}.tar.gz

RUN sed -i.bak 's/.*\=www\-data//g' /etc/apache2/envvars
RUN export DOC_ROOT="DocumentRoot $(echo $NAGIOS_HOME/share)"                         && \
    sed -i "s,DocumentRoot.*,$DOC_ROOT," /etc/apache2/sites-enabled/000-default.conf  && \
    sed -i "s,</VirtualHost>,<IfDefine ENABLE_USR_LIB_CGI_BIN>\nScriptAlias /cgi-bin/ ${NAGIOS_HOME}/sbin/\n</IfDefine>\n</VirtualHost>," /etc/apache2/sites-enabled/000-default.conf  && \
    ln -s /etc/apache2/mods-available/cgi.load /etc/apache2/mods-enabled/cgi.load

# Custom MIBs can be mounted in /opt/Custom-MIBs without hiding the bundled ones
RUN mkdir -p -m 0755 /usr/share/snmp/mibs                     && \
    mkdir -p -m 0755 /opt/Custom-MIBs                         && \
    mkdir -p         ${NAGIOS_HOME}/etc/conf.d                && \
    mkdir -p         ${NAGIOS_HOME}/etc/monitor               && \
    mkdir -p -m 700  ${NAGIOS_HOME}/.ssh                      && \
    chown ${NAGIOS_USER}:${NAGIOS_GROUP} ${NAGIOS_HOME}/.ssh  && \
    touch /usr/share/snmp/mibs/.foo                           && \
    ln -s /usr/share/snmp/mibs ${NAGIOS_HOME}/libexec/mibs    && \
    ln -s ${NAGIOS_HOME}/bin/nagios /usr/local/bin/nagios     && \
    download-mibs                                             && \
    printf 'mibs +ALL\nmibdirs +/opt/Custom-MIBs\n' > /etc/snmp/snmp.conf

RUN sed -i 's,/bin/mail,/usr/bin/mail,' ${NAGIOS_HOME}/etc/objects/commands.cfg  && \
    sed -i 's,/usr/usr,/usr,'           ${NAGIOS_HOME}/etc/objects/commands.cfg

# Postfix on Ubuntu 26.04 no longer runs its services chrooted, so /etc/services
# does not need copying into /var/spool/postfix/etc any more. "postfix check"
# creates the queue directories, so mail can be queued as soon as the container starts.
RUN postconf -e smtp_address_preference=ipv4  && \
    postfix check

RUN rm -rf /etc/rsyslog.d /etc/rsyslog.conf

# getty-5 and svlogd come with the runit package and must not run in the container
RUN rm -rf /etc/sv/getty-5 /etc/sv/svlogd

# The snakeoil certificate made at build time would be the same in every container;
# the apache service generates a fresh one when HTTPS is enabled without a certificate
RUN rm -f /etc/ssl/certs/ssl-cert-snakeoil.pem /etc/ssl/private/ssl-cert-snakeoil.key

ADD overlay /

RUN echo "use_timezone=${NAGIOS_TIMEZONE}" >> ${NAGIOS_HOME}/etc/nagios.cfg

# Add a Graphs section with the nagiosgraph pages to the Nagios sidebar
RUN perl -0pi -e 's{(<div class="navsection">\s*<div class="navsectiontitle">System</div>)}{<div class="navsection">\n\t<div class="navsectiontitle">Graphs</div>\n\t<div class="navsectionlinks">\n\t\t<ul class="navsectionlinks">\n\t\t\t<li><a href="<?php echo \$cfg["cgi_base_url"];?>/show.cgi" target="<?php echo \$link_target;?>">Graphs</a></li>\n\t\t\t<li><a href="<?php echo \$cfg["cgi_base_url"];?>/showhost.cgi" target="<?php echo \$link_target;?>">Graphs by Host</a></li>\n\t\t\t<li><a href="<?php echo \$cfg["cgi_base_url"];?>/showservice.cgi" target="<?php echo \$link_target;?>">Graphs by Service</a></li>\n\t\t\t<li><a href="<?php echo \$cfg["cgi_base_url"];?>/showgroup.cgi" target="<?php echo \$link_target;?>">Graphs by Group</a></li>\n\t\t</ul>\n\t</div>\n</div>\n\n$1}' ${NAGIOS_HOME}/share/side.php && \
    grep -q 'showhost.cgi' ${NAGIOS_HOME}/share/side.php


# Copy example config in-case the user has started with empty var or etc

RUN mkdir -p /orig/var                     && \
    mkdir -p /orig/etc                     && \
    mkdir -p /orig/graph-etc                     && \
    mkdir -p /orig/graph-var                     && \
    cp -Rp ${NAGIOS_HOME}/var/* /orig/var/ && \
    cp -Rp ${NAGIOS_HOME}/etc/* /orig/etc/ && \
    cp -Rp /opt/nagiosgraph/etc/* /orig/graph-etc && \
    cp -Rp /opt/nagiosgraph/var/* /orig/graph-var

## Set the permissions for example config
RUN find /opt/nagios/etc \! -user ${NAGIOS_USER} -exec chown ${NAGIOS_USER}:${NAGIOS_GROUP} '{}' + && \
    find /orig/etc \! -user ${NAGIOS_USER} -exec chown ${NAGIOS_USER}:${NAGIOS_GROUP} '{}' +

RUN a2enmod session         && \
    a2enmod session_cookie  && \
    a2enmod session_crypto  && \
    a2enmod auth_form       && \
    a2enmod request         && \
    a2enmod authnz_ldap     && \
    a2enmod headers         && \
    a2enconf security-headers  && \
    sed -i -e 's/^ServerTokens .*/ServerTokens Prod/' -e 's/^ServerSignature .*/ServerSignature Off/' /etc/apache2/conf-available/security.conf

RUN chmod +x /usr/local/bin/start_nagios                   && \
    chmod +x /usr/local/bin/healthcheck                    && \
    chmod +x /etc/sv/*/run                                 && \
    chmod +x /opt/nagiosgraph/etc/fix-nagiosgraph-multiple-selection.sh

RUN cd /opt/nagiosgraph/etc && \
    sh fix-nagiosgraph-multiple-selection.sh

RUN rm /opt/nagiosgraph/etc/fix-nagiosgraph-multiple-selection.sh

# enable all runit services
RUN ln -sf /etc/sv/* /etc/service

# fix ping permissions for nagios user
RUN chmod u+s /usr/bin/ping

ENV APACHE_LOCK_DIR /var/run
ENV APACHE_LOG_DIR /var/log/apache2

#Set ServerName and timezone for Apache
RUN echo "ServerName ${NAGIOS_FQDN}" > /etc/apache2/conf-available/servername.conf    && \
    echo "PassEnv TZ" > /etc/apache2/conf-available/timezone.conf            && \
    ln -s /etc/apache2/conf-available/servername.conf /etc/apache2/conf-enabled/servername.conf    && \
    ln -s /etc/apache2/conf-available/timezone.conf /etc/apache2/conf-enabled/timezone.conf

EXPOSE 80 443 5667

HEALTHCHECK --interval=60s --timeout=10s --start-period=120s --retries=3 CMD [ "/usr/local/bin/healthcheck" ]

VOLUME "${NAGIOS_HOME}/var" "${NAGIOS_HOME}/etc" "/var/log/apache2" "/opt/Custom-Nagios-Plugins" "/opt/nagiosgraph/var" "/opt/nagiosgraph/etc"

CMD [ "/usr/local/bin/start_nagios" ]
