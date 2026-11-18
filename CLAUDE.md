# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo does

Infrastructure-as-code that provisions a free-tier Oracle Cloud Infrastructure (OCI) ARM VM (2 OCPU, 12GB RAM, Ubuntu 24.04, 100GB disk, backups, public IP) using Terraform, then configures it with Ansible (Docker, NTP, swap, unattended-upgrades removal, No-IP dynamic DNS client). Everything runs from inside a single Docker container defined in this repo — there is no host-side Terraform/Python toolchain to install.

## Commands

All actual work happens inside the `oci` docker-compose service; there's no way to run Terraform/Ansible directly from the host.

- `make oci` — builds the tooling image (`docker-compose build`) and drops you into an interactive shell inside the container (`docker-compose run --rm oci`). This is the primary entrypoint for all work in this repo.
- `make code` — opens VS Code on the repo (`code .`).
- `make help` — lists Makefile targets (uses the `##target: @ description` comment convention — follow it if adding targets).

Inside the container (after `make oci`), the entrypoint (`docker/scripts/oci.entrypoint.sh`) automatically:
1. As root, creates user `oci` with the host UID/GID (`HOST_UID`/`HOST_GID`, set by `make oci`) and re-execs itself as that user via `setpriv`.
2. Copies SSH keys from the mounted `~/.ssh` into `/home/oci/.ssh`.
3. Installs Ansible Galaxy role dependencies (`ansible-galaxy install -r requirements.yml`).
4. Writes `~/.oci/config` (used by the Terraform OCI provider), exports `TF_VAR_tenancy_ocid`, `TF_VAR_region`, `TF_VAR_instance_public_key_path`, and runs `terraform init` in `oci-free/infrastructure`.
5. Drops you into a shell at `/code/oci-free`.

From that shell, typical operations are plain Terraform/Ansible commands:
- `cd infrastructure && terraform plan` / `terraform apply` / `terraform destroy` — provision or tear down the OCI stack.
- `cd configuration && bash ansible-init.sh` — runs `ansible-playbook playbook.yml -i inventory.ini` against the instance via the `oracle` alias of `~/.ssh/config` (its `IdentityFile` provides the key).

There is no test suite; `terraform validate` and `terraform fmt` are the only checks.

## Configuration

Config is env-var driven via a `.env` file (copy `template.env` → `.env`, never commit `.env`). Key variables: `USER_OCID`, `FINGERPRINT`, `TENANCY_OCID`, OCI/instance SSH key filenames (`PRIVATE_KEY_NAME`, `INSTANCE_PUBLIC_KEY_NAME` — resolved as paths under `~/.ssh` mounted into the container), `REGION`, and `NOIP_HOSTNAMES`/`NOIP_USERNAME`/`NOIP_PASSWORD` for the No-IP DDNS role. Secrets/keys stay on the host (`~/.ssh`, `~/.oci` are bind-mounted into the container) rather than being baked into the repo.

## Architecture

Two independent-but-sequenced layers, both under `oci-free/`:

**`infrastructure/`** — Terraform with the `oracle/oci` provider, local state. `main.tf`: compartment → VCN → internet gateway → default route table → default security list (22/80/443 TCP, 3478 UDP ingress, all egress) → subnet → NSG (ICMP rule) → ARM Ubuntu image lookup → instance (no public IP on the VNIC) → reserved public IP → backup policy + assignment. Sizing lives in `locals` (`vm_shape`, `vm_ram_size`, ...). The server pre-exists: `imports.tf` adopts it via `import` blocks keyed by `var.import_ids` (`import.auto.tfvars`, git-ignored), and the instance `ignore_changes` image/metadata/VNIC so it is never recreated. Always check `terraform plan` has no replace before apply.

**`configuration/`** — Ansible playbook (`playbook.yml`) targeting host group `ociserver` (`inventory.ini` → host `oracle`, resolved via `~/.ssh/config`). Runs four role sets in order:
1. `ubuntu-bootstrap` — removes snapd and unattended-upgrades, installs build-essential, then delegates to third-party Galaxy roles (`robertdebock.update`, `geerlingguy.ntp`, `geerlingguy.pip`, `geerlingguy.swap`, `robertdebock.reboot`) pinned by version in `requirements.yml`.
2. `docker` — delegates to `geerlingguy.docker`, adds `ubuntu` to the `docker` group, reboots.
3. `noip` — downloads, builds (via `cargo`), and daemonizes the No-IP DUC client for dynamic DNS, using `NOIP_USERNAME`/`NOIP_PASSWORD`/`NOIP_HOSTNAMES` env vars passed straight into the ansible command line.
4. `headscale` — deploys a Docker Compose stack under `/opt/headscale` (Headscale VPN server, Headplane web UI, Caddy reverse proxy) served at the No-IP hostname. Image versions are pinned in `defaults/main.yml`; `VERSIONS.md` records the last upstream check and changelog notes — read release notes before bumping. On first run it creates a Headscale API key for Headplane (`/opt/headscale/headplane/api_key`, copied to `~ubuntu/headplane_api_key`). The key expires after `headplane_apikey_expiration` (default `90d`) and the role does **not** renew it while the file exists — rotate it on the server with `~ubuntu/rotate-headplane-key.sh [expiration]` (installed from `templates/rotate-headplane-key.sh.j2`), which creates a new key, updates both key files and Headplane's `config.yaml`, and restarts Headplane.

Role-local tunables (swap size, NTP timezone, reboot delays, docker package state) live in each role's `defaults/main.yml` — prefer overriding there over hardcoding in `tasks/main.yml`.

The Terraform and Ansible layers only connect via the `oracle` SSH alias, which must point at the instance's public IP or No-IP hostname.
