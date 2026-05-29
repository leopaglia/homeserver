# Runbook — manual steps (not in code)

These are the steps that aren't (and shouldn't be) automated. Do these by hand on a fresh box.

## 1. Unraid base install
- Install Unraid to USB flash; boot.
- (Document your specific version here once confirmed.)

## 2. Storage
- NVMe -> **pool** named `cache` (BTRFS or ZFS). NOT the array.
  - Rationale: TRIM unsupported on array; no parity write penalty; pools are the SSD home.
- Bulk HDD(s) (later) -> **array** data disk(s) for photos/videos/movies.
- Add a **parity** HDD once there's a data disk worth protecting.
- `appdata` / `system` shares live on `cache`.

## 3. Network
- Static IP at Unraid level (Settings -> Network Settings, with Docker stopped).
  - Current: `192.168.1.36 / 24`, gateway `192.168.1.1`.
- **Docker custom network type = ipvlan** (Settings -> Docker, Docker stopped).
  - Rationale: macvlan caused intermittent host-network drops (bond0/br0 disturbance).

## 4. Remote access (VPN)
- Install Tailscale (currently the Unraid plugin; long-term a dedicated container — see PLAN #9).
- Enable MagicDNS + HTTPS in the Tailscale admin console.
- `tailscale serve` (tailnet-only) to expose internal services with trusted HTTPS.
- **NEVER enable Funnel** (that's public internet exposure).
- Disable Tailscale key expiry on the node so it doesn't drop off.

## 5. Plugins
- Compose Manager Plus (run compose stacks)
- User Scripts (startup tasks / watchdogs)
- CA Appdata Backup (back up appdata)

## 6. Secrets (per stack)
- For each stack: `cp .env.example .env` and fill in real values.
- Keep an encrypted backup of the `.env` files somewhere safe (NOT in git).

## 7. VPN / exposure audit (DO THIS — and re-do after any network change)
- Confirm no router port-forwards point at the server.
- Confirm `tailscale serve` is tailnet-only, not Funnel.
- Confirm no service is bound to the WAN.
- Re-audit once cameras/HA/Plex exist — cameras must NEVER be internet-reachable.

## Known gotchas
- Unraid root filesystem (`/`, `/home`, `/root`) is in RAM — wiped on reboot. Persistent
  things live under `/mnt` (disks/pool) or `/boot` (flash). Use the `go` file / `custom-cont-init.d`
  for boot-time setup.
- EnvHaven `/config` -> `/mnt/cache/appdata/envhaven` (persistent). SSH keys etc. go there.
