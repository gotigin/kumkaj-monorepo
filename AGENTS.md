# Agent guide — Kumkaj

Read this file first. If a `.cursor/rules` file disagrees with it, **this file wins**.

## Commands

- Pull-request / session gate: `./scripts/check.sh`
- Release (owner): `./scripts/release-gate.sh` — agents never run it to ship
- Local site preview: `./sites/<site>/scripts/preview-web.sh`
- App: `./khaynjo-dev` (and sibling `*-dev` shims)

**Agents never run deploy scripts** (`deploy-firebase.sh`, Cloud Run, `aws ecs …`). The deploy lock refuses agent sessions; do not invent approval.

## Freeze (A3 — until Khaynjo release 1 is at 100% on Play)

Merge only: W1/W2/W3 safety and gate work, W4 site path, W6 release-1 work, S1 security/money/order bugs, or a translation correction the owner names. No new features, no sibling-app/site/cloud edits, no new or reworded English, no drive-by Makepad patches.

## One agent per area

Work in a worktree off `origin/main` (`gate/`, `site/`, `cloud/`, `app/`). Do not pile agents into one dirty checkout. Owner merges one PR at a time after `check` is green on `main`.

## Never

- Python in this workspace
- Tests that print to a real printer (`scripts/check-tests-never-print.sh`)
- Fonts from anywhere except official upstream / `scripts/fetch-ui-fonts.sh`
- Browser automation with anything but `google-chrome-stable`
- Reading `.env`, `.env.production`, `*.jks`, `*.password`, `Internal/stripe`, `Internal/paddle`
- Treating `docs/PRODUCTION_READINESS.md`, wave docs, or old Internal handovers as the work queue — open items live in local `Internal/STATUS.md` only
- Touching Ghal Bol systemd units, ports 8765/8770, or those data dirs from this repo

## Done means

Evidence on the pull request (list id from `Internal/STATUS.md`, commands run + last lines, screenshots if a screen changed, **Not verified** list), a fresh-session review, merge through a PR with green `check`, and the owner moving the row to **verified**. A session ending is not done.

## Internal docs

`/home/four/Gotigin/Internal/` is local-only (not on GitHub). Promote a sanitized twin into this repo when a decision changes how clones/CI must behave. Never commit secrets from Internal.
