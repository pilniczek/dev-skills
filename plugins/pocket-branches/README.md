# pocket-branches

A Claude Code plugin that keeps feature branches pocket-sized, so a reviewer can read them in one sitting. It counts the commits since the branch left its base, nudges you as the count grows, stops a push or PR once the branch is over budget, and proposes how to fold or split the work.

Review time grows faster than commit count: past a handful of commits, reviewers skim. Three commits or fewer is the target, six is the limit.

## What you see

| Commits since base | Result |
| ------------------ | ------ |
| 1-3 | Silent. |
| 4-6 | Warning banner at the end of each turn. |
| 7+ | Over-budget banner at the end of each turn. `git push` and `gh pr create` are denied with the same banner until the branch is back within 6 or you override. |

Banners start on their own line in a frame sized to the longest line:

```text
╔─ pocket-branches: WARNING ───────────╗
│ 5/6 commits on feature/report-export │
│ Time to finalize, review and ship.   │
╚──────────────────────────────────────╝

╔─ pocket-branches: OVER BUDGET ───────────────╗
│ 8 commits on feature/report-export (limit 6) │
│ Fold or split before shipping.               │
│ Type "ship anyway" to override.              │
│ Run /pocket-branches:split to fold or split. │
╚──────────────────────────────────────────────╝
```

Banners never take the turn away: Claude finishes what it was doing, including a question waiting for your answer. Committing is never blocked. The default branch, a detached HEAD and folders outside a git repo are silent.

```mermaid
flowchart LR
    S["Stop hook"] --> C{"count"}
    C -->|"1-3"| Q["silent"]
    C -->|"4-6"| W["warning banner"]
    C -->|"7+"| P["over-budget banner"]
    G["PreToolUse hook:<br/>git push, gh pr create"] --> C2{"7+ and<br/>no override?"}
    C2 -->|"yes"| D["deny"]
    C2 -->|"no"| A["allow"]
    U["UserPromptSubmit hook:<br/>'ship anyway'"] --> O["override for this HEAD"]
```

## Install

This is a plugin only. The hooks are the product, and installing the skill folders alone (for example with skills.sh) would skip them and leave a silently half-working tool.

Requirements: `bash` 3.2+, plus Git 2.47+ for base detection. On older Git a branch with `branch.<name>.base` set works as usual; any other branch shows one line naming the requirement and never blocks.

Interactive:

```text
/plugin marketplace add pilniczek/dev-skills
/plugin install pocket-branches@dev-skills
```

CLI, user scope (every project on this machine):

```bash
claude plugin marketplace add pilniczek/dev-skills
claude plugin install pocket-branches@dev-skills
```

CLI, project scope (the whole team, recorded in the committed `.claude/settings.json`; each collaborator runs the same command once per clone):

```bash
claude plugin install pocket-branches@dev-skills --scope project
```

Settings-only team rollout, in the committed `.claude/settings.json`:

```json
{
  "extraKnownMarketplaces": {
    "dev-skills": { "source": { "source": "github", "repo": "pilniczek/dev-skills" } }
  },
  "enabledPlugins": { "pocket-branches@dev-skills": true }
}
```

Update:

```bash
claude plugin update pocket-branches@dev-skills
```

## Fold or split

Two commands. Each proposes exact commands and waits for your approval before it changes history. None of them pushes.

| Command | Does |
| ------- | ---- |
| `/pocket-branches:split` | Folds similar commits first, then [splits](skills/split/SKILL.md#split) the folded commits into independent or stacked local branches; the original stays untouched. With one goal it folds instead. Start here when a banner or the push gate fires. |
| `/pocket-branches:fold` | [Folds](skills/fold/SKILL.md#fold) fixups and similar commits within the current branch down to at most 3, keeping distinct reviewable steps. |

The bare `/fold` and `/split` also work unless another command uses the name. Claude also picks them up from phrases such as "too many commits", "squash before review" or "split this branch".

Both share one set of steps: [read the branch](references/read-and-group.md#read-the-branch), [group the commits](references/read-and-group.md#group-the-commits), [replay](references/read-and-group.md#replay-commands), [propose](references/read-and-group.md#propose) and run [the approved plan](references/read-and-group.md#run-the-approved-plan), which [checks](references/read-and-group.md#check-commits) that every new commit type-checks and passes the unit tests. The only difference is whether the current branch moves or new branches are created. A branch moves or is created only after every commit on it passes the check.

### Fixups first

Commit `fixup!`, `amend!` and `squash!` commits as you work (`git commit --fixup <sha>`), then run either command instead of `git rebase -i --autosquash`. The proposal folds each into the commit it names, and the branch moves only after every rebuilt commit passes the [check](references/read-and-group.md#check-commits).

## Overriding the gate

Type `ship anyway` in a prompt. The override is tied to the current HEAD: a new commit re-arms the gate.

## Choosing the base

The base is the nearest branch or remote ref the current branch grew out of. When Git cannot tell (an orphan branch, or several candidates), the plugin says `base unknown` and never guesses. Pin it:

```bash
git config branch.<branch>.base <parent>
```

To exempt a long-lived branch such as `develop` or `release/*`, set its base to itself. Every hook and `count` then stay silent for it:

```bash
git config branch.<branch>.base <branch>
```

## Known limits

- A commit message with `git push` followed by another word after `;`, `&&`, `|` or a line break (`-m "a; git push origin"`) is read as a push and gated when over budget. Type `ship anyway`.
- `git -C <path> push` and `cd <dir> && git push` are counted against the repo Claude runs in, not the target repo.
- A push through a shell alias, function or script is not gated.
- If the plugin's own script breaks (a bad edit, conflict markers), nothing is blocked or gated: the end of each turn shows "pocket-branches: script failed, banners and push gate are off" until it is fixed.
- A wrapper option that takes a value, such as `env -u VAR git push`, ends the wrapper scan early, so that push is not gated.
- `ship anyway` matches anywhere in your message, including a negation or a pasted banner.
- After a split, `count` may name the original branch as the base of an independent part until that branch is gone. Set `branch.<name>.base` to pin it.

## Contributing

See [CONTRIBUTING.md](https://github.com/pilniczek/dev-skills/blob/master/CONTRIBUTING.md) for local setup and the pre-release security scan workflow.
