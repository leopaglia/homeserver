# homeserver

Infrastructure-as-code for my home server (Unraid). Rebuilds the **services** on a fresh box
with minimal manual work. The host OS / array / pool setup itself is manual — see `docs/runbook.md`.

## What's in code vs. not

| Layer | In this repo? | Notes |
|---|---|---|
| Unraid OS, array, pool, network, plugins | ❌ (runbook only) | Manual, one-time; poorly suited to automation |
| Containers + compose + env *templates* | ✅ | The reproducible core |
| Service config (Home Assistant YAML, etc.) | ✅ | Files in `house/` |
| Secrets (`.env`, tokens, keys) | ❌ **never** | Gitignored; restored manually or from encrypted backup |
| App data (DBs, uploads, photos) | ❌ | Restored from backup, not git |

**Realistic rebuild = `bootstrap.sh` + restore appdata from backup + re-enter secrets.**
Not a zero-touch OS rebuild — that's a deliberate non-goal.

## Layout

- `infra/stacks/` — one dir per deployable stack (compose + `.env.example`)
- `infra/scripts/` — `bootstrap.sh` and helpers
- `apps/` — custom house app source
- `house/homeassistant/` — Home Assistant config
- `docs/runbook.md` — the manual steps (Unraid setup, secrets, gotchas)
- `AGENTS.md` — rules for AI agents (read this if you're an agent)
- `PLAN.md` — living plan + decisions log

## For AI agents

Read `AGENTS.md` first. Hard rules: no docker-socket mounts, no secrets in git,
deploys are human-gated, dev/prod stay separated, nothing exposed beyond the tailnet.

## First-time setup on a new box

1. Do the manual Unraid setup in `docs/runbook.md`.
2. Clone this repo to `/mnt/cache/dev/homeserver`.
3. For each stack you want: `cp .env.example .env` and fill in secrets.
4. Apply stacks via the Compose Manager plugin (or `infra/scripts/bootstrap.sh`).
5. Restore appdata from backup where applicable.
