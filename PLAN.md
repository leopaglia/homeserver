# HomeServer — Plan

> Living document. Status legend: ✅ done · ⏳ in progress · 🔲 todo · ❓ needs decision
> Last updated: 2026-05-29

---

## Vision

A general-purpose home server, not just a dev box. Five roles:

1. **Domotics hub** — curtains, lights, ACs, cameras, etc. (devices TBD — new home, still buying)
2. **Remote dev server** — multiple projects via EnvHaven, reachable over VPN from anywhere
3. **Storage** — photos, videos, movies
4. **Media streaming** — play media to the TV (Plex/Jellyfin)
5. **House apps** — local apps for the house (some self-built, some open-source)
**End goal:** ask an agent to *run the house* ("drop the curtains, dim the lights, put a Marvel movie on the TV") **and** have the environment largely *build itself* (agents author + configure the services).

---

## Core architecture decision: TWO agents, two trust levels

The single most important design choice. Do **not** build one omni-agent with host access that also runs the lights — that gives a convenience feature maximum blast radius.

### The Builder (EnvHaven + coding agents)
- **Job:** develop & configure services — write compose/Dockerfiles/HA config, build house apps.
- **Operates on:** code & config (text), inside its own container.
- **Access:** high capability over *code*; **host deploys are human-gated** (see below).
- **Blast radius:** its own workspace (recoverable via git / container restart).
### The Operator (runtime "run my house" agent)
- **Job:** operate already-running services — "drop curtains, play a movie."
- **Operates on:** service **APIs only** (Home Assistant API, Plex API, etc.).
- **Access:** **no host access, no Docker socket, no SSH keys.** Just API tokens to specific services.
- **Blast radius:** can mess with lights/media — annoying, not catastrophic. Safe to give broad autonomy *because it can't reach anything dangerous.*
**Key decoupling:** the scary capability (host/root) and the fun capability (run the house) are NOT the same capability. Operating the house = API calls. Only *deploying a new service* ever needs host access, and that stays gated.

```
+----------------------------------------------------------+
| UNRAID HOST (dangerous layer - minimal agent access)     |
|  +--------------+   +----------------------------------+ |
|  |  EnvHaven    |   |  Running house services          | |
|  |  (Builder)   |   |  - Home Assistant (domotics hub) | |
|  |  WRITES code |   |  - Plex/Jellyfin (media)         | |
|  |  & config    |   |  - custom house apps             | |
|  +------+-------+   |  - Postgres/Redis/etc            | |
|         | proposes  +--------------^-------------------+ |
|         | (you apply, gated)       | API calls          |
|         v                          |                    |
|  [deploy: compose plugin /    +----+---------+          |
|   gated socket-proxy]         |  Operator    |          |
|                               |  (run house) |          |
|                               +--------------+          |
|                            (only API access, no host)   |
+----------------------------------------------------------+
         ^ VPN (Tailscale) - you, from anywhere
```

