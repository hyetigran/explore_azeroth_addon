# Explore Azeroth

A World of Warcraft: Forever addon that helps a single player complete the exploration
achievements, by marking which **Area**s remain unexplored and where to stand to reveal them.

## Language

### The world

**Area**:
The smallest named subdivision of a **Zone**, and the unit the exploration achievements score.
Only an **Area** named by an achievement criterion counts; areas that reveal on the map without
scoring are deliberately not tracked.
_Avoid_: subzone, location, region, POI

**Zone**:
A named subdivision of a **Continent**, containing many **Area**s, with its own map.
_Avoid_: region, map

**Continent**:
A top-level landmass with its own world map. Forever has two, plus a small number of
separately-mapped islands.

**Unexplored**:
The state of an **Area** the current character has never entered, which the game renders greyed-out
on the world map. Exploration state is per-character, never account-wide.
_Avoid_: undiscovered, fogged, hidden

### What the addon draws

**Pin**:
A marker the addon draws at an **Unexplored** **Area**'s **Target Point**, on both the world map and
the minimap. Pins are shown by default and the player can toggle them off.
_Avoid_: icon, marker, waypoint, blip

**Target Point**:
The map coordinate a player must reach to reveal one **Unexplored** **Area** — computed from the
area's shape, except where an **Override** replaces it. A **Pin** sits on it.
_Avoid_: waypoint, destination

**Override**:
A hand-authored **Target Point** for a single **Area**, bundled with the addon, used where the
computed point is somewhere a player cannot stand. Overrides are corrections, never coverage:
an **Area** with no override still works.

### Planned

**Explore Mode**:
A timed exploration session the player starts by naming a time budget — "30 minutes" — during
which the addon draws a **Trail** through as many **Unexplored** **Area**s as fit the budget.
Explore Mode *is* the route planner; the two are not separate features.
_Avoid_: route planner, explore session, planning mode

**Trail**:
The dotted line drawn on the minimap during **Explore Mode**, running from the player through each
**Target Point** in visiting order. Minimap only — the world map shows **Pin**s, not a Trail.
_Avoid_: path, route, arrow, line

**Transport Link**:
A non-walking connection between two points in the world: flight path, boat, zeppelin, or the
Deeprun Tram. Forever has no flying mounts, so these and mount speed are the only ways for
**Explore Mode** to beat walking pace.
