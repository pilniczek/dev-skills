# work-report

A Claude skill that writes `WORK-REPORT.md` at your working tree's root, summarizing what an agent did. A reviewer or a fresh session reads it instead of re-deriving intent from the raw diff.

One report per working tree, overwritten each run, so a job resumed across three days still leaves one current report. Works in a worktree, the main checkout, a plain clone, or a directory outside git.

It records what the diff can't show - intent, reasoning, what was verified, what's left - and references artifacts (PRs, ADRs, file paths) instead of duplicating them. Secrets (API keys, passwords, tokens, credentials, PII) are noted by name and location, never by value.

## Install

As a Claude Code plugin (from the [dev-skills](https://github.com/pilniczek/dev-skills) marketplace):

```text
/plugin marketplace add pilniczek/dev-skills
/plugin install work-report@dev-skills
```

Or vendor it into your repo with skills.sh:

```bash
npx skills add https://github.com/pilniczek/dev-skills --skill work-report
```

[skills.sh/pilniczek/dev-skills](https://skills.sh/pilniczek/dev-skills/work-report)

## The five sections

**Goal**, **Problem → Solution**, **Follow-ups**, **Suggested skills**, and **Abandoned**, each always present (`- none` when empty). What belongs in each: [Step 4 of SKILL.md](SKILL.md#step-4---compose-the-report).

## Where each open item goes

The agent collects open items from what it remembers, the session's record (its own messages, reviews, tracking files, leftovers) and the previous report's follow-ups, plus the problem of any carried Problem → Solution entry whose solution this session reverted or found not working (that solution moves to Abandoned `[tried]`); the full checklist is in [Step 4 of SKILL.md](SKILL.md#step-4---compose-the-report). Each one gets one place in the report, or is dropped:

```mermaid
flowchart TD
    A["Open item"] --> B{"Done?<br/>(forks you own confirmed)"}
    B -->|"yes"| D{"Fully shown<br/>by the diff?"}
    D -->|"yes"| G["dropped,<br/>no trace"]
    D -->|"no"| H["Problem<br/>&darr;<br/>Solution"]
    D -.- N["A choice between approaches,<br/>work outside the repo,<br/>or a check"]
    N -.- H
    B -->|"no"| K{"You, or a rule<br/>you set,<br/>dismissed it?"}
    K -->|"yes"| L["Abandoned<br/>[ignored]"]
    K -->|"no"| T{"Attempt reverted,<br/>denied or<br/>not working?"}
    T -->|"yes"| U["Abandoned<br/>[tried]"]
    T -->|"no"| C{"Rejected<br/>on purpose?"}
    C -->|"yes"| E["Abandoned<br/>[considered]"]
    C -->|"no"| F{"Goal itself changed,<br/>nothing left<br/>on disk?"}
    F -->|"yes"| I["dropped,<br/>no trace"]
    F -->|"no"| Q{"Decision needed<br/>or open question?"}
    Q -->|"yes"| J["Follow-ups<br/>[question]"]
    Q -->|"no"| W["Follow-ups<br/>[action]"]
    classDef dropped fill:#f8d7da,stroke:#c0392b,stroke-width:2px,color:#7b241c
    classDef note fill:#fff8dc,stroke:#999,stroke-dasharray:4 3,color:#333
    class G,I dropped
    class N note
```

Each run, the previous report's Follow-ups re-enter as open items, so whatever is done, rejected or obsolete leaves the report and it stays bounded across resumed sessions.

Only you can mark something `[ignored]`, directly or through a rule you set: a review bar such as "fix blockers only", or a rule in the repo's instruction files. An agent that judges an item not worth doing tags it `[considered]` instead. Later runs never re-raise an `[ignored]` entry until you ask for that work again or change the rule; a new bug sharing its root cause only adds a question asking whether it reopens. See [Step 4 of SKILL.md](SKILL.md#step-4---compose-the-report).

## Auto-activation

Claude raises this skill when you signal work is finished: "done", "ready to commit", "wrapping up", or a handoff to another agent. It never writes silently: a proactive activation offers first and waits for your go-ahead, while typing `/work-report` is itself the go-ahead. See [the gate in SKILL.md](SKILL.md#never-write-without-being-asked).

## Where it lives, and git

`WORK-REPORT.md` is a local artifact kept out of the branch diff. On its first run in a repo the skill offers to add `/WORK-REPORT.md` to `.gitignore`; declining doesn't block the report. To share it on a PR, commit it with `git add -f WORK-REPORT.md`.

## Self-report

The author's account of intent and reasoning, pointing at the changes. Not an audit, and not a substitute for reading the diff when correctness matters.

## Contributing

See [CONTRIBUTING.md](https://github.com/pilniczek/dev-skills/blob/master/CONTRIBUTING.md) for local setup and the pre-release security scan workflow.
