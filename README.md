# dev-skills

A collection of [Claude](https://claude.com/claude-code) skills for developer documentation and workflow tasks. Each skill lives in its own folder under [`skills/`](skills/) and installs on its own. Nothing here is versioned: every push to `master` is the release, so both install routes give you the current state.

## Skills

### [docs-consistency-check](skills/docs-consistency-check/README.md)

Audits the prose layer of a project (READMEs, SKILL.md, CLAUDE.md, AGENTS.md, templates, manifests, changelogs, installers) for cross-file drift and content restated where it should be referenced.

### [merge-reviews](skills/merge-reviews/README.md)

Merges two independent reviews of the same change - or wraps a single one - into one urgency-ordered list of blockers, separating real defects from shape opinions and from deliberate scope.

### [pocket-branches](plugins/pocket-branches/README.md)

Keeps feature branches pocket-sized for fast review: counts commits since the branch left its base, warns at 4-6, gates push and PR at 7+, and proposes folding or splitting the work. Plugin only (needs hooks).

### [subtract-first](skills/subtract-first/README.md)

Forces the subtractive option to be considered before code is added: three searches (reuse, extend, subtract) run at implementation time, before a new file, abstraction or dependency appears.

### [work-report](skills/work-report/README.md)

Writes `WORK-REPORT.md`, a standardized self-report of a session's work that a reviewer or a later session reads instead of re-deriving intent from the diff.

## Install

This repo is a Claude Code plugin marketplace ([`.claude-plugin/marketplace.json`](.claude-plugin/marketplace.json)). Add it once, then install any skill by name:

```text
/plugin marketplace add pilniczek/dev-skills
/plugin install docs-consistency-check@dev-skills
```

Or vendor a single skill into your repo with [skills.sh](https://skills.sh):

```bash
npx skills add https://github.com/pilniczek/dev-skills --skill docs-consistency-check
```

pocket-branches installs as a plugin only: its hooks are skipped by skills.sh, so see its [README](plugins/pocket-branches/README.md#install).

## Contributing and conventions

[AGENTS.md](AGENTS.md) covers the repo layout, the [checklist for adding a skill](AGENTS.md#adding-a-new-skill), the contract pins, and why nothing is versioned. [CONTRIBUTING.md](CONTRIBUTING.md) covers local setup and the pre-release security scan.
