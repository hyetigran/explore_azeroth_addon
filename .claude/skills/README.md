# Skills

The agent skills from the Software Factories (c5) cohort repo, copied unchanged from `c5/.claude/skills/`. They include the Crash Course skills too, like `/teach`, `/to-spec` and `/implement-spec`.

To use them in a new project, run this from the project root:

```bash
mkdir -p .claude/skills && cp -R ~/Desktop/tigran/ai_prompts/software-factories/skills/<name> .claude/skills/
```

Copy every skill with `cp -R ~/Desktop/tigran/ai_prompts/software-factories/skills/*/ .claude/skills/`. Run `/setup-matt-pocock-skills` once first: the engineering skills need to know where your issues live.

`database-migrations`, `knock-workflows` and `mutation-testing` are tied to the c5 example app's stack, so adapt them before you use them. Each `agents/openai.yaml` is the same skill set up for Codex.

| Skill | What it does |
|---|---|
| [ask-matt](ask-matt/SKILL.md) | Ask which skill or flow fits your situation. A router over the skills in this repo. |
| [code-review](code-review/SKILL.md) | Review the changes since a fixed point (commit, branch, tag, or merge-base) along two axes: Standards (does the code follow this repo's documented coding standards?) and Spec (does the code match what the originating issue/spec asked for?). Runs both reviews in parallel sub-agents and reports them side by side. Use when the user wants to review a branch, a PR, work-in-progress changes, or asks to "review since X". |
| [codebase-design](codebase-design/SKILL.md) | Shared vocabulary for designing deep modules. Use when the user wants to design or improve a module's interface, find deepening opportunities, decide where a seam goes, make code more testable or AI-navigable, or when another skill needs the deep-module vocabulary. |
| [database-migrations](database-migrations/SKILL.md) | Database schema changes — generate the migration, update the seed, reseed. Use when editing `app/db/schema.ts`, when adding or altering a table, column, or enum, or when `npm run db:seed` fails to start. |
| [diagnosing-bugs](diagnosing-bugs/SKILL.md) | Diagnosis loop for hard bugs and performance regressions. Use when the user says "diagnose"/"debug this", or reports something broken/throwing/failing/slow. |
| [domain-modeling](domain-modeling/SKILL.md) | Build and sharpen a project's domain model. Use when discussing codebase terminology, writing or editing a GLOSSARY.md, or recording or editing an ADR. |
| [grill-me](grill-me/SKILL.md) | A relentless interview to sharpen a plan or design. |
| [grill-with-docs](grill-with-docs/SKILL.md) | A relentless interview to sharpen a plan or design, which also creates docs (ADR's and glossary) as we go. |
| [grilling](grilling/SKILL.md) | Grill the user relentlessly about a plan, decision, or idea. Use when the user wants to stress-test their thinking, or uses any 'grill' trigger phrases. |
| [handoff](handoff/SKILL.md) | Compact the current conversation into a handoff document for another agent to pick up. |
| [implement](implement/SKILL.md) | Implement a piece of work based on a spec or set of tickets. |
| [implement-spec](implement-spec/SKILL.md) | Implement the result of /to-spec and /to-tickets in code. |
| [improve-codebase-architecture](improve-codebase-architecture/SKILL.md) | Scan a codebase for deepening opportunities, present them as a visual HTML report, then grill through whichever one you pick. |
| [knock-workflows](knock-workflows/SKILL.md) | Create or change Knock workflows from code. Use when adding a Notification kind, changing a workflow's template or category, or when a trigger returns 404 because the workflow is missing. |
| [mutation-testing](mutation-testing/SKILL.md) | Reading a Stryker mutation report from JSON — list the surviving mutants and locate each one in the source. Use after `npm run test:mutation`, or when asked which mutants survived. |
| [pr](pr/SKILL.md) | Use when writing a PR body. |
| [prototype](prototype/SKILL.md) | Build a throwaway prototype to answer a design question. Use when the user wants to sanity-check whether a state model or logic feels right, or explore what a UI should look like. |
| [research](research/SKILL.md) | Investigate a question against high-trust primary sources and capture the findings as a Markdown file in the repo. Use when the user wants a topic researched, docs or API facts gathered, or reading legwork delegated to a background agent. |
| [retro](retro/SKILL.md) | Conduct a retrospective on a coding session. |
| [setup-matt-pocock-skills](setup-matt-pocock-skills/SKILL.md) | Configure this repo's issue tracker for the engineering skills — record where issues live. Run once before first use of the other engineering skills. |
| [setup-ts-deep-modules](setup-ts-deep-modules/SKILL.md) | Wire dependency-cruiser into a TypeScript repo so each package is a deep module, with implementation hidden in subfolders and reachable only through its entry-point files. User-invoked. |
| [tdd](tdd/SKILL.md) | Test-driven development. Use when the user wants to build features or fix bugs test-first, mentions "red-green-refactor", or wants integration tests. |
| [teach](teach/SKILL.md) | Teach the user a new skill or concept, within this workspace. |
| [to-spec](to-spec/SKILL.md) | Turn the current conversation into a spec and publish it to the project issue tracker: no interview, just synthesis of what you've already discussed. |
| [to-tickets](to-tickets/SKILL.md) | Break a plan, spec, or the current conversation into a set of tracer-bullet tickets, each declaring its blocking edges, published to the configured tracker (edges as text in one file per ticket locally, or native blocking links on a real tracker). |
| [wayfinder](wayfinder/SKILL.md) | Plan a huge chunk of work (more than one agent session can hold) as a shared map of decision tickets on your issue tracker, and resolve them one at a time until the way to the destination is clear. |
| [wizard](wizard/SKILL.md) | Generate an interactive bash wizard that walks a human through steps only they can perform. Use when provisioning infrastructure, setting up credentials or CI secrets, walking an unfamiliar third-party dashboard, or running a one-off migration or cutover. Don't invoke this for steps the agent can perform itself. |
| [writing-for-agents](writing-for-agents/SKILL.md) | Writing documents for agents. Use when creating or editing skills, or modifying AGENTS.md or CLAUDE.md. |
