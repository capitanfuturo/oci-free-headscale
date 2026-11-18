# oci-free-headscale

Provision an OCI free-tier ARM VM with [Terraform](https://www.terraform.io/) and configure it as a [Headscale](https://headscale.net) VPN server with [Ansible](https://www.ansible.com/). The instance has:

- 2 OCPU, 12 GB RAM, ARM shape `VM.Standard.A1.Flex`
- Ubuntu 24.04, 100 GB boot disk
- daily volume backup policy
- reserved public IP

## Requirements

A Linux or WSL2 environment with `make`, `docker` and `docker-compose`, and an OCI account (free tier is enough). Terraform state is local (`oci-free/infrastructure/terraform.tfstate`, git-ignored): back it up.

## Getting started

Clone the repository, copy `template.env` to `.env`, fill in the values, then run `make oci`. It builds the tooling image and opens a shell in the container with `~/.ssh` and `~/.oci` mounted, `~/.oci/config` written and `terraform init` already done. The shell runs as user `oci` with your host UID/GID (passed by `make oci`), so files created in the repo and in `~/.oci` stay owned by you.

### Where to find the `.env` values

- **USER_OCID** (`ocid1.user.oc1..aaaa...`) — OCI Console → profile icon (top right) → *My profile*, "OCID" field of the user.
- **FINGERPRINT** — same *My profile* page → tab *Tokens and Keys* → *API keys* section. If you don't have an API key yet, generate one there ("Add API Key"): OCI lets you download the private key (used for `PRIVATE_KEY_NAME`) and shows the fingerprint plus a ready-made config block (which also contains the user OCID, tenancy OCID, and region).
- **TENANCY_OCID** (`ocid1.tenancy.oc1..aaaa...`) — OCI Console → profile → *Tenancy* (your tenant name), or the "Tenancy: `<name>` (OCID: ...)" link at the bottom of every console page.
- **PRIVATE_KEY_NAME** — the private key of the API key pair generated in the "Add API Key" step above. Save them under `~/.ssh` on the host (it's mounted into the container at `/home/oci/.ssh`), and set only the file name here (e.g. `ssh-oci.key`), not the full path.
- **INSTANCE_PUBLIC_KEY_NAME** — public key of a **separate** SSH key pair (e.g. `ssh-keygen -t ed25519 -f ~/.ssh/instance-key`), injected into the VM as `ssh_authorized_keys`. Its private key goes in the `IdentityFile` of the `oracle` SSH alias.
- **REGION** — the OCI region of your account (e.g. `eu-milan-1`, `eu-frankfurt-1`), shown at the top right of the OCI console (region selector) or in the config block shown when you generate the API key.
- **NOIP_HOSTNAMES / NOIP_USERNAME / NOIP_PASSWORD** — create an account on [noip.com](https://www.noip.com), register a free hostname, and use your login credentials there. Required both for the No-IP DDNS client and as the public domain for the Headscale VPN server (`https://<NOIP_HOSTNAMES>`).

Note: the OCI free tier limits you to 2 API keys per user at a time — if you already have others active, you may need to remove one before generating a new one.

## Adopting the existing server

If the server already exists in OCI, import it into Terraform state once, without recreating anything:

1. List the OCIDs of the resources in the `oci-free` compartment (or copy them from the OCI console):

   ```
   oci search resource structured-search --query-text \
     "query all resources where compartmentId = '<COMPARTMENT_OCID>'" \
     --query 'data.items[].{type:"resource-type", name:"display-name", id:identifier}' --output table
   ```

   The NSG rule id is not listed there: get it with `oci network nsg rules list --nsg-id <NSG_OCID> --query 'data[].id'` and write it as `networkSecurityGroups/<NSG_OCID>/securityRules/<RULE_ID>`.

2. Fill them in:

   ```
   cd /code/oci-free/infrastructure
   cp import.auto.tfvars.example import.auto.tfvars
   ```

3. Check the plan: it must show only imports and in-place updates, **no destroy/replace**. If something would be replaced, align `main.tf` to the real resource before applying.

   ```
   terraform plan
   ```

4. Apply, then delete `import.auto.tfvars`:

   ```
   terraform apply
   ```

`terraform output instance_public_ip` now shows the server IP. The instance ignores changes to image, SSH key metadata and VNIC, so a newer Ubuntu image never recreates it.

## Creating the stack from scratch

Without `import.auto.tfvars`, `terraform apply` creates compartment, VCN, instance, public IP and backup policy. Then add the new IP as `oracle` in `~/.ssh/config` (see below).

## Configuring the instance

Ansible reaches the server through the `oracle` host alias of `~/.ssh/config` (copied into the container), e.g.:

```
Host oracle
    User ubuntu
    HostName <your-domain-or-ip>
    IdentityFile ~/.ssh/ssh-oci.key
```

Run the playbook:

```
cd /code/oci-free/configuration
bash ansible-init.sh
```

It removes `snapd`/`unattended-upgrades`, updates the system, configures NTP and swap, and reboots (`ubuntu-bootstrap`); installs Docker (`docker`); installs the No-IP DDNS client (`noip`); and deploys Headscale using `NOIP_HOSTNAMES` as domain (`headscale`). Check it with `ansible ociserver -m ping`.

## Headscale VPN server

The `headscale` role deploys a self-hosted, Tailscale-compatible control server on the instance, as three Docker containers managed via `docker compose` in `/opt/headscale`:

- **headscale** — the control-plane server itself, storing state in a local SQLite database and using Tailscale's default DERP relay map.
- **headplane** ([tale/headplane](https://github.com/tale/headplane)) — a web UI to manage users, nodes, DNS and ACLs, served under the `/admin` path. The playbook automatically provisions a headscale API key for it (via `docker exec headscale headscale apikeys create`) and a random cookie secret, both stored under `/opt/headscale/headplane/`.
- **caddy** — reverse proxy in front of both, terminating TLS with an automatic Let's Encrypt certificate for the domain in `NOIP_HOSTNAMES`.

No changes to the Terraform infrastructure are needed: the default security list already opens ports 80/443, which is all Headscale requires (it doesn't act as a DERP relay, so no extra WireGuard port has to be exposed).

### First-time setup

After the playbook has run at least once, SSH into the instance and:

1. Create your first user:

   ```
   docker exec -it headscale headscale users create <username>
   ```

2. Generate a personal API key to log into the admin UI (this is separate from the one the playbook auto-generates for headplane's own backend access):

   ```
   docker exec -it headscale headscale apikeys create --expiration 90d
   ```

3. Open `https://<your-domain>/admin` and paste the API key into headplane's login page.

4. Connect a client:

   ```
   tailscale up --login-server https://<your-domain>
   ```

   Approve the new node from the admin UI, or with `docker exec -it headscale headscale nodes list` / `headscale nodes register`.

## Destroying the stack

```
cd /code/oci-free/infrastructure
terraform destroy
```

### Troubleshooting: `terraform destroy` fails to delete the compartment

OCI refuses to delete a compartment that still holds resources, such as automatic boot volume backups created by the backup policy. List them:

```
oci search resource structured-search --query-text \
  "query all resources where compartmentId = '<COMPARTMENT_OCID>'"
```

Delete each one (e.g. `oci bv boot-volume-backup delete --boot-volume-backup-id <OCID> --force`) and run `terraform destroy` again. A `TERMINATED` instance is purged by OCI automatically within hours/days.

