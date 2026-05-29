# caddy — gateway / reverse proxy

Exposes internal services over **trusted HTTPS** on the tailnet, via a dedicated
Tailscale node named `gateway`. Fixes EnvHaven's webview issue (needs trusted HTTPS)
and becomes the front door for future services (HA, Plex, apps).

## Architecture
- `tailscale` container = a new tailnet node `gateway` (userspace, persisted identity).
- `caddy` container shares its network; terminates trusted HTTPS using the in-container
  Tailscale cert; reverse-proxies to services over plain HTTP.
- Tagged `tag:homeserver` -> covered by the one-way ACL (devices can reach it; it can't reach devices).

## Deploy (human-applied)
1. Create appdata dirs on the pool:
   ```
   mkdir -p /mnt/cache/appdata/gateway/tailscale
   mkdir -p /mnt/cache/appdata/gateway/caddy/data
   mkdir -p /mnt/cache/appdata/gateway/caddy/config
   ```
2. Provide the auth key (gitignored):
   ```
   cp .env.example .env
   # edit .env, paste the real tskey-auth-... (reusable, non-ephemeral, tag:homeserver)
   ```
3. Bring it up:
   ```
   docker compose up -d
   ```
4. Confirm the node joined: Tailscale admin console -> Machines -> `gateway` appears,
   tagged `tag:homeserver`. (If it asks to authorize, approve it.)
5. From your Mac (on the tailnet): open `https://gateway.taildbf97c.ts.net`
   -> EnvHaven IDE, trusted HTTPS, webviews working.

## Adding services later
Edit `Caddyfile`, add a block, `docker compose restart caddy`. No structural changes.

## Notes
- If the cert doesn't issue: ensure HTTPS + MagicDNS are enabled in the Tailscale admin
  console (they are), and that the `gateway` node is authorized.
- EnvHaven is reached at the HOST LAN IP (192.168.1.36:8443), not localhost, because
  Caddy shares the gateway node's network namespace.
