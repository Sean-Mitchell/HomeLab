# Debian 13 (trixie) golden image

Packer template that builds a Proxmox VM template from the Debian 13 netinst ISO.

## What is in the image

- Debian 13.8 minimal ("standard" task) installed from the official netinst ISO
- `git`, `openssh-server`, `sudo`, `curl`, `ca-certificates`, `qemu-guest-agent`
- `unattended-upgrades` (security updates only, daily) + `needrestart`
- `apt-pending-updates.timer`, which logs `pending=` and `security=` counts to
  `/var/log/apt-pending-updates.log` once a day
- `machine-id` blanked and SSH host keys removed, so each clone gets its own

## Prerequisites (jumpbox)

- Packer >= 1.9 with the proxmox plugin (`packer init .`)
- ssh-keygen key pair, public half pasted into `http/preseed.cfg`
- A Proxmox API token with `Sys.Audit`, `Datastore.Allocate`, `VM.Allocate`,
  `VM.Config.*` on the target node/pool

The var file lives on the Veracrypt volume: `/vera/Packer/Packer-proxmox.pkrvars.hcl`

## Two ISO sources

| Source | What happens | Use when |
| --- | --- | --- |
| `debian-13` (`iso_url`) | Packer checks its local cache (`packer_cache/`) against `iso_checksum`; if the file is already there with the right checksum it skips the download, then uploads the ISO to the Proxmox ISO store | first build, or when you have no ISO on the datastore |
| `debian-13-from-iso` (`iso_file`) | Boots `local:iso/debian-13.8.0-amd64-netinst.iso` straight from the datastore — no download, no upload | the ISO is already in Proxmox storage |

> **Note:** the proxmox builder has no "already on the datastore" check. Every
> build using `iso_url` re-uploads the ISO. The first `debian-13` build leaves
> `local:iso/debian-13.8.0-amd64-netinst.iso` behind, so later builds should use
> `debian-13-from-iso`.

## Build

```bash
cd Packer/debian-13
packer init .

# Validate the build
acker validate -var-file="/vera/Packer/Packer-proxmox.pkrvars.hcl" .

# First build: download (or reuse the Packer cache) + upload to the datastore
packer build -only=build.proxmox-iso.debian-13-from-url \
  -var-file="/vera/Packer/Packer-proxmox.pkrvars.hcl" .

# Later builds: boot the ISO already on the Proxmox datastore
packer build -only=build.proxmox-iso.debian-13-from-iso \
  -var-file="/vera/Packer/Packer-proxmox.pkrvars.hcl" .
```

Do not run with `sudo` (plugin cache is per-user).

## Changing the base image later

`iso_url` and `iso_checksum` are variables. When Debian publishes 13.9.0, update
both in the var file (they should match `cdimage.debian.org/cdimage/archive/13.8.0/`
if you need the old one). Also update `datastore_iso` if you use the from-iso
source.

## Adding packages

Set `additional_packages = ["foo", "bar"]` in the var file. For anything more
involved, drop a script in `scripts/extra/`; it runs in the build automatically.

## Cloud-init

Debian has no cloud-init in the minimal install. To attach a Proxmox Cloud-Init
drive, set `enable_cloud_init = true` and add `"cloud-init"` to
`additional_packages`.

## Auto-update behaviour

`unattended-upgrades` installs the `-security` archive daily, no reboot. Set
`Unattended-Upgrade::Automatic-Reboot "true"` in
`/etc/apt/apt.conf.d/52unattended-upgrades-local` if you want it to restart.

`apt-pending-updates.timer` writes a daily line to
`/var/log/apt-pending-updates.log` with pending/security counts. Hook that to
your monitor; Debian has no `update-motd` package, so a login banner needs
something extra.

## Things to check when it fails

- **boot_command never reaches the installer:** the `<esc>` drops from the
  isolinux menu to the `boot:` prompt. If the menu is already past its 5 s
  timeout, bump `boot_wait = "20s"`.
- **`http_interface` wrong:** the Ubuntu template pinned `eth1`; here
  `http_interface` is empty by default, so Packer picks the first non-loopback
  interface. If `{{ .HTTPIP }}` is unreachable from the Proxmox VM, set it
  explicitly.
- **Token auth:** verified in the plugin source (`config.go`) that the field is
  `token`, used as `SetAPIToken(username, token)`, and that `username` must be
  the full `user@pve!tokenname`. This matches your existing Ubuntu source.
- **Preseed key:** if the build hangs before SSH, the usual cause is the
  placeholder key in `late_command` not being replaced.
