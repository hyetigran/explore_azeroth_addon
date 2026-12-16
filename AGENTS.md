# Explore Azeroth

A World of Warcraft: Forever addon that helps a single player complete the exploration
achievements. See [GLOSSARY.md](./GLOSSARY.md) for the project's vocabulary.

Forever is a game flavor released 2026-11-04. Despite its Classic framing it runs **Mainline UI
architecture at Interface 16001** (client 1.60.1), with most of the modern `C_*` API — so retail
addon code is the reference, not Classic addon code. It has no flying mounts and no level scaling.
Its game type is internally `camelot`, and the achievement window is reskinned as the **Legacy
Challenges** panel, so `AchievementFrame` is not in its retail form even though the achievement data
layer is stock.

Exploration specifics, verified against Blizzard's published `forever` branch: **43 per-Zone explore
achievements under two Continents, 549 type-43 criteria**, every assetID joining to a
`WorldMapOverlay.ID`. New zones carry their own achievements — Riverglades, Mount Hyjal, Shen'dralas
— while Zephras Isle has overlays but no scoring criteria. No criterion is faction-, race- or
level-gated, so 100% is reachable by every character.

## Agent skills

### Issue tracker

Issues and specs are tracked as GitHub issues in `hyetigran/explore_azeroth_addon`, via the `gh`
CLI. See [docs/agents/issue-tracker.md](./docs/agents/issue-tracker.md).
