# Debian 13 (trixie) golden image for Proxmox.
#
# Two build sources, because the Proxmox builder cannot decide "reuse if present":
#   * debian-13          - iso_url: Packer caches the ISO locally and skips the
#                          download when the cached file's checksum still matches,
#                          then uploads it to the Proxmox ISO store.
#   * debian-13-from-iso - iso_file: boots an ISO already sitting on the Proxmox
#                          datastore. No download, no upload.
# The plugin has NO "already on datastore" check (see README), so pick the source
# that matches the state of your datastore with -only.

variable "proxmox_api_url" {
  type    = string
  default = env("PROXMOX_API_URL")
}

variable "proxmox_api_token_id" {
  type      = string
  default   = env("PROXMOX_API_TOKEN_ID")
  sensitive = true
}

variable "proxmox_api_token_secret" {
  type      = string
  default   = env("PROXMOX_API_TOKEN_SECRET")
  sensitive = true
}

variable "proxmox_node" {
  type    = string
  default = "prod"
}

variable "template_name" {
  type    = string
  default = "debian-13"
}

variable "template_name_iso" {
  type    = string
  default = "debian-13-iso"
}

variable "template_description" {
  type    = string
  default = "Debian 13 (trixie) golden image, built with Packer"
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory" {
  type    = number
  default = 2048
}

variable "disk_size" {
  type    = string
  default = "20G"
}

variable "disk_storage_pool" {
  type    = string
  default = "local-zfs"
}

variable "network_bridge" {
  type    = string
  default = "vmbr0"
}

variable "iso_url" {
  type    = string
  default = "https://cdimage.debian.org/debian-cd/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso"
}

variable "iso_checksum" {
  type    = string
  default = "sha256:3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e"
}

variable "iso_storage_pool" {
  type    = string
  default = "local"
}

variable "datastore_iso" {
  type    = string
  default = "local:iso/debian-13.8.0-amd64-netinst.iso"
}

variable "ssh_username" {
  type    = string
  default = "debian"
}

variable "ssh_private_key_file" {
  type    = string
  default = "/vera/.ssh/packer_ecdsa"
}

variable "http_interface" {
  type    = string
  default = "eth1"
}

variable "http_port_min" {
  type    = number
  default = 8900
}

variable "http_port_max" {
  type    = number
  default = 8999
}

variable "boot_wait" {
  type    = string
  default = "10s"
}

variable "additional_packages" {
  type    = list(string)
  default = []
}

variable "enable_cloud_init" {
  type    = bool
  default = false
}

variable "cloud_init_storage_pool" {
  type    = string
  default = "local-zfs"
}

locals {
  # Kernel args fed to the isolinux boot: prompt. preseed/url points back at
  # Packer's built-in HTTP server.
  boot_command = [
    "<esc><wait>",
    "auto preseed/url=http://{{ .HTTPIP }}:{{ .HTTPPort }}/preseed.cfg ",
    "locale=en_US.UTF-8 keymap=us ",
    "hostname={{ .Name }} ",
    "fb=false debconf/frontend=noninteractive ",
    "console-setup/ask_detect=false console-keymaps-at/keymap=us ",
    "<enter><wait>",
  ]
}

source "proxmox-iso" "debian-13-from-url" {
  proxmox_url = var.proxmox_api_url
  username    = var.proxmox_api_token_id
  token       = var.proxmox_api_token_secret

  node                 = var.proxmox_node
  vm_name              = var.template_name
  template_name        = var.template_name
  template_description = var.template_description

  boot_iso {
    iso_url          = var.iso_url
    iso_checksum     = var.iso_checksum
    iso_storage_pool = var.iso_storage_pool
    type             = "scsi"
    unmount          = true
  }

  qemu_agent      = true
  scsi_controller = "virtio-scsi-pci"

  disks {
    disk_size    = var.disk_size
    storage_pool = var.disk_storage_pool
    type         = "scsi"
    discard      = true
    ssd          = true
  }

  cores    = var.cores
  cpu_type = "host"
  memory   = var.memory

  network_adapters {
    bridge   = var.network_bridge
    model    = "virtio"
    firewall = false
  }

  cloud_init              = var.enable_cloud_init
  cloud_init_storage_pool = var.cloud_init_storage_pool

  boot_wait    = var.boot_wait
  boot_command = local.boot_command

  http_directory = "${path.root}/http"
  http_interface = var.http_interface == "" ? null : var.http_interface
  http_port_min  = var.http_port_min
  http_port_max  = var.http_port_max

  ssh_username         = var.ssh_username
  ssh_private_key_file = var.ssh_private_key_file
  ssh_timeout          = "20m"
}

source "proxmox-iso" "debian-13-from-iso" {
  proxmox_url = var.proxmox_api_url
  username    = var.proxmox_api_token_id
  token       = var.proxmox_api_token_secret

  node                 = var.proxmox_node
  vm_name              = var.template_name_iso
  template_name        = var.template_name_iso
  template_description = var.template_description

  boot_iso {
    iso_file = var.datastore_iso
    type     = "scsi"
    unmount  = true
  }

  qemu_agent      = true
  scsi_controller = "virtio-scsi-pci"

  disks {
    disk_size    = var.disk_size
    storage_pool = var.disk_storage_pool
    type         = "scsi"
    discard      = true
    ssd          = true
  }

  cores    = var.cores
  cpu_type = "host"
  memory   = var.memory

  network_adapters {
    bridge   = var.network_bridge
    model    = "virtio"
    firewall = false
  }

  cloud_init              = var.enable_cloud_init
  cloud_init_storage_pool = var.cloud_init_storage_pool

  boot_wait    = var.boot_wait
  boot_command = local.boot_command

  http_directory = "${path.root}/http"
  http_interface = var.http_interface == "" ? null : var.http_interface
  http_port_min  = var.http_port_min
  http_port_max  = var.http_port_max

  ssh_username         = var.ssh_username
  ssh_private_key_file = var.ssh_private_key_file
  ssh_timeout          = "20m"
}

build {
  name = "build"

  sources = [
    "source.proxmox-iso.debian-13-from-url",
    "source.proxmox-iso.debian-13-from-iso",
  ]

  provisioner "shell" {
    environment_vars = ["EXTRA_PACKAGES=${join(",", var.additional_packages)}"]
    script           = "${path.root}/scripts/01-install.sh"
  }

  provisioner "shell" {
    script = "${path.root}/scripts/02-auto-updates.sh"
  }

  # Drop any .sh file into scripts/extra/ and it runs here.
  provisioner "file" {
    source      = "${path.root}/scripts/extra"
    destination = "/tmp/packer-extra"
  }

  provisioner "shell" {
    inline = [
      "if ls /tmp/packer-extra/*.sh >/dev/null 2>&1; then for f in /tmp/packer-extra/*.sh; do echo \"==> $f\"; bash \"$f\"; done; fi",
    ]
  }

  provisioner "shell" {
    script = "${path.root}/scripts/03-cleanup.sh"
  }
}
