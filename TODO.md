# Table of Contents
- [Ansible](#ansible)
- [Docker](#docker)
- [Homelab Jumpbox](#homelab-jumpbox)
- [Packer](#packer)
- [Proxmox](#proxmox)
- [Secrets](#secrets)

## Ansible
- [ ] Create a Demo environment to host LLM harnesses
    - [ ] Slop out Openshell & Turnstone working together

## Docker

## Homelab Jumpbox
- [X] Update Vagrant box to mount the entire Homelab repo as a shared folder so that I only need to pull this repo once
    - [X] TBD: Figure out how to elegantly copy the repo + silo any actions to happen on the VM only
        - Make sure secrets are never unencrypted on host machine
    - [X] Search for a provisioner box w/ a GUI so that I can do veracrypt shenanigans via the GUI & test via the CLI
        - ^ Just doing CLI only, no need for GUI
- [ ] Set up multiple SSH keys for different usages
    - [ ] Packer
    - [ ] Ansible
    - [ ] General users?
- [ ] Change from VirtualBox to something else (TBD)

## Packer
- [ ] Create an Ubuntu 24.04 install
    - [X] Connect to Proxmox
    - [X] Download the ISO & automatically generate an image
    - [ ] Create working Ansible install for a demo app
- [X] Slop out Debian 13 install
    - [ ] To be tested if it works as expected or not

## Proxmox
- [ ] Create AI Sandbox area
    - [X] Create Pool
    - [ ] Create Network(s)
    - [ ] Create API keys

## Secrets
- [x] Define "at-rest" management of IaC secrets
    - [X] Research Vault
    - [X] Research Ansible-Vault
    - [X] Research Docker Swarm Secrets vs .env files
- [X] Purchase Yubikey + USBs
    - [X] Research Yubikey + Veracrypt + USB
        - [tutorial](https://yubico.gitbook.io/yubikey5/tutorials/veracrypt)
- [X] Create Veracrypt file
- [X] Set Veracrypt file up to be used with my Yubikeys + Long Passpharse
    - [X] Using Veracrypt for variables and passwords instead of vault like Jim's Garage example
    - [-] ~~Create "Password" file in veracrypt~~~~
        - [-] ~~To use the Jim's Garage password command [Run Here](https://youtu.be/DoiBm5VC-oo?t=410)~~
    - [X] Create SSH key in veracrypt