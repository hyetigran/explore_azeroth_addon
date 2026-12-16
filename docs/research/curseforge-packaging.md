# Packaging and releasing a Forever addon to CurseForge

Research for [issue #6](https://github.com/hyetigran/explore_azeroth_addon/issues/6). Researched
2026-12-16.

## Question

Decision 9 commits Explore Azeroth to a public, MIT-licensed CurseForge release. What does that
concretely require? Specifically: the TOC file for Interface 16001 and whether a Forever-only addon
needs the `Camelot` suffix; the live AddOns directory on macOS and Windows; how CurseForge's Forever
flavor is selected at upload and its exact game-version value; whether `BigWigsMods/packager`
supports Forever and what `.pkgmeta` needs; what MIT licensing needs in the TOC and the CurseForge
project; and whether release automation could run from this repo's existing `.github/workflows`.

## Answer

**Confidence: high** on the TOC, the packager, the CurseForge flavor value and the MIT metadata —
all read from primary sources (Blizzard's documented TOC format on warcraft.wiki.gg, the packager's
own `release.sh`, CurseForge's own author docs, and live Forever addon repos and project pages).
**Medium** on the AddOns directory name, which is corroborated but not from a Blizzard-authored
page. See [Unverified](#what-is-unverified).

### 1. The TOC file — plain `.toc`, no suffix

A Forever-**only** addon ships a single `ExploreAzeroth.toc` with `## Interface: 16001`. **No
`_Camelot` or `_Forever` suffix.**

The suffix convention exists only so a multi-flavor addon can ship divergent TOCs in one package.
The client searches game-type-suffixed TOCs first and falls back to the unsuffixed
`AddOnName.toc`; the wiki's own guidance is that comma-separated interface versions and inline
load directives "should be preferred over the use of game type specific TOC files where possible"
([TOC format](https://warcraft.wiki.gg/wiki/TOC_format)). With one flavor there is nothing to
diverge, so the plain file is both sufficient and preferred.

Confirmed by live Forever-only addons that ship plain TOCs:

- [`Polestar/Polestar.toc`](https://raw.githubusercontent.com/Polestar-Guides/polestar/main/addon/Polestar/Polestar.toc)
  — `## Interface: 16001`, no suffixed variant.
- [`SkillUpForever.toc`](https://raw.githubusercontent.com/cjber/skillup-forever/main/SkillUpForever.toc)
  — `## Interface: 16001`, plain filename, and the repo contains no suffixed TOC at all
  (verified against its file tree).

Multi-flavor addons do use the suffix — e.g. [`Questie_Forever.toc`](https://raw.githubusercontent.com/Questie/Questie/master/Questie_Forever.toc)
and `TipTac_Forever.toc` — but that is the case that does not apply here.

**If a suffix ever becomes necessary, use `_Camelot`, not `_Forever`.** Both suffixes are valid to
the *game client* (the wiki records Patch 1.60.1, 2026-11-04, as adding "the Camelot game type,
Game variable value and TOC suffix, with Forever game type and TOC suffix alias"), but the
BigWigs packager only scans for `_Camelot` / `-Camelot` — its TOC discovery globs
(`release.sh` lines 1424, 1434, 1444) list `…,-Camelot,_Camelot}.toc` and no `_Forever` variant,
and its generated split TOCs are named `_Camelot.toc` (line 2014). A `_Forever.toc` would load in
game but be invisible to the packager.

Facts about the flavor, from [TOC format](https://warcraft.wiki.gg/wiki/TOC_format):

| Fact | Value |
| --- | --- |
| Game type values | `forever` and `camelot` (aliases) |
| Family | `mainline` (with `standard`, `plunderstorm`, `wowhack`) |
| Interface version | `16001` (Forever); `16002` is Forever "Standard Test" |
| Patch / date | 1.60.1, 2026-11-04 — "Includes all Modern changes up to 12.1.5" |
| `Game` variable | expands to `Camelot`, footnoted as possibly changing to `Forever` later |

Interface `16001` is also what the packager maps to Forever: `16???) game_type="forever"`
(`release.sh` lines 212 and 228). So `16001` is not a beta-only value — it is the live 1.60.1
value, matching the client version number and matching what live addons on CurseForge declare.

#### Fields

Everything below is a documented directive on
[TOC format](https://warcraft.wiki.gg/wiki/TOC_format) unless marked. `X-*` is the documented
generic custom-field convention; `X-License`, `X-Curse-Project-ID` and `X-Website` are instances of
it that the ecosystem (not Blizzard) assigns meaning to.

Required for a working, shippable addon:

- `## Interface: 16001`
- `## Title:` — name in the AddOn List
- `## Notes:` — tooltip
- `## Version:` — use `@project-version@`; the packager substitutes the tag
  (`release.sh` line 1549)
- `## Author:`
- `## SavedVariables:` / `## SavedVariablesPerCharacter:` — as the addon needs

Strongly recommended:

- `## Category:` — collapsible header in the AddOn List; use the standard translated names
- `## IconTexture:` — AddOn List icon
- `## X-License: MIT` — read by nothing in the client, but it is the ecosystem convention and the
  packager-era norm (`X-License: GPL-3.0-only` in Polestar, `GPL-3.0-or-later` in SkillUpForever)
- `## X-Curse-Project-ID:` — **required for packager uploads.** The packager reads the CurseForge
  slug from this line (`release.sh` line 1351); without it (or `-p <id>`) the CurseForge upload is
  skipped silently.
- `## X-Website:` — repo URL

Optional and relevant: `## AddonCompartmentFunc:` (Midnight/Forever addon compartment),
`## OptionalDeps:`, `## LoadSavedVariablesFirst: 1`.

Not needed for a single-flavor addon: `## AllowLoadGameType` / `## ExcludeLoadGameType`. They
restrict loading by game type, which matters when one package is installed under several clients.
A Forever-only package installed only under the Forever client has nothing to exclude. (Note the
wiki's warning: an unrecognized type in `AllowLoadGameType` still satisfies the condition, so it
must be paired with `ExcludeLoadGameType` to be meaningful — a reason not to add it casually.)

### 2. The AddOns directory

**macOS (the user's platform):**

```
/Applications/World of Warcraft/_forever_/Interface/AddOns/ExploreAzeroth/
```

**Windows:**

```
C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\ExploreAzeroth\
```

The TOC filename must match the folder name — `…/AddOns/ExploreAzeroth/ExploreAzeroth.toc`
([TOC format](https://warcraft.wiki.gg/wiki/TOC_format)).

#### The `_forever_` vs `_classic_beta_` conflict — resolved

Both names are real, and they belong to different installs:

- `_classic_beta_` was the **beta** client's directory. Blizzard's forum thread on migrating a beta
  setup gives the beta defaults verbatim: `C:\Program Files (x86)\World of Warcraft\_classic_beta_\`
  and `/Applications/World of Warcraft/_classic_beta_/`
  ([thread](https://us.forums.blizzard.com/en/wow/t/wow-forever-moving-your-beta-setup-to-live-macros-keybinds-ui-chat-and-addon-settings/2386497)).
  That post is by a player, and explicitly flags the live folder names as "Not tested, because live
  is not out yet."
- `_forever_` is the **live** client's directory. The same thread's reply reports successfully
  copying settings into the `_forever_` account folder; a separate thread on addons not loading has
  players pointing CurseForge "to the correct `_forever_` folder" and treating a CurseForge instance
  that still resolves to `classic_beta` as the bug to fix
  ([thread](https://us.forums.blizzard.com/en/wow/t/addons-not-showing-up-in-game/2401511)).

**`_forever_` is the better-evidenced answer for a live install**, because (a) every report of
`_classic_beta_` on live traces to an install or a CurseForge instance carried over from the beta,
and (b) the only reports of addons *working* name `_forever_`. The residual risk is real though:
an in-place beta upgrade can leave the client reading `_classic_beta_`, and the CurseForge app's
instance path can point at the wrong one.

**Practical instruction, which sidesteps the conflict entirely:** in the Battle.net app, select WoW
Forever, click the cog beside Play and choose *Show in Finder* (macOS) / *Show in Explorer*
(Windows). Whatever directory opens is the one the client reads; `Interface/AddOns` goes inside it.
Create `Interface` and `AddOns` if absent. This is the recommendation to put in the README rather
than a hardcoded path.

Common pitfall worth documenting for users: a doubled folder (`AddOns/ExploreAzeroth/ExploreAzeroth/`)
will not load, and a fresh addon needs a full client restart, not `/reload`.

### 3. CurseForge: selecting the Forever flavor

CurseForge has no separate "Forever" game — all WoW flavors sit under one game and are distinguished
by the game version tagged on each **file**.

- At project creation you supply: **Name**, **Summary**, **Description**, **Project License**
  (a dropdown of "most of the common licenses in use in modding games", with a Custom License option
  at the bottom), **Class**, **Main category**, up to 4 **Additional categories**, and a
  **Logo Image**. Game version is *not* a creation field
  ([Creating and Submitting a Project](https://support.curseforge.com/en/support/solutions/articles/9000197241-creating-and-submitting-a-project)).
- At file upload you supply: the **.zip** (not a renamed .rar), optional **Display Name**,
  **Release Options**, **Release Type**, **Changelog**, **Supported Version** ("Pick which versions
  of the game your project is compatible with"), and **Related Projects** (same source).
- **Release Type must be `Release` for at least one file** — "Projects must have at least one
  'Release' file before they sync to the CurseForge App" (same source). A Beta file reaches only
  opt-in users.
- Every file is moderated: it shows "Under Review" after upload.

**The exact game-version value: flavor `Forever`, version `1.60.1`.** Verified on a live
Forever-only project page — [curseforge.com/wow/addons/polestar](https://www.curseforge.com/wow/addons/polestar)
lists Flavors "Forever" and Game Versions "1.60.1". Its own release documentation states the
project-level value as "Forever, 1.60.1" and the per-file value as "Forever 1.60.1"
([Polestar release docs](https://polestar.guide/docs/contributors/releasing/curseforge)) — a real
project's own runbook, so strong corroboration but not CurseForge-authored.

**Internal id: `gameVersionTypeID` 88568.** From the packager's CurseForge upload function:
`forever) game_id=88568 ;;` (`release.sh` line 2909, alongside `classic) 67408`, `mists) 79434`,
`*) 517` for retail). You never type this by hand — the packager resolves `## Interface: 16001` to
version `1.60.1` under type 88568 by querying `$project_site/api/game/wow/versions`.

### 4. The BigWigs packager — yes, it supports Forever

[`BigWigsMods/packager`](https://github.com/BigWigsMods/packager) supports Forever natively, as of
the `v2.6.0` release (2026-09-18, from "Add WoW Forever support" (#202), 2026-09-17). Current
latest is **`v2.7.0`** (2026-11-05), which is where the `v2` moving tag currently points. Verified
in `release.sh` on master:

- `declare -A game_flavor=( … ["forever"]="forever" ["camelot"]="forever" )` (line 80)
- interface → flavor: `16???) game_type="forever"` (lines 212, 228)
- CLI: `-g forever` and `-g camelot` both accepted (lines 308, 310)
- CurseForge: `forever) game_id=88568` (line 2909)
- WoWInterface: `forever) wowi_type="Forever"` (line 3028, added 2026-11-29 by #206)

Note the packager README on master still documents only the older build keywords and does not
mention Forever or Camelot — the support is in the code, not yet in the docs. Trust `release.sh`.

**Current GitHub Action:** `BigWigsMods/packager@v2` per the README. Real Forever addons pin by SHA:
`uses: BigWigsMods/packager@01e8631a69c69d7654c788d152630d5fed9e3812 # v2.7.0`
([skillup-forever release.yml](https://raw.githubusercontent.com/cjber/skillup-forever/main/.github/workflows/release.yml)).
Pinning by SHA with a version comment is the better practice and is what a live Forever release
workflow does today.

**Tokens** (`release.sh` lines 506–512): `CF_API_TOKEN` for CurseForge and `GH_API_TOKEN` /
`GITHUB_API_TOKEN` for GitHub. `CF_API_KEY` and `GITHUB_OAUTH` still work but are marked
`# deprecated` in the source — use the current names even though real workflows in the wild still
pass the old ones.

**`.pkgmeta` needs** — for a single-folder, Forever-only, no-embedded-libs addon, very little. The
only directive that is effectively mandatory is `package-as` (if the repo root is not the addon
folder, or the folder name differs from the repo name) plus `ignore` to keep dev files out of the
zip. Notably **nothing flavor-specific belongs in `.pkgmeta`**: the flavor comes from
`## Interface:` in the TOC, and the README confirms "you only need to run a build once and the file
will be tagged with the appropriate versions when uploaded". `enable-toc-creation` is for
multi-flavor splitting and should stay off.

Directives available (packager README): `externals`, `ignore`, `plain-copy`, `license-output`,
`changelog-title`, `manual-changelog`, `move-folders`, `package-as`, `enable-nolib-creation`,
`enable-toc-creation`, `tools-used`, `required-dependencies`, `optional-dependencies`,
`embedded-libraries`, and the `wowi-*` options.

Caution on `license-output`: it copies an existing license file into the zip, but when the file is
absent it tries to fetch the license text from `https://www.wowace.com/project/$slug/license`
(`release.sh` line 2727) — a legacy endpoint. **Commit a real `LICENSE` file at the repo root**, and
then `license-output: LICENSE` simply copies it.

### 5. MIT licensing metadata

Three places, all of which must agree:

1. **`LICENSE` at the repo root** — the canonical, unmodified MIT text with a real copyright line
   (`Copyright (c) 2026 <name>`). GitHub detects MIT from this file; nothing else makes the repo
   MIT.
2. **`## X-License: MIT` in the TOC** — the ecosystem convention (an instance of the documented
   `X-*` custom-field mechanism). It is metadata only; the client does nothing with it.
3. **The CurseForge project's License field** — set in the authors console at project creation (or
   later in project settings) from the license dropdown; CurseForge documents it as a dropdown of
   common modding licenses with a Custom License option
   ([Creating and Submitting a Project](https://support.curseforge.com/en/support/solutions/articles/9000197241-creating-and-submitting-a-project)).
   That an SPDX-style open license shows in the project details box is confirmed by live WoW
   projects (Polestar's page reads "GNU General Public License version 3 (GPLv3)").

Plus `license-output: LICENSE` in `.pkgmeta` so the shipped zip contains the license too.

If any art or media ever gets a different license, say so in the LICENSE file and the CurseForge
description — the CurseForge field accepts only one value.

### 6. Could release run from this repo's existing `.github/workflows`?

**No — honestly, they are unrelated, and nothing in them should be reused as a base.** The repo has
four workflows: `agent-explore.yml`, `agent-implement.yml`, `agent-implement-spec.yml`,
`agent-review.yml`. All four are label-triggered agent-factory workflows that run Claude over GitHub
issues; none has a `push: tags:` trigger, none builds an artifact, none touches a zip, and the repo
has no release workflow at all. Their secrets are `CLAUDE_CODE_OAUTH_TOKEN` and `FACTORY_PAT`, which
are for issue and PR writing, not for publishing.

A release needs a new, separate `.github/workflows/release.yml` triggered on `push: tags: ["v*"]`.
The only things worth carrying over from the existing workflows are conventions, not code:

- the house style of a long explanatory header comment above each workflow,
- the split between a job that does work and a job that holds the write token,
- minimal `permissions:` declared per job.

`FACTORY_PAT` should **not** be given to the release job; the packager needs
`contents: write` from the built-in `GITHUB_TOKEN` to create the GitHub release, plus a new
`CF_API_TOKEN` repository secret.

## Release checklist

One-time setup:

1. Add `LICENSE` (canonical MIT text, real copyright line) at the repo root.
2. Create the CurseForge project in the authors console: game World of Warcraft, Name, Summary,
   Description, **Project License → MIT**, Class/Main category (Achievements or the closest WoW
   category) plus up to 4 additional categories, 400x400 logo. Set Source URL and Issues URL to the
   GitHub repo.
3. Copy the project id from the project's "About Project" box into the TOC as
   `## X-Curse-Project-ID: <id>`.
4. Create an **author API token** (CurseForge Author Settings → API Tokens — *not* a CurseForge for
   Studios / Core API key) and store it as the repository secret `CF_API_TOKEN`.
5. Add `.pkgmeta` (sample below) and `.github/workflows/release.yml` using
   `BigWigsMods/packager`, pinned by SHA with a `# v2.7.0` comment.

Per release:

6. Update `CHANGELOG.md`; leave `## Version: @project-version@` in the TOC — the packager fills it
   from the tag.
7. Tag `vX.Y.Z` on a green `main` commit and push the tag.
8. The workflow runs the packager, which builds `ExploreAzeroth-vX.Y.Z.zip` with the addon folder at
   the zip root, creates the GitHub release, and uploads to CurseForge with the version resolved
   from `## Interface: 16001` → Forever 1.60.1 (type 88568).
9. On CurseForge, confirm the file's Release Type is **Release** (not Beta/Alpha) — the project does
   not sync to the CurseForge app until at least one Release file exists — and wait out moderation
   ("Under Review").
10. Verify the published file lists flavor **Forever**, game version **1.60.1**, and license **MIT**.

Manual fallback, if automation is deferred: run the packager locally (`release.sh -d` to build only),
then upload the zip by hand and tick Supported Version → Forever 1.60.1.

## Sample `ExploreAzeroth.toc`

```
## Interface: 16001
## Title: Explore Azeroth
## Notes: Tracks the exploration achievements: what is left, and where to walk for it.
## Author: hyetigran
## Version: @project-version@
## Category: Achievements
## IconTexture: Interface\AddOns\ExploreAzeroth\Media\Icon
## X-License: MIT
## X-Website: https://github.com/hyetigran/explore_azeroth_addon
## X-Curse-Project-ID: 0000000
## SavedVariables: ExploreAzerothDB
## SavedVariablesPerCharacter: ExploreAzerothCharDB

Core\Init.lua
```

No `_Camelot` suffix, no `AllowLoadGameType` — single flavor.

## Sample `.pkgmeta`

```yaml
package-as: ExploreAzeroth

license-output: LICENSE

manual-changelog:
  filename: .release-notes.md
  markup-type: markdown

ignore:
  - .claude
  - .github
  - AGENTS.md
  - GLOSSARY.md
  - docs
  - tests
  - tools
```

Nothing names Forever: the flavor is derived from `## Interface: 16001`. `enable-toc-creation` stays
off (multi-flavor only), and `enable-nolib-creation` stays off (no embedded libraries).

## What is unverified

- **The live AddOns folder name.** `_forever_` rests on player reports in Blizzard's own forums plus
  secondary guide sites, not on a Blizzard-authored support article. No Blizzard page naming the live
  directory was found. Medium confidence; mitigate by telling users to use Battle.net's
  *Show in Finder* rather than a hardcoded path.
- **Whether CurseForge's license dropdown lists "MIT License" verbatim.** CurseForge's own article
  describes the dropdown but does not enumerate options, and no live WoW project page with an MIT
  project license was inspected. MIT is a standard modding license and third-party reports describe
  switching a project's field to MIT, but the exact label is unconfirmed. Worst case, the Custom
  License option exists.
- **The CurseForge `1.60.1` version string as CurseForge's API returns it.** It was read from a live
  project page and a project runbook; `/api/game/versions` requires an author token, so it was not
  queried directly. The packager resolves it automatically anyway, so the value never needs typing.
- **Whether the live CurseForge upload for Forever currently works end to end.** Not testable without
  a project and token.
- **`X-License` is not a Blizzard-documented directive.** It is an instance of the documented generic
  `X-*` convention; no client behavior depends on it.
- **`CF_API_KEY` vs `CF_API_TOKEN` in practice.** The source marks `CF_API_KEY` deprecated but still
  reads it; a live Forever workflow still passes `CF_API_KEY`. Either works today; `CF_API_TOKEN` is
  the forward-looking name.

## Sources

Primary:

- [TOC format — Warcraft Wiki](https://warcraft.wiki.gg/wiki/TOC_format) — directives, game types,
  suffix fallback rules, Forever/Camelot 16001 / 1.60.1 / 2026-11-04
- [`BigWigsMods/packager` `release.sh`](https://raw.githubusercontent.com/BigWigsMods/packager/master/release.sh)
  — flavor table (line 80), `16???` mapping (212, 228), `-g forever|camelot` (308, 310),
  `X-Curse-Project-ID` slug read (1351), `_Camelot` TOC globs (1424, 1434, 1444), generated
  `_Camelot.toc` (2014), CurseForge `game_id=88568` (2909), WoWInterface `Forever` (3028), token env
  vars (506–512), `license-output` fetch (2727)
- [`BigWigsMods/packager` README](https://raw.githubusercontent.com/BigWigsMods/packager/master/README.md)
  — `.pkgmeta` directives, `@v2` action, auto version tagging
- [`BigWigsMods/packager` releases and commits](https://github.com/BigWigsMods/packager/releases) —
  v2.6.0 (2026-09-18), v2.7.0 (2026-11-05), "Add WoW Forever support" (#202, 2026-09-17), "Support
  Forever uploads to WoWInterface" (#206, 2026-11-29)
- [CurseForge — Creating and Submitting a Project](https://support.curseforge.com/en/support/solutions/articles/9000197241-creating-and-submitting-a-project)
  — project fields, license dropdown, upload fields, Release-type requirement, moderation
- [curseforge.com/wow/addons/polestar](https://www.curseforge.com/wow/addons/polestar) — live project
  showing Flavors "Forever", Game Versions "1.60.1", a GPLv3 license field
- Real Forever addon repos: [`Polestar.toc`](https://raw.githubusercontent.com/Polestar-Guides/polestar/main/addon/Polestar/Polestar.toc),
  [`SkillUpForever.toc`](https://raw.githubusercontent.com/cjber/skillup-forever/main/SkillUpForever.toc),
  [`skillup-forever/.pkgmeta`](https://raw.githubusercontent.com/cjber/skillup-forever/main/.pkgmeta),
  [`skillup-forever/.github/workflows/release.yml`](https://raw.githubusercontent.com/cjber/skillup-forever/main/.github/workflows/release.yml),
  [`Questie_Forever.toc`](https://raw.githubusercontent.com/Questie/Questie/master/Questie_Forever.toc)
- Blizzard forums (player posts, not blue):
  [moving a beta setup to live](https://us.forums.blizzard.com/en/wow/t/wow-forever-moving-your-beta-setup-to-live-macros-keybinds-ui-chat-and-addon-settings/2386497),
  [addons not showing up in game](https://us.forums.blizzard.com/en/wow/t/addons-not-showing-up-in-game/2401511)
- This repo's `.github/workflows/` (inspected directly)

Secondary, used only for corroboration:

- [Polestar's own CurseForge release runbook](https://polestar.guide/docs/contributors/releasing/curseforge)
  — a real project's documentation of its own listing; corroborates "Forever, 1.60.1"

**Weak evidence, labeled as such:** SEO guide sites (gamgem.com, forevermastery.com,
wowforeverguides.com, theforeverguides.com, mmonster.co, and similar) returned the `_forever_` path
and assorted TOC claims. None is cited as the basis for any conclusion above; everything they
asserted that is stated here was re-confirmed against a primary source, and where it could not be
(the AddOns folder name) that is called out as medium confidence.
