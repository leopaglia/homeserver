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
