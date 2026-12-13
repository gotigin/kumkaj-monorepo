# Moklanjo — LAN realtime pilot checklist

Owner-run validation for offline-first Server + Clients. Product code readiness:
[`../../../docs/PRODUCTION_STATE_FOR_OFFLINE_USAGE.md`](../../../docs/PRODUCTION_STATE_FOR_OFFLINE_USAGE.md).
Owner guide: [`../../../docs/LAN_QUICK_START.md`](../../../docs/LAN_QUICK_START.md).
Ports: TCP **7857**, UDP **7858**. Protocol: `LAN_PROTOCOL` **2** — **same build on every device**.

Moklanjo is a **complete courier OS**. This checklist proves Extra tills work on
that OS; it does not invent franchise-only or solo-only builds.

## Setup

- [ ] One supported device in **Server Mode** (Windows, Linux, or Android with the machines we have; a Mac the same way once we have one) → Settings → Extra tills → **Allow**
- [ ] Firewall: **Allow other devices to connect** if that OS asks (Windows rule name **Moklanjo LAN**)
- [ ] Optional: **Start with this computer** after a power cut (Windows and Linux)
- [ ] Two or more other supported devices on the **same SSID** (not guest / client-isolation VLAN) — desktop, laptop, tablet, or phone, any mix
- [ ] Pair each with the six-digit code (or manual Server IP) → Staff PIN → header **Live**
- [ ] Printers on the Server: Receipt + AWB label routes set

## Instant books

- [ ] Book / settle / Ops status change on counter → second device shows the same day book / Ops without waiting only for the 20 s safety pull
- [ ] Turn off Wi‑Fi on one Client → **Offline · N waiting** (if queued); restore → **Sending** → **Live**, no money double
- [ ] Rider path (if used): rider mode write → outbox drains to Server over office Wi‑Fi

## AP / sleep / mixed path

- [ ] Flip AP client isolation briefly: Clients go Offline; off again → Live (or manual IP still works)
- [ ] Sleep one Client for 2–5 min (lid closed, screen off, or phone sleep) → wake → Live within a few seconds
- [ ] Mixed protocol: one older build on any supported platform vs the new Server → **Update the app**, queue kept
- [ ] Lunch-length soak: no Live↔Offline flap on a quiet desk; no UI freeze on sync

## Pass

**Live** under load, gap recovery via one `/sync`, sole-writer money safe, no silent dupes.
Mark `LAN_PILOT_PASSED` on the website only after this run ([`MOKLANJO_RELEASE.md`](MOKLANJO_RELEASE.md) O6 / W3).

## Doctrine reminders

- One Server books file per courier desk; one install may hold several, one open at a time, and only the open desk answers Clients ([`multi-server-isolated-books`](../../../.cursor/rules/multi-server-isolated-books.mdc), 2026-12-05). Server Mode creates the first, opens the only one, or lists them.
- Multi-outlet = each outlet its own Server (a second server on this install, or a separate device). Two outlets trading at the same hour still need two devices. Branches screen is **export/import day**, not an in-book branch switch (Add branch stays hidden).
- Shop face (hide Riders, cash-only, Ops depth) = Settings / templates — not a second app.
