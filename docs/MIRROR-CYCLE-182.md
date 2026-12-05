# Mirror cycle 182 (macOS): README / workflow auto-update

Target: Android commits `c48e8edd` + `591704cf` on
Kaleaon/Linkpoint-Android main (remote head `591704cf`,
v2.0.0.96) — README gets a live shields.io badge plus a
marker-wrapped `Current release` block, and `publish.yml`
gains an `update-readme` job (needs `[build, release]`,
`contents: write`) that rewrites the marker block to the
just-published version, commits `[skip ci]` as
github-actions[bot], retries 3x on fresh main.
README-only pushes are paths-ignored by publish, so no loop.

## README findings (before this cycle)

- The README already carried an honest line, no stale version
  to correct: `**Current release:** none published yet ·
  [Releases](https://github.com/Kaleaon/linkpoint-mac/releases)`.
- Zero releases verified from the source of truth, not
  assumed: `GET /repos/Kaleaon/linkpoint-mac/releases` → `[]`
  (HTTP 200).

## What landed

- Live shields.io badge for Kaleaon/linkpoint-mac, same shape
  as Android's:
  `[![Latest release](https://img.shields.io/github/v/release/Kaleaon/linkpoint-mac?label=latest%20release)](https://github.com/Kaleaon/linkpoint-mac/releases/latest)`.
  The badge is honest with zero releases — shields shows
  "no releases" until the first one publishes.
- The existing `Current release: none published yet` line
  wrapped VERBATIM in the `<!-- LATEST-RELEASE:START -->` /
  `<!-- LATEST-RELEASE:END -->` markers. Decision: markers
  WITH the honest placeholder, not deferred — the anchor
  exists now, no version is invented, and the future
  update-readme job has a defined target to rewrite. The
  placeholder text is replaced by that job when the first
  release publishes.
- No Swift changes (none expected); `Linkpoint.xcodeproj`
  untouched.

## Workflows

- The repo has NO `.github/workflows/` at all — no
  publish/release workflow and no CI workflow. Did NOT
  invent a publish workflow: there is nothing to publish
  yet, and a release workflow with no release to cut would
  be scaffolding, not a mirror.
- The `update-readme` job is therefore
  **pending-until-first-release**, documented here so the
  first release workflow lands with it. Android shape,
  translated to macOS (same markers, same badge, same
  repo-relative paths):
  - job `update-readme`, `needs: [build, release]`,
    `permissions: contents: write`
  - rewrite the lines between `LATEST-RELEASE:START` and
    `LATEST-RELEASE:END` to the just-published tag, in
    Android's form:
    `**Current release: [vX.Y.Z](https://github.com/Kaleaon/linkpoint-mac/releases/tag/vX.Y.Z)** ·
    [Download the latest release](https://github.com/Kaleaon/linkpoint-mac/releases/latest) ·
    [All releases](https://github.com/Kaleaon/linkpoint-mac/releases)`
  - commit as github-actions[bot] with `[skip ci]`,
    retry 3x on fresh main
  - README-only pushes paths-ignored by the publish
    workflow, so the job cannot loop

## Verification (actually run)

- Badge / marker / placeholder lines grep-pinned in
  `README.md` (see below).
- `git status`: only `README.md` modified and this file
  added — no Swift file, no pbxproj, no workflow file.
- No YAML edited (no workflows exist) — nothing to parse.
- No Xcode compile here — Apple proof pending.
- No live-socket tests; no localhost server opened
  (port 18777 not needed).
- Disk 58 GB free (above the 55 GB floor); no downloads.
- Apple loop session 672 in flight — the shared Apple
  `STATE.md` was NOT touched this cycle (append race with
  the loop session and the parallel iOS leg); this file is
  the cycle's record.
- Stranded record `c40ef47` stays HELD — not pushed,
  not re-asked.

## Push shas (verified by API readback)

- Code: local `e487aecff0f19d042e0d4701a0250fc41ca7a30e` →
  remote `f93af09ec090a0ea52b73839c980885059fbe34e`, parent
  exactly `df99b4e52056c14814e93056a6445cc944dab228`, tree
  `515021ed5228eb8e01ebc6033256e410b8d9cf86` == local
  (2 files; remote head re-verified after the ref PATCH).
- Record fill: local `a3a7ecdebd3b8d2e593fbde62257d05953a82c87` →
  remote `ef016949f4450f43a88a484ee3613bbd3cf5b57e`
  (this file).

## Open (carried)

- O182-1 first release workflow + `update-readme` job land
  with the first macOS release (pending-until-first-release,
  pattern above).
- O182-2 prior open items carried from cycle 181 (first
  Xcode build, world-view wiring, session adapter,
  `vectors.py` section, live night-sky check, PhotoTools
  placement; base follow-ups F181-B1..B6).
