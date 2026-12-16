#!/bin/bash
# Installs the stock agent from this folder. First install: ACT_CUSTOMER=<id> ACT_KEY=<key> bash install.sh
# ACT_WAZUH_KEY=<key line from the manager, base64> also installs the stock Wazuh agent.
# ACT_ENDPOINT=<url> / ACT_WAZUH_MANAGER=<host> point at your own central server instead of ACT's.
# bash install.sh remove takes it off again.
# ACT_NO_AUTO=1 skips the automatic steps (Docker access, read-only Postgres login).
set -eu
if [ "${1:-}" = remove ]; then
  # bash install.sh remove: takes the agent (and the Wazuh agent it installed) off this server.
  systemctl disable --now act-otel act-node-exporter act-cadvisor 2>/dev/null || true
  rm -rf /etc/systemd/system/act-otel.service /etc/systemd/system/act-node-exporter.service /etc/systemd/system/act-cadvisor.service /opt/act-otel /etc/act-otel /var/lib/act-otel
  systemctl daemon-reload; systemctl reset-failed 2>/dev/null || true
  userdel act-otel 2>/dev/null || true
  [ ! -f /etc/apt/sources.list.d/wazuh.list ] || { DEBIAN_FRONTEND=noninteractive apt-get purge -y -qq wazuh-agent; rm -rf /var/ossec /etc/apt/sources.list.d/wazuh.list /usr/share/keyrings/wazuh.gpg; }
  [ ! -f /etc/yum.repos.d/wazuh.repo ] || { yum remove -y -q wazuh-agent; rm -rf /var/ossec /etc/yum.repos.d/wazuh.repo /etc/pki/rpm-gpg/RPM-GPG-KEY-WAZUH; }
  exit 0
fi
HERE=$(cd "$(dirname "$0")" && pwd)
case $(uname -m) in
  x86_64) A=amd64 C=d18d46290e760f6bdd3bed1a5d867e3431609532f429976d70082f37418872b8 N=5c00c5234f1ee45900b25539a5a0ab82146a098c15c16a4ec3bc855b597a6477 V=6d7cbf3324c48bc122cd246845cb0ae682fa32145e80c8bc37f3a6f6047e97a3 CB=febca994f386b476fc8548931f7b0fc1947a6b4f112496af029de0db37d37cc5 NB=5c7887543589ddea913d4fe0b29a2e32ca644646d9b0dcaf91e3d6cc767440e1 ;;
  aarch64) A=arm64 C=2d5c09d39b8bfb3d5d86c6d5646388ffbd59c08262129e1efa0e24a969ee14ad N=96d82b3b261803f89815b325601cbbc58f49cd8265617bfde1527211934bdd48 V=da34d792f8fc91668b296a8e47c0b4588f52a9016c808024f7943b48186b7769 CB=4534adbf7807137c562b7aae66ea453aae2a5b9149d9ba67bc2d860fbc3cca40 NB=e0c07c6fab766057360cfc7501b2fb04116b597cf5e437e7fdba86b1cc02f7a0 ;;