### Security principles (apply across everything)
- **Scope secrets, don't pool them.** Per-repo GitHub deploy keys (not account-wide). Dev/throwaway secrets only inside the Builder; real prod secrets injected by *you* at deploy, never sitting in `/config/workspace`. Your personal SSH/identity never inside the agent container.
- **Host deploys are human-gated** until backups exist; agents *propose* (write a compose file/script), *you* apply. Loosen only later via a scoped docker-socket-proxy (limited endpoints), never the raw socket into the no-prompt agent.
- **Cameras are extra-sensitive** (privacy, not just data) — scope camera access to HA / its own service, never broadly readable.
- **Everything behind the VPN.** "Ask it from anywhere" = *you* on the tailnet, NOT services exposed to the internet.
- **No host automation without a safety net.** Backups (#20) + pool mirror (#21) are prerequisites for ANY host autonomy.
---

## Context / current state

- **Box:** Unraid (HomeServer), single NVMe in pool `cache`, ~1 TB.
- **Network:** static IP `192.168.1.36`, Docker on **ipvlan**, Tailscale tailnet `taildbf97c.ts.net` (account `paglialungalf@gmail.com`).
- **Editor:** EnvHaven (browser IDE `:8443`, SSH `:2222`), `/config` -> `/mnt/cache/appdata/envhaven`.
- **Access:** trusted HTTPS at `https://homeserver.taildbf97c.ts.net` via `tailscale serve` (kept alive by a User Scripts watchdog — see #9).
- **Project:** monorepo — Dockerized Django + Postgres + Redis (done), plus Next landing, React webapp, Expo/RN mobile (not yet containerized).
---

## Done

- Docker service fixed (array unmounted -> moved Docker/appdata to NVMe pool)
- NVMe pool `cache` created, formatted, holds `system` / `appdata`
- Static IP `192.168.1.36` (Unraid level)
- Docker network **macvlan -> ipvlan** (root cause of connection flapping)
- Tailscale connected; MagicDNS + HTTPS enabled; `serve` -> EnvHaven; Auto Update disabled
- **#8** Watchdog in **User Scripts** (re-applies serve when plugin wipes it)
- **#11** EnvHaven public key on GitHub (untested — exercised on first push)
- **#13** AI agents working inside EnvHaven IDE (keys added, one tool run)
---

## Remaining work — re-sequenced around the bigger vision

### Phase 0 — SAFETY FIRST (do before depending on the box) [promoted]
This box will hold photos, videos, and house infrastructure. Backups are no longer "nice to have" — a server the family relies on must not lose the baby photos, and host autonomy is off the table until a safety net exists.

- **#0a TRIPLE-CHECK THE VPN / exposure** [user unsure it is set up correctly]
  - Verify NOTHING is exposed to the public internet: no Tailscale **Funnel**, no router port-forwards to the server, no services bound to the WAN.
  - Confirm `tailscale serve` is **tailnet-only** (not funnel). Re-check after the #9 container migration too.
  - Check the router for any forwarded ports pointing at `192.168.1.36`.
  - Once HA/Plex/cameras exist, re-audit — cameras especially must never be internet-reachable.
- **#20 CA Appdata Backup** — back up `appdata` / container configs.
- **#20b Data backup strategy** for photos/videos/movies (3-2-1: offsite copy of irreplaceable data). Distinct from appdata backup.
- **#21 Mirror the NVMe pool** when 2nd NVMe returns (redundancy for live apps).
### Phase 1 — Harden the dev access that already works

- **#10 Persistent SSH keys in EnvHaven** — key + `config` under `/config/.ssh`, plus `custom-cont-init.d` re-link script. Ends the manual `ssh-add`. Quick win (~5 min).
- **#12 Account-wide GitHub key -> per-repo deploy keys** — scoped access; matters because agents can read `/config/.ssh`. Pairs with #10. (Aligns with the "scope secrets" principle.)
- **#9 Migrate Tailscale plugin -> dedicated container** (chosen long-term) — plugin reconciles `serve` to its empty funnel view and wipes ours; watchdog is a band-aid. Sidecar `tailscale/tailscale` container = persistent serve, no watchdog, no blips. Sequence so we don't lose access mid-swap. **Re-run #0a after this.**
### Phase 2 — The Builder model (EnvHaven authoring + gated deploy)

- **#13b Define Builder deploy gate** — agents author config freely (container-bounded); host deploys go through a human gate (Compose Manager plugin or an "apply" step). NO raw socket into the no-prompt agent. Revisit scoped socket-proxy only after Phase 0 backups exist.
- **#19 Repo location** — repos live at `/mnt/cache/dev/<repo>`, bind-mounted into EnvHaven as `/config/workspace/dev`. Confirm + clone project repo.
### Phase 3 — The dev project (the monorepo)

- **#14 Containerize the 3 frontends** (Next landing, React webapp, Expo/Metro mobile)
- **#15 Write `compose.dev.yaml`** — bind-mounts, watch/reload commands, `0.0.0.0` binding, polling flags for Unraid mount-watch. (Needs the real `compose.yaml`.)
- **#16 API base URL as env var everywhere** (no hardcoded `localhost`) — required for phone testing. (Exists, needs updating.)
- **#18 Postgres data -> pool** (`/mnt/cache/appdata/myproject/postgres`)
- **#17 Expo / phone testing** (`REACT_NATIVE_PACKAGER_HOSTNAME`, Expo Go on phone, phone on tailnet)
### Phase 4 — The house (domotics + media + Operator)

- **#30 Home Assistant** as the domotics hub — integrates curtains/lights/ACs/cameras under one API. (Don't build device control from scratch; custom apps *call* HA.)
- **#31 Device selection** [TBD — new home, still buying]. Prefer HA-supported, locally-controllable gear (Zigbee/Z-Wave/Matter over cloud-only WiFi where possible). Revisit when buying. Tackle later.
- **#32 Media server** (Plex or Jellyfin) + storage layout for movies (likely HDD array later, not NVMe pool).
- **#33 The Operator agent** — API-only access to HA + Plex; no host, no socket, no SSH. Broad autonomy OK because blast radius = lights/media.
### Phase 5 — Storage growth (when needed)

- **#40 Add HDD(s)** for bulk storage (photos/videos/movies) as an **array** data disk; NVMe pool stays for apps. Add a **parity** HDD once there's a data disk worth protecting.
### Housekeeping (anytime)

- **#22 Disable Tailscale key expiry** (currently expires ~24 Nov 2026, node would drop)
- **#23 `.36` IP collision risk** (minor — inside DHCP pool; reserve/relocate if convenient)
---

## Ideas / open questions to discuss (before committing)

> Parking lot. Add freely.

1. **Operator agent interface** — how do you talk to it? (Chat in a web UI on the tailnet? Voice? A phone app?) Affects what we build.
2. **Builder <-> Operator boundary in practice** — same chat, different modes? Two separate UIs? How do you switch between "build me X" and "run the house"?
3. _(add more)_
---

## Decisions log

- **2026-05-29:** Docker/appdata on `cache` pool (not array). NVMe -> pool, not array (TRIM, no parity penalty).
- **2026-05-29:** Docker network = **ipvlan** (macvlan caused host-network flapping).
- **2026-05-29:** Remote access via Tailscale **serve** (tailnet-only), **never Funnel** (public).
- **2026-05-29:** Long-term, run Tailscale as a **dedicated container**, retire plugin + watchdog.
- **2026-05-29:** **Two-agent model** — *Builder* (EnvHaven, code/config, host deploys human-gated) vs *Operator* (runs the house, API-only, no host access). Never merge them.
- **2026-05-29:** **Home Assistant** as the domotics hub; custom apps call its API rather than controlling devices directly.
- **2026-05-29:** **Backups + VPN audit promoted to Phase 0** — prerequisites before depending on the box or granting any host autonomy.
---

## Appended 2026-05-29 (session 2 — IaC, dev/prod hub, bootstrap)

### New decisions

- **Everything-in-code (IaC), scoped to 80%.** Repo = compose files, Dockerfiles, env *templates*,
  HA config, documented appdata layout, bootstrap script. Explicitly NOT trying to codify the
  Unraid OS/array/pool install (tarpit) — that's a manual runbook. Realistic rebuild =
  `bootstrap.sh` + restore appdata from backup + re-enter secrets. NOT zero-touch OS rebuild.
- **Secrets strategy (hard requirement).** Secrets NEVER in git. `.env` gitignored; `.env.example`
  templates only. Keep an encrypted backup of real `.env`s outside git. (Optionally SOPS/age later.)
- **Dev/prod split on one box, hub reflects the gate.** "Production" = a service surfaced on the
  household tablet/phone **hub**. The hub is a dumb dashboard (Homepage/Heimdall/Dashy for apps +
  Home Assistant dashboards for house control) — it REFLECTS what's deployed, it isn't the deploy
  mechanism. The gate is "which stacks run in the prod context," updated only via the human-applied
  deploy. Dev and prod get separate networks/hostnames/ports/data — never share DBs/appdata.
- **AGENTS.md enforces the security model.** Agents in the repo self-enforce: no docker-socket
  mounts, no secrets in git, deploys proposed-not-applied, dev/prod separation, nothing past the
  tailnet. STOP-and-ask on any host/secret/deploy/expose action.
### New plan items

- **#50 Starter repo skeleton** — CREATED (this session). `AGENTS.md`, `README.md`, `.gitignore`,
  `docs/runbook.md`, `infra/scripts/bootstrap.sh`, example `infra/stacks/envhaven/` stack.
  TODO: drop into `/mnt/cache/dev/homeserver`, `git init`, first commit + push (needs #10 SSH).
- **#51 Household hub** (Phase 4) — pick a dashboard shell (Homepage/Heimdall/Dashy) + HA dashboards;
  tablet + phone as the production surface, tailnet-only.
- **#52 Secrets backup mechanism** — encrypted store/backup for real `.env`s (Phase 0-adjacent).
### Suggested next-action order (prerequisites before "build inside")
1. **#0a** quick VPN/exposure check (you're unsure it's correct).
2. **#10** persistent SSH keys in EnvHaven (so agents can commit/push).
3. **#19** clone repo location `/mnt/cache/dev/homeserver`; drop the #50 skeleton in.
4. `git init` + first commit + push (exercises #11 key; informs #12 deploy-key switch).
5. From here, build INSIDE the server: agents read AGENTS.md + PLAN.md and scaffold stacks.
---

## Appended 2026-05-29 (session 2 cont. — VPN audit + tailnet lockdown)

### Done this session
- **#0a VPN/exposure audit — COMPLETE.** No Tailscale Funnel; no public exposure; verified by
  disabling Tailscale on the Mac (access correctly refused). Router port-forwards checked.
- **Removed `tailscale serve` + the User Scripts watchdog entirely.** Root cause learned:
  `tailscale serve` binds the tailnet :443, which COLLIDES with Unraid's own nginx GUI on :443 —
  this took the GUI down. Lesson: do not use `tailscale serve`; use a reverse proxy on its own
  address/port instead (Caddy, planned).
- **Tailnet ACL — one-way lockdown in place.** Single grant:
  `src: autogroup:member → dst: tag:homeserver, ip:*`. Server is tagged `tag:homeserver`.
  Default-deny does the rest: devices → server allowed; server → devices DENIED; device → device DENIED.
  - Verified: real TCP from server → Mac **times out (blocked)**.
  - LESSON: `tailscale ping` tests the tunnel path BELOW ACL filtering — it is NOT a valid ACL test
    and will "pong" even when ACLs block real traffic. Test with real traffic
    (`bash -c 'cat </dev/null >/dev/tcp/<ip>/<port>'`) or the admin console access checker.
- **Bonus:** tagging the server (tag:homeserver) means the node no longer has key expiry —
  this resolves #22 (Tailscale key expiry).
### Decisions added
- **2026-05-29:** Abandon `tailscale serve` permanently (collides with Unraid nginx on :443).
  Expose services via a reverse proxy (Caddy) on its own tailnet identity/port instead.
- **2026-05-29:** Tailnet is **one-way locked**: devices may reach the server; the server (and its
  agents) may NOT initiate connections to personal devices. Enforced via ACL default-deny + single grant.
### Next: build Caddy gateway (Option A)
- Caddy as a container with its OWN Tailscale identity (own `*.ts.net` name, own :443 — no collision
  with Unraid nginx). Provides trusted HTTPS to EnvHaven (fixes the original webview problem) and
  becomes the front door for HA/Plex/apps later.
- Tag the Caddy/gateway node too so the same one-way ACL protection covers it.
- Needs a Tailscale **auth key** (admin console) for the container to join the tailnet.
### One-way ACL — verified end-to-end (2026-05-29)
Proved causation, not just correlation, via blocked→allowed→blocked cycle:
- Only `member → tag:homeserver`: server→Mac TCP = **timeout (blocked)** ✅
- Temp `tag:homeserver → member` added: server→Mac TCP = **instant "connection refused" (allowed)** ✅
- Temp rule deleted: server→Mac TCP = **timeout (blocked) again** ✅
Interpretation note: "connection refused" (instant) = packet REACHED the Mac (allowed, port closed);
"timeout" (hangs full duration) = packet DROPPED by ACL (blocked). Judge by speed, not the script's label.
Final state: single grant `member → tag:homeserver`. One-way lockdown active and verified.
---

## Future capabilities (captured, not scheduled)

- **Game streaming (LAN).** Run Steam/indie games on the server, stream to the Mac over the LAN.
  - Prereq: a **GPU** in the server (the real blocker — no GPU today).
  - Stack: GPU passthrough to a **VM** (robust for Steam) + **Sunshine** (host) + **Moonlight** (Mac).
  - LAN-only by design (no remote/VPN needed) -> near-native latency; indie titles fine, even moderately twitchy ones.
  - Fully independent of the web-service architecture (Caddy/agents/Tailscale). Slots in later as a parallel VM.
  - GPU-shopping note: consider iGPU-for-host vs dGPU-for-passthrough so the host keeps a display/transcode path.
---

## Appended 2026-05-29 (session 2 cont. — Caddy gateway WORKING)

### ✅ Caddy gateway — DONE and serving EnvHaven over trusted HTTPS
EnvHaven (and future services) reachable at `https://gateway.taildbf97c.ts.net` with a real
trusted cert -> the original webview problem is SOLVED.

### Architecture (the working design)
- Two **official** containers (built to last — vendor-maintained, not experimental/3rd-party):
  - `tailscale/tailscale` -> joins the tailnet as its OWN node `gateway` (separate from
    `homeserver`/plugin). Userspace mode. Identity persisted on the pool.
  - `caddy:2-alpine` -> shares the tailscale node's network (`network_mode: service:tailscale`),
    terminates trusted HTTPS using the Tailscale cert, reverse-proxies to services over plain HTTP.
- `gateway` node is tagged `tag:homeserver` -> automatically covered by the one-way ACL
  (devices can reach it; it cannot reach devices). Tagging also disables key expiry.
- Files: `infra/stacks/caddy/` -> `compose.yaml`, `Caddyfile`, `.env.example` (+ gitignored `.env`).
### WHY a separate Tailscale node (not the plugin) for the gateway
- The host's nginx GUI owns the host's :443. A separate node = its own :443 -> NO collision
  (the collision that took the Unraid GUI down earlier when using `tailscale serve`).
- Two official images + standard socket-share is MORE durable than the seam-free alternatives
  (caddy-tailscale plugin = experimental; combined images = single-maintainer). Solid > clever.
### 🔑 THE CRITICAL GOTCHA (this took ages — do not lose it)
Caddy's Tailscale cert manager looks for the daemon socket at
`/var/run/tailscale/tailscaled.sock`. Two traps:
1. `network_mode: service:tailscale` shares the NETWORK, not the FILESYSTEM — so the socket
   must be shared explicitly via a named volume mounted at `/var/run/tailscale` in BOTH containers.
2. By default the tailscale image runs `tailscaled --socket=/tmp/tailscaled.sock` and only puts a
   SYMLINK at `/var/run/tailscale/tailscaled.sock -> /tmp/tailscaled.sock`. `/tmp` is NOT shared,
   so inside Caddy that symlink resolves to an empty path -> "no such file or directory".
   **FIX:** set `TS_SOCKET=/var/run/tailscale/tailscaled.sock` on the tailscale container so the
   daemon creates the REAL socket (srw...) in the shared volume — not a symlink into unshared /tmp.
   Verify both containers show `srw-...` (a socket), NOT `lrwx...` (a symlink), at that path.
### Working compose essentials (infra/stacks/caddy/compose.yaml)
- tailscale env: `TS_AUTHKEY` (from .env), `TS_STATE_DIR=/var/lib/tailscale`, `TS_USERSPACE=true`,
  `TS_AUTH_ONCE=true`, **`TS_SOCKET=/var/run/tailscale/tailscaled.sock`** (the fix).
- shared named volume `ts-sock:` mounted at `/var/run/tailscale` in BOTH services.
- caddy: `network_mode: service:tailscale`, mounts Caddyfile + /data + /config + ts-sock.
- Caddyfile: `gateway.taildbf97c.ts.net { reverse_proxy http://192.168.1.36:8443 }`
  (reach services at the HOST LAN IP, not localhost — localhost in the shared netns = the gateway node).
- Recreate after volume/env changes with `docker compose down && up -d` (restart won't add volumes).
### Compose Manager + repo (the IaC wiring that works)
- Compose Manager **Projects Folder** set to `/mnt/cache/dev/homeserver/infra/stacks/` -> every
  stack in the repo auto-appears in the Unraid GUI. "In the repo" == "in the GUI", one location.
- EnvHaven relocated into the repo at `infra/stacks/envhaven/` (compose.yaml + gitignored .env).
  Its DATA volume stays at `/mnt/cache/appdata/envhaven` (untouched — only the definition moved).
- Plugin-generated cruft is gitignored: has_build, name, started_at, autostart, last_cmd.log,
  last_result.json, compose.override.yaml, docker-compose.override.yml.
- EnvHaven uses the prebuilt image `ghcr.io/envhaven/envhaven:latest` (no local build needed;
  the cloned repo's Dockerfile/.git are NOT vendored into our repo).
### Decisions added
- **2026-05-29:** Gateway = two official containers (tailscale + caddy) sharing netns, NOT the
  experimental caddy-tailscale plugin or a single-maintainer combined image. Durability via
  official images + standard patterns.
- **2026-05-29:** Caddy reaches services at the host LAN IP (192.168.1.36), since it lives in the
  gateway node's network namespace where localhost != host.
- **2026-05-29:** IaC source of truth = `/mnt/cache/dev/homeserver/infra/stacks/`, which is also
  the Compose Manager projects folder. Future stacks just appear in the GUI.
### Still open (near-term)
- Pin image versions (`caddy:2.x`, `tailscale:v1.xx`) instead of `:latest`/`:2-alpine` for
  reproducibility — a real "build to last" follow-up.
- **Reboot-survival test:** reboot the box once, confirm `gateway` rejoins + HTTPS still serves
  (proves persistence end-to-end).
- Commit this stack to the repo (then #10 persistent SSH so it can be pushed).
### Reboot / autostart (verified)
- Reboot-survival test PASSED: `gateway` rejoined tailnet + HTTPS served EnvHaven automatically.
- Compose stacks set to **autostart** in Compose Manager (envhaven + caddy).
- GOTCHA: the **array** did not auto-start on boot. Fix: Settings -> Disk Settings ->
  "Enable auto start" = Yes. (Unraid also disables array auto-start after an UNCLEAN shutdown
  as a safety measure — if it keeps turning off, check the shutdown time-out is long enough for
  Docker to stop gracefully, else shutdowns get force-killed and flagged unclean.)
- Full hands-off chain: boot -> array auto-starts -> appdata available -> Compose autostarts
  stacks -> gateway rejoins tailnet -> HTTPS serves. No manual steps.
---

## Appended 2026-05-29 (session 2 cont. — persistent SSH + workspace mount)

### ✅ #10 Persistent SSH keys in EnvHaven — DONE
- KEY FACT: in EnvHaven, `$HOME` **is `/config`** (which is the persistent bind-mount to
  `/mnt/cache/appdata/envhaven`). So `~/.ssh` == `/config/.ssh` and persists natively —
  **no `custom-cont-init.d` re-link script needed** (the lucky path).
- Dedicated key generated at `/config/.ssh/id_ed25519` (ed25519, no passphrase, runs unattended).
  Perms: key 600, pub 644, config 600, dir 700. Owned by `abc:users` (EnvHaven's container user,
  mapped to PUID 99 / PGID 100) — this is correct, not a problem.
- `/config/.ssh/config` pins `Host github.com -> IdentityFile /config/.ssh/id_ed25519,
  IdentitiesOnly yes` — ends the manual `ssh-add` dance permanently.
- git identity set via `git config --global` (writes to `~/.gitconfig` -> `/config`, persists).
### ✅ #11 GitHub key registered — DONE (account-wide for now)
- Public key added to GitHub as an **account-wide** SSH key (chosen over per-repo deploy key
  for now, for convenience). `ssh -T git@github.com` authenticates.
- NOTE #12 still stands as a future hardening: switch account-wide -> per-repo **deploy keys**,
  because EnvHaven agents can read `/config/.ssh`. Account-wide = a rogue agent could push to any
  repo. Revisit when running agents with more autonomy.
### Gotchas hit + fixes (keep these)
- **Two terminals, two filesystems:** EnvHaven's terminal sees `/config/.ssh`; the Unraid HOST
  terminal sees the same files at `/mnt/cache/appdata/envhaven/.ssh`. Do git/SSH work in
  EnvHaven's terminal (where `$HOME=/config`), not the host.
- **git "unsafe repository" warning** (folder owned by another user): the repo is owned by `root`
  (created from host) while EnvHaven runs as `abc`. Fix:
  `git config --global --add safe.directory /config/workspace/<repo>`. If write-permission issues
  appear, also `chown -R 99:100 /mnt/cache/dev/<repo>` on the host.
### Workspace mount (EnvHaven sees the dev repos)
- EnvHaven's real running compose originally had ONLY `/mnt/cache/appdata/envhaven:/config`
  (no dev mount) — so repos at `/mnt/cache/dev` were invisible inside the IDE.
- Added a bind mount so the repos show in the IDE. **Chosen target = `/config/workspace`**
  (NOT `/config/workspace/dev`) so repos appear directly under `workspace/` with no extra `dev`
  level in the tree:
  ```
  volumes:
    - /mnt/cache/appdata/envhaven:/config
    - /mnt/cache/dev:/config/workspace
  ```
- CONSEQUENCE: `/config/workspace` now overlays `/mnt/cache/dev` (they are the same dir).
  Anything previously loose in the appdata `workspace/` is shadowed (not deleted; still on host at
  `/mnt/cache/appdata/envhaven/workspace/`). Files created in `workspace` now land in
  `/mnt/cache/dev` on the host.
- NOTE: this updates the AGENTS.md convention (was `/config/workspace/dev`); repos are now at
  `/config/workspace/<repo>`. Re-trust repos with safe.directory at the new path if needed.
- Recreate (not restart) after the volume change: `docker compose down && up -d`.
### Updated near-term next steps
- ✅ Caddy gateway working + reboot-proven; ✅ SSH persistent; ✅ repos visible in IDE.
- 🔲 **Commit + push** the working state from inside EnvHaven (caddy stack, envhaven relocation,
  PLAN/AGENTS updates). First push exercises the GitHub key end-to-end.
- 🔲 Pin image versions (caddy/tailscale) — reproducibility.
- 🔲 #12 per-repo deploy keys (hardening, when running agents with more autonomy).
- 🔲 Phase 0 backups (#20 CA Appdata Backup, #20b data backup) before depending on the box.
- (Phase 3 dev project pushed further down the line per user — the server/home-server matters more.)
