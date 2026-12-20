# headscale / headplane version tracking

Pinned versions live in `defaults/main.yml` (`headscale_version`, `headplane_version`).

## Last check: 2026-12-20

| Component | Pinned | Latest upstream | Released | Source |
|---|---|---|---|---|
| headscale | 0.29.8 | v0.29.8 (pre: v0.30.0-alpha.1) | 2026-11-26 | https://github.com/juanfont/headscale/releases/tag/v0.29.8 |
| headplane | 0.8.3 | v0.8.3 | 2026-12-13 | https://github.com/tale/headplane/releases/tag/v0.8.3 |

Bumped headplane 0.8.2 → 0.8.3 on 2026-12-20: agent no longer crashes when Headscale sends a machine without an address, and now trusts extra CAs from `NODE_EXTRA_CA_CERTS` / `headscale.tls_cert_path`. No config schema changes. Headscale stays at 0.29.8 (latest stable; `v0.30.0-alpha.1` is a pre-release with breaking config/CLI changes and irreversible DB migrations).

Bumped headscale 0.29.7 → 0.29.8 on 2026-12-04: peers now carry their own capability version, fixing connections between Tailscale >= v1.106 and older clients. No config schema changes. Minimum supported Tailscale client: v1.80.0.

Bumped headscale 0.29.6 → 0.29.7 on 2026-11-16: security release (DoS fixes from oss-scanner/Tailworm findings), no config schema changes. Metrics no longer exposed via Noise to unregistered clients. Upstream also recommends Tailscale clients >= v1.104.4 on nodes.

Bumped from 0.29.4/0.7.1 on 2026-10-26. Notes checked before bumping:
- headscale 0.29.4 → 0.29.6: patch releases, no config schema changes.
- headplane 0.7.1 → 0.8.2: no config key changes; all keys used by `templates/headplane-config.yaml.j2` still valid. 0.8.0 adds a structured ACL editor (drops HuJSON comments when used), 0.8.1 fixes actions behind a TLS-terminating reverse proxy (our Caddy setup), 0.8.2 is a security update (Node.js 24.22.1 / Go 1.27.3, GHSA-jhh3-g853-mxjc) and fixes duplicate agent machine registration.

Previously bumped from 0.28.0/0.6.3 on 2026-09-25. Notes checked before bumping:
- headscale 0.28.0 → 0.29.4: no breaking config schema changes, only bugfixes/features (SSH check action, policy tests, tags-as-identity landed in 0.28.0 already).
- headplane 0.6.3 → 0.7.1: **0.7.0 consolidated some config options** (see https://github.com/tale/headplane/blob/main/config.example.yaml). Compared against this role's `templates/headplane-config.yaml.j2` — all keys in use (`server.host/port/base_url/cookie_secret/cookie_secure/data_path`, `headscale.url/config_path/api_key`, `integration.docker.enabled/container_label/socket`) are still valid in 0.7.1, so no template changes were needed. headplane 0.7.0+ requires headscale 0.27.0+ (satisfied).

No automated update mechanism exists — check manually against:

```
curl -s https://api.github.com/repos/juanfont/headscale/releases/latest | grep -E '"tag_name"|"published_at"'
curl -s https://api.github.com/repos/tale/headplane/releases/latest | grep -E '"tag_name"|"published_at"'
```

Before bumping, read the release changelog for breaking changes — headscale minor/major bumps often change the config schema (`config.yaml.j2` template in this role), and headplane's `config.yaml.j2` may need matching adjustments.
