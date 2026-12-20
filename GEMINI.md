# GEMINI.md

Guidance for working in this repository.

## Overview

Infrastructure-as-code that provisions a free-tier Oracle Cloud Infrastructure (OCI) ARM VM (2 OCPU, 12GB RAM, Ubuntu 24.04, 100GB boot disk, daily backups, reserved public IP) with Terraform, then configures it with Ansible (Docker, NTP, swap, unattended-upgrades removal, No-IP DDNS, Headscale/Headplane/Caddy stack).

All work runs inside the `oci` docker-compose service defined in this repo; there is no host-side Terraform/Ansible toolchain.

## Commands

From the host:
- `make oci` — builds the tooling image (`docker-compose build`) and opens an interactive shell in the container (`docker-compose run --rm oci`). Primary entrypoint.
- `make code` — opens VS Code (`code .`).
- `make help` — lists Makefile targets (follow the `##target: @ description` comment convention when adding targets).

Inside the container, `docker/scripts/oci.entrypoint.sh` automatically:
1. Creates user `oci` matching `HOST_UID`/`HOST_GID` (passed by `make oci`) and re-execs as that user via `setpriv`.
2. Copies `~/.ssh` into `/home/oci/.ssh`.
3. Installs Ansible Galaxy roles (`ansible-galaxy install -r requirements.yml`).
4. Writes `~/.oci/config`, exports `TF_VAR_tenancy_ocid`, `TF_VAR_region`, `TF_VAR_instance_public_key_path`, and runs `terraform init -input=false` in `oci-free/infrastructure`.
5. Drops into a shell at `/code/oci-free`.

From that shell:
- `cd infrastructure && terraform plan` / `terraform apply` / `terraform destroy`
- `cd configuration && bash ansible-init.sh` — runs `ansible-playbook playbook.yml -i inventory.ini` against the `oracle` SSH alias in `~/.ssh/config`.

There is no test suite; use `terraform validate` and `terraform fmt` for checks.

## Configuration

Env-var driven via `.env` (copy `template.env` → `.env`, keep `.env` uncommitted). Key variables: `USER_OCID`, `FINGERPRINT`, `TENANCY_OCID`, `PRIVATE_KEY_NAME`, `INSTANCE_PUBLIC_KEY_NAME` (filenames under host `~/.ssh`), `REGION`, and `NOIP_HOSTNAMES` / `NOIP_USERNAME` / `NOIP_PASSWORD`. Secrets stay on the host (`~/.ssh`, `~/.oci` are bind-mounted into the container).

## Architecture

Two sequenced layers under `oci-free/`, connected only via the `oracle` SSH alias (pointing to the instance's public IP or No-IP hostname):

- **`infrastructure/`** — Terraform (`oracle/oci` provider, local state). `main.tf` provisions compartment → VCN → internet gateway → default route table → default security list (22/80/443 TCP, 3478 UDP ingress, all egress) → subnet → NSG (ICMP rule) → ARM Ubuntu image lookup → instance (no VNIC public IP) → reserved public IP → backup policy + assignment. Sizing lives in `locals`. The server pre-exists: `imports.tf` adopts it via `import` blocks keyed by `var.import_ids` (`import.auto.tfvars`, git-ignored), and `oci_core_instance.this` sets `ignore_changes` on `source_details[0].source_id`, `metadata`, `create_vnic_details`, and `availability_domain` so it is never recreated. Verify `terraform plan` shows no replace before applying.
- **`configuration/`** — Ansible (`playbook.yml`) targeting `ociserver` (`inventory.ini` → `oracle`). Runs four roles in order:
  1. `ubuntu-bootstrap` — removes `snapd` and `unattended-upgrades`, disables `apt-daily.timer` / `apt-daily-upgrade.timer` (to avoid apt lock hangs), installs `build-essential`, `duf`, `make`, `python3`, `python3-pip`, `jq`, then includes pinned Galaxy roles (`robertdebock.update`, `geerlingguy.ntp`, `geerlingguy.pip`, `geerlingguy.swap`, `robertdebock.reboot`). Keep `geerlingguy.pip` at `3.0.1` — `3.1.x` unconditionally deletes the system Python `EXTERNALLY-MANAGED` marker.
  2. `docker` — includes `geerlingguy.docker`, adds `ubuntu` to `docker`, reboots.
  3. `noip` — downloads, builds (via `cargo`), and daemonizes `noip-duc` using `NOIP_USERNAME`, `NOIP_PASSWORD`, `NOIP_HOSTNAMES` from the environment.
  4. `headscale` — deploys Docker Compose under `/opt/headscale` (Headscale, Headplane UI, Caddy reverse proxy) at `NOIP_HOSTNAMES`. Image versions live in `defaults/main.yml`; check `oci-free/configuration/roles/headscale/VERSIONS.md` and upstream release notes before bumping. First run creates the Headplane API key at `/opt/headscale/headplane/api_key` (copied to `~ubuntu/headplane_api_key`), expiring after `headplane_apikey_expiration` (default `90d`). The role does not renew it once the file exists — rotate it on the server with `~ubuntu/rotate-headplane-key.sh [expiration]` (from `templates/rotate-headplane-key.sh.j2`).

Override role-local tunables (swap size, NTP timezone, reboot delays, docker package state) in each role's `defaults/main.yml` rather than hardcoding in `tasks/main.yml`.
