# PROTOTYPE: Target Point audit (issue #8)

Throwaway. Answers one question: **how often is a bundled Target Point somewhere you can't stand?**

OpenMap's `Explore.lua` defines `x, y` as "the middle of the ground that explores it" and `outline`
as "that ground's edges". So the dataset carries its own correctness check: a Target Point outside
its own outline is, by the dataset's definition, not on the exploring ground. This decodes all 548
outlines and tests it.

```sh
lua5.5 tools/prototype-target-point-audit/dump.lua > pieces.json
python3 tools/prototype-target-point-audit/audit.py pieces.json
```

`pieces.json` is committed so the audit reruns without the Lua step.

## Result

0 / 548 outside. 0 / 548 at the piece-rect centre (the undisclosed `indoor` fallback). 0 / 548 bare
rectangular outlines. Median clearance to the nearest edge is 0.036 of zone width (~70-160 yd).
One piece under ~15 yd (Far Watch Post); one piece with no outline at all (Undercity, `indoor`).
Of 37 multi-loop pieces, 0 are holes and 3 put the point on the smaller blob (27-44% of the ground).

Residual failure modes are the ones 2D outlines cannot see: Z-axis reachability, water, and the
single indoor piece. There is no ground-height API, so only walking tests those — see the issue for
why walking was judged not to be a decision input.