esac
# Another program may hold the account-file lock for a moment (seen on Google Cloud).
for i in 1 2 3 4 5 6 7 8 9 10; do id act-otel >/dev/null 2>&1 && break; useradd --system --no-create-home --shell /usr/sbin/nologin act-otel 2>/dev/null || sleep 3; done
id act-otel >/dev/null
install -d -m 755 /opt/act-otel
install -d -m 750 -o root -g act-otel /etc/act-otel
install -d -m 700 -o act-otel -g root /var/lib/act-otel
chown -R act-otel /var/lib/act-otel
if [ -n "${ACT_BIN:-}" ]; then
  # Servers that cannot reach GitHub: ACT_BIN is a folder already holding the programs.
  install -m 755 "$ACT_BIN"/* /opt/act-otel/
else
  T=$(mktemp -d)
  curl -fsSL -o "$T/c.tgz" https://github.com/open-telemetry/opentelemetry-collector-releases/releases/download/v0.167.0/otelcol-contrib_0.167.0_linux_$A.tar.gz
  curl -fsSL -o "$T/n.tgz" https://github.com/prometheus/node_exporter/releases/download/v1.13.1/node_exporter-1.13.1.linux-$A.tar.gz
  curl -fsSL -o "$T/cadvisor" https://github.com/google/cadvisor/releases/download/v0.61.1/cadvisor-v0.61.1-linux-$A
  printf '%s  %s\n' "$C" "$T/c.tgz" "$N" "$T/n.tgz" "$V" "$T/cadvisor" | sha256sum -c --quiet
  tar -xzf "$T/c.tgz" -C "$T" otelcol-contrib
  tar -xzf "$T/n.tgz" -C "$T" --strip-components=1 node_exporter-1.13.1.linux-$A/node_exporter
  install -m 755 "$T/otelcol-contrib" "$T/node_exporter" "$T/cadvisor" /opt/act-otel/
  rm -rf "$T"
fi
chmod 755 /opt/act-otel/*
printf '%s  %s\n' "$CB" /opt/act-otel/otelcol-contrib "$NB" /opt/act-otel/node_exporter | sha256sum -c --quiet
[ ! -f /opt/act-otel/cadvisor ] || echo "$V  /opt/act-otel/cadvisor" | sha256sum -c --quiet
if [ ! -f /etc/act-otel/env ]; then
  (umask 077; printf 'ACT_CUSTOMER=%s\nACT_HOST_ID=%s\nACT_KEY=%s\nACT_PG_PASSWORD=\n' "$ACT_CUSTOMER" "${ACT_HOST_ID:-$(tr -d - < /proc/sys/kernel/random/uuid)}" "$ACT_KEY" > /etc/act-otel/env)
fi
grep -q '^ACT_PG_PASSWORD=' /etc/act-otel/env || echo 'ACT_PG_PASSWORD=' >> /etc/act-otel/env
[ -z "${ACT_ENDPOINT:-}" ] || grep -q '^ACT_ENDPOINT=' /etc/act-otel/env || echo "ACT_ENDPOINT=$ACT_ENDPOINT" >> /etc/act-otel/env
install -m 644 "$HERE/config.yaml" /etc/act-otel/config.yaml
# Another program already serves the local app port (the central server's gateway): use the next one.
ss -ltnpH 'sport = :4318' | grep -v "pid=$(systemctl show -p MainPID --value act-otel)," | grep -q . && sed -i 's/127.0.0.1:4318/127.0.0.1:14319/' /etc/act-otel/config.yaml
install -m 644 "$HERE"/act-otel.service "$HERE"/act-node-exporter.service "$HERE"/act-cadvisor.service /etc/systemd/system/
UNITS="act-node-exporter act-otel"
if [ -z "${ACT_NO_AUTO:-}" ] && getent group docker >/dev/null && [ -S /var/run/docker.sock ] && [ -f /opt/act-otel/cadvisor ]; then
  UNITS="act-cadvisor $UNITS"
else
  sed -i -e '/docker_observer/d' -e '/- prometheus\/cadvisor$/d' -e 's/ docker$//' /etc/act-otel/config.yaml /etc/systemd/system/act-otel.service
fi
if [ -z "${ACT_NO_AUTO:-}" ] && id postgres >/dev/null 2>&1; then
  # Read-only login on every local Postgres cluster, found by its socket (any port).
  P=$(sed -n 's/^ACT_PG_PASSWORD=//p' /etc/act-otel/env); [ -n "$P" ] || P=$(tr -d - < /proc/sys/kernel/random/uuid)
  for PORT in ${PGPORT:-$(ls /var/run/postgresql/.s.PGSQL.* 2>/dev/null | grep -o '[0-9]*$')}; do
    runuser -u postgres -- psql -p "$PORT" -q -v ON_ERROR_STOP=1 -v p="$P" >/dev/null <<'SQL' || continue
select format('create role act_monitor login password %L', :'p') where not exists (select from pg_roles where rolname = 'act_monitor') \gexec
select format('alter role act_monitor password %L', :'p') \gexec
grant pg_monitor to act_monitor;
SQL
    sed -i "s/^ACT_PG_PASSWORD=.*/ACT_PG_PASSWORD=$P/" /etc/act-otel/env
  done
fi
# Postgres reachable only on its local socket: watch it there when the agent may sign in.
for PORT in $(ls /var/run/postgresql/.s.PGSQL.* 2>/dev/null | grep -o '[0-9]*$'); do
  ss -ltnH "sport = :$PORT" | grep -q . && continue
  runuser -u act-otel -- psql -h /var/run/postgresql -p "$PORT" -U act_monitor -d postgres -Atc 'select 1' >/dev/null 2>&1 || continue
  sed -i -e "/^receivers:/a\\  postgresql/socket$PORT:\\n    transport: unix\\n    endpoint: /var/run/postgresql/:$PORT\\n    username: act_monitor\\n    password: \${env:ACT_PG_PASSWORD}\\n    collection_interval: 60s\\n    tls:\\n      insecure: true" -e "/^      - receiver_creator$/a\\      - postgresql/socket$PORT" /etc/act-otel/config.yaml
done
systemctl daemon-reload
systemctl enable $UNITS
systemctl restart $UNITS
if [ -n "${ACT_WAZUH_KEY:-}" ] && [ ! -d /var/ossec ]; then
  # Stock Wazuh agent, keyed by the manager, connecting straight to it.
  signing_key=$(mktemp)
  trap 'rm -f "$signing_key"' EXIT
  curl -fsSL https://packages.wazuh.com/key/GPG-KEY-WAZUH -o "$signing_key"
  test "$(gpg --show-keys --with-colons "$signing_key" | awk -F: '$1=="fpr"{print $10; exit}')" = 0DCFCA5547B19D2A6099506096B3EE5F29111145
  if command -v apt-get >/dev/null; then
    gpg --dearmor < "$signing_key" > /usr/share/keyrings/wazuh.gpg
    echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/4.x/apt/ stable main" > /etc/apt/sources.list.d/wazuh.list
    apt-get update -qq
    WAZUH_MANAGER="${ACT_WAZUH_MANAGER:-fleet.taikunai.com}" DEBIAN_FRONTEND=noninteractive apt-get install -y -qq wazuh-agent=4.14.11-1
  else
    install -m 644 "$signing_key" /etc/pki/rpm-gpg/RPM-GPG-KEY-WAZUH
    printf '[wazuh]\nname=Wazuh\nbaseurl=https://packages.wazuh.com/4.x/yum/\ngpgcheck=1\ngpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-WAZUH\nenabled=1\n' > /etc/yum.repos.d/wazuh.repo
    WAZUH_MANAGER="${ACT_WAZUH_MANAGER:-fleet.taikunai.com}" yum install -y -q wazuh-agent-4.14.11-1
  fi
  (umask 077; echo "$ACT_WAZUH_KEY" | base64 -d > /var/ossec/etc/client.keys)
  sed -i '/<enrollment>/,/<\/enrollment>/s#<enabled>yes</enabled>#<enabled>no</enabled>#' /var/ossec/etc/ossec.conf
  systemctl enable wazuh-agent
  systemctl restart wazuh-agent
fi
