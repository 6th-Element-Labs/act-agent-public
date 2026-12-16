# ACT host agent

Release downloads of the ACT host agent: stock open-source parts, set up by one script.

- **[OpenTelemetry Collector](https://github.com/open-telemetry/opentelemetry-collector-releases)** (contrib, 0.167.0): logs, metrics and traces. It finds Postgres, Redis and Docker containers on its own.
- **[Prometheus node_exporter](https://github.com/prometheus/node_exporter)** 1.13.1 and **[cAdvisor](https://github.com/google/cadvisor)** 0.61.1: server and container metrics.
- **[Wazuh agent](https://wazuh.com)** 4.14.11 (optional): security monitoring.

Each program is downloaded from its own project's release and checked against a fixed SHA-256 before it runs.

Linux servers with systemd, x86_64 or arm64, run as root.

## Install

Your workspace ID and key come from the ACT portal.

```bash
V=1.0.2
curl -fsSLO https://github.com/6th-Element-Labs/act-agent-public/releases/download/v$V/act-agent-$V.tar.gz
curl -fsSLO https://github.com/6th-Element-Labs/act-agent-public/releases/download/v$V/act-agent-$V.tar.gz.sha256
sha256sum -c act-agent-$V.tar.gz.sha256
tar -xzf act-agent-$V.tar.gz
sudo ACT_CUSTOMER=<workspace id> ACT_KEY=<key> bash act-agent-$V/install.sh
```

Settings, all optional:

| Setting | Effect |
|---|---|
| `ACT_WAZUH_KEY=<base64 key line>` | Also installs the Wazuh agent, using a key issued by the Wazuh manager |
| `ACT_ENDPOINT=<url>` | Sends to your own central server instead of ACT's (default `https://fleet.taikunai.com/v1/otel`) |
| `ACT_WAZUH_MANAGER=<host>` | Your own Wazuh manager (default `fleet.taikunai.com`) |
| `ACT_BIN=<folder>` | No internet access: use this folder's copies of `otelcol-contrib`, `node_exporter` and `cadvisor`, checked the same way |
| `ACT_NO_AUTO=1` | Skips the automatic steps (Docker access, read-only Postgres login) |

## Update

Download the new version and run its `install.sh` again with no settings. Keys and settings already on the server are kept.

## Remove

Run `sudo bash act-agent-$V/install.sh remove`. It takes the agent off the server, and the Wazuh agent too if this installer added it.

## Roll it out to many servers

`install.sh` is one self-contained step, so any rollout tool can run it: Ansible, AWS Systems Manager, Chef, Puppet or plain SSH. For servers without internet access, mirror this release and the three programs into your network and use `ACT_BIN`.
