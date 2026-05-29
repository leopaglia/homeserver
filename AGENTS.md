# AGENTS.md — Rules for AI agents working in this repo

> This file is read automatically by Claude Code, OpenCode, Aider, and other agents.
> It defines how you (an AI agent) must behave in this repository. These are **hard rules**,
> not suggestions. When in doubt, STOP and ask the human.

---

## What this repo is

Infrastructure-as-code for a home server (Unraid host) that runs:
- a **remote dev environment** (EnvHaven) for building projects,
- **house services** (Home Assistant for domotics, Plex/Jellyfin for media, custom apps),
- **storage** for photos/videos/media.
The goal is that this repo can rebuild the *services* on a fresh box with minimal manual work.

---

## The two-agent model — KNOW WHICH ONE YOU ARE

There are two trust domains. They are NEVER merged.

### Builder (you, when working in this repo)
- You **author and modify code/config**: compose files, Dockerfiles, Home Assistant YAML, app code, scripts.
- You operate on **text in this repo**. Your output is reviewed via git before it becomes real.
- You do **NOT** deploy to the host yourself (see "Deploys are gated" below).
### Operator (a SEPARATE runtime agent, not you)
- Runs the live house via **service APIs only** (Home Assistant API, Plex API).
- Has **no host access, no Docker socket, no SSH keys**.
- You are NOT the Operator. Do not write code that gives the Operator host access.
---

## HARD RULES (never violate)

1. **Never write code, compose, or scripts that mount the Docker socket** (`/var/run/docker.sock`)
   into a container that runs AI agents or untrusted code. If a task seems to require host/Docker
   control from inside a container, STOP and ask the human — do not improvise a socket mount.
2. **Secrets NEVER go in git.**
   - Real secrets (passwords, API keys, tokens) live only in `.env` files that are gitignored.
   - You may create and edit `.env.example` templates with placeholder values ONLY.
   - Never hardcode a secret in a compose file, Dockerfile, script, or app source.
   - If you find a real secret committed, flag it to the human immediately.
3. **Deploys are gated — you propose, the human applies.**
   - To "deploy" a service you WRITE the compose/config files into this repo.
   - You do NOT run `docker compose up` against the host, restart host containers, or change
     Unraid settings. The human applies changes (via the Compose Manager plugin or a terminal).
   - State clearly in your output: "This is ready to deploy; a human needs to apply it."
4. **Dev and prod are separated — never let them bleed.**
   - Dev stacks and prod stacks use **different networks, hostnames, ports, and data dirs**.
   - A dev app must NEVER connect to a prod database or prod service.
   - "Production" = a service that is on the household hub. Don't promote something to prod
     without the human explicitly asking.
5. **Cameras and personal data are extra-sensitive.**
   - Never write config that exposes cameras, photos, or personal data beyond the local tailnet.
   - Never expose any service to the public internet (no Tailscale Funnel, no port-forwards).
   - All remote access is via VPN (Tailscale) only.
6. **Storage paths follow the Unraid convention.**
   - Container data (bind mounts) -> `/mnt/cache/appdata/<service>/...` (the NVMe pool).
   - Bulk media -> the array (HDD) once it exists, via a share under `/mnt/user/...`.
   - Never use anonymous/named Docker volumes for data you'd want to back up; use bind mounts.
7. **Container conventions.**
   - Set `PUID=99`, `PGID=100`, `TZ=America/Montevideo` for LinuxServer-style images.
   - Use `restart: unless-stopped`.
   - Bind to `0.0.0.0` for anything that must be reachable from other devices; omit `version:` (Compose v2).
---

## Repo layout

```
infra/
  stacks/        # one dir per deployable stack: compose.yaml (+ compose.dev.yaml), .env.example
  scripts/       # bootstrap.sh, helpers
apps/            # custom house apps (source)
house/
  homeassistant/ # Home Assistant config (YAML)
docs/
  runbook.md     # MANUAL steps not captured in code (Unraid OS/array/pool setup, etc.)
AGENTS.md        # this file
PLAN.md          # the living plan / decisions log
```

---

## Where things live (host vs EnvHaven paths — important)

- Repos live on the pool at the HOST path `/mnt/cache/dev/<repo>`.
- Inside EnvHaven, `/mnt/cache/dev` is bind-mounted to `/config/workspace`, so the SAME repo is at
  `/config/workspace/<repo>` in the IDE/terminal. (These are one directory, two paths.)
- EnvHaven's `$HOME` is `/config`, which is the persistent bind-mount to
  `/mnt/cache/appdata/envhaven` on the host. Anything under `/config` survives container restarts;
  anything outside it does NOT.
- SSH keys + git config persist under `/config/.ssh` and `/config/.gitconfig` (i.e. `~`). Do git/SSH
  work from EnvHaven's terminal, not the Unraid host terminal.
- If git reports a repo as "unsafe" (owned by another user), the human runs
  `git config --global --add safe.directory /config/workspace/<repo>` — do not work around it.
## Dev loop conventions (for the monorepo apps)

- Source lives at `/mnt/cache/dev/<repo>` (host) = `/config/workspace/<repo>` (EnvHaven).
- `compose.dev.yaml` overrides the prod compose: bind-mount source, run the watch/reload command,
  bind to `0.0.0.0`, and set polling for file watchers on Unraid mounts
  (`CHOKIDAR_USEPOLLING=true` / `WATCHFILES_FORCE_POLLING=true`).
- API base URLs are ALWAYS env vars (`VITE_API_URL`, `NEXT_PUBLIC_API_URL`, `EXPO_PUBLIC_API_URL`),
  never hardcoded `localhost` — mobile devices need the server's reachable address.
## Exposing services (the gateway pattern)

- Services are reached over trusted HTTPS via the **Caddy gateway** (`infra/stacks/caddy/`), a
  dedicated Tailscale node (`gateway.taildbf97c.ts.net`) running tailscale + caddy containers.
- To expose a NEW service: add a `reverse_proxy` block to the gateway `Caddyfile` pointing at the
  service on the HOST LAN IP (`http://192.168.1.36:<port>`), NOT localhost. This is a config edit,
  not a structural change. The human applies it.
- NEVER use `tailscale serve` on the host or enable Tailscale Funnel — serve collides with the
  Unraid GUI on :443, and Funnel = public internet exposure.
---

## When to STOP and ask the human

- Any task that would require host/Docker-socket access.
- Anything involving real secrets.
- Promoting something from dev to prod (the household hub).
- Exposing any service beyond the tailnet.
- Deleting data, volumes, or anything under `/mnt`.
- Changing Unraid host settings (network, array, pool, plugins).
If a task can only be completed by breaking a hard rule, the correct action is to STOP,
explain why, and propose a rule-compliant alternative.
