# OpenShell + Turnstone on one VM

One VM, one Docker daemon. OpenShell gateway (`openshelld`, systemd user service,
`127.0.0.1:17670`, mTLS) runs Turnstone node sandboxes; Turnstone's
postgres/console/searxng run in compose on the same host.

```
HAProxy → <console_bind>:8090 (console container)
console ── host.docker.internal:<18081/18082> ──> openshell forward (per node)
                                                    │
                                                    └─> sandbox node-1/2 (turnstone-server :8080)
sandbox ── host.openshell.internal:5432 ──> postgres (127.0.0.1:5432)
sandbox ── host.openshell.internal:8081 ──> searxng  (127.0.0.1:8081)
sandbox ── <dgx_host>:8888 (python3*) ────> DGX Spark inference (provider profile)
```

- OpenShell policy is **egress only**; ingress is the per-node `openshell forward`
  (systemd user unit, `openshell forward service --target-port 8080 --local
  172.17.0.1:1808N`). The Docker driver runs workload containers with
  `network_mode=none`, so sandboxes can't join `turnstone-net`; they reach host
  loopback services through `host.openshell.internal` (host-networked supervisor).
- The compose `server` service (Turnstone node) is removed; nodes are OpenShell
  sandboxes from `ghcr.io/turnstonelabs/turnstone:stable`.
- Caddy is dropped; HAProxy terminates TLS for the console.
- Both DeepSeek and GLM 5.3 are on the same GX10 host:8888; swapping models needs
  no OpenShell change.

## OS / sizing

Debian 13 (trixie) or Ubuntu 24.04, full **VM** (not LXC), kernel >= 6.2
(Landlock ABI 3), Docker Engine >= 28 (role installs Docker CE). 4 vCPU / 8 GB
RAM / 50 GB+ disk is a good starting point.

## Usage

```bash
cd Ansible
cp inventory/hosts.example.yml inventory/hosts.yml      # edit ansible_host / ansible_user
cp vars/openshell-vm.example.yml /vera/Ansible/openshell-vm.yml   # edit on secrets volume
ansible-playbook -i inventory/hosts.yml playbooks/openshell-turnstone.yml \
  -e @/vera/Ansible/openshell-vm.yml --ask-become-pass
```

Vars file holds secrets (`postgres_password`, `turnstone_jwt_secret`,
`turnstone_db_url`). Use `openssl rand -hex 32` for the hex secrets (hex avoids
compose `$` substitution issues).

Set `console_bind` to the VM's LAN address HAProxy reaches; set `forward_bind`
to the docker bridge gateway (default `172.17.0.1`).

## What it does

- **openshell role**: installs Docker CE + daemon.json (log rotation), downloads
  the pinned `openshell_amd64.deb` (prereleases tag, checksum pinned in vars),
  installs it, writes `~/.config/openshell/gateway.d/10-driver.toml`
  (`compute_driver = "docker"`, supervisor host networking), runs
  `openshelld config preflight`, enables linger, starts `openshelld`, registers
  the gateway (`openshell gateway add https://127.0.0.1:17670 --local --name openshell`).
- **turnstone role**: renders `.env` (mode 0600), installs `compose.yaml` +
  `searxng/settings.yml` (JSON format on, limiter off), `docker compose up -d
  --wait`; renders the DGX Spark provider profile + node policy, lints/imports
  the profile, creates the credentialless provider; creates one sandbox per
  `node_ids` entry with `--policy`, `--provider`, env
  (`TURNSTONE_NODE_ID`, `TURNSTONE_DB_BACKEND=postgresql`, `TURNSTONE_DB_URL`
  and `TURNSTONE_JWT_SECRET` via `--env-from` so they aren't in argv,
  `TURNSTONE_ADVERTISE_URL=http://host.docker.internal:1808N`,
  `TURNSTONE_SEARXNG_URL=http://host.openshell.internal:8081`), runs
  `turnstone-server --host 127.0.0.1 --port 8080`; installs/enables one
  forward unit per node.

## Updating

- Sandbox policy: edit `roles/turnstone/templates/turnstone-node-policy.yaml.j2`,
  re-run the playbook, then apply with `openshell policy set node-1 --policy
  /opt/homelab/openshell/openshell/policies/turnstone-node.yaml` (playbook only
  creates missing sandboxes).
- Profiles/policies lint offline: `openshell policy lint <file>` (profile lint
  needs an active gateway). `openshell rule` for proposed changes; human
  approves.
- Package bump: update `openshell_package_url` / `openshell_package_checksum`.

## Notes / gotchas

- Adding the user to the `docker` group after the user manager is already
  running does not refresh its groups. On a fresh VM the role orders `usermod`
  before `loginctl enable-linger`, so it works; if you re-run on a machine
  whose user manager was already active, reboot (or re-login) once so
  `openshelld` can reach `/var/run/docker.sock`.
- The node policy's python rule is `/usr/local/bin/python3*` (the real path of
  the turnstone image interpreter; the venv symlink resolves there). If
  connections are denied, check the sandbox log for the identified path.
