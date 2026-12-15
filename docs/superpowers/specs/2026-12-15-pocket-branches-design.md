# pocket-branches - design

Why the plugin is shaped the way it is, and what was tried and dropped. Current contract: [AGENTS.md](../../../plugins/pocket-branches/AGENTS.md). Usage: [README.md](../../../plugins/pocket-branches/README.md).

## Intent

Cut time spent on reviews and fixes. A feature with many commits is slow to review and slow to fix, so the plugin makes the human pause once a feature grows past a small commit budget: finalize, review, ship, or reshape the history first. Existing flows must not break: autonomous agents (superpowers `subagent-driven-development`, `executing-plans`) keep committing freely. The pause lands where a human is already in the loop.

## Goals

- Count commits per feature: 1-3 OK, 4-6 warning, 7+ over budget.
- Show a banner at warning and over budget.
- Gate shipping (`git push`, `gh pr create`) over budget until the user types "ship anyway".
- Propose folding related commits or splitting the work into separate branches, with the exact commands, and run them after approval.

## Non-goals

- Counting on the default branch: no branch, no feature.
- Counting commits made outside Claude. No git `pre-commit` hook.
- Limiting lines or files per commit.
- Reading the session transcript. Git is the only data source.

## Anti-goals

- Blocking a commit. Blocking mid-plan makes an implementer subagent fail and breaks the plan.
- State that drifts from git, such as a commit counter. The count is read fresh every time, so folds and rebases show at once.
- A model-settable override. Only the user's typed words lift the gate.
- Taking the turn from the user. See [Stop hook](#stop-hook-banner-only).

## Constraints

- Plugin hooks also fire inside subagents; input then carries `agent_id`/`agent_type`.
- `permissionDecision: "deny"` from `PreToolUse` blocks in every permission mode, bypass included.
- Skill frontmatter hooks exist only after the skill is invoked, and they remove the `allowed-tools` pre-approval of personal and project skills.
- skills.sh (`npx skills add`) installs skill folders and skips hooks, so it would ship a half-working tool. Hence plugin only, in its own `plugins/pocket-branches/` folder: under the root `skills/` skills.sh would offer it, and the shared `source: "./"` would force hooks inline in the marketplace entry.
- `claude plugin validate` does not prove hooks load, so a local install test runs before pushing.

## Decisions

### When to act

| Approach | Trade-off | Verdict |
| --- | --- | --- |
| Block at commit (`PreToolUse` on `git commit`) at 7+ | Hard stop, but breaks subagent and inline plan execution mid-run | Rejected: breaks flows |
| `PostToolUse` counter, banner after each commit | Noisy mid-run; counter drifts after fold or rebase | Rejected: state drifts |
| Read git at turn end (`Stop`) and at ship (`PreToolUse` on push/PR) | No mid-run interruption; pause lands where the human takes over | **Picked** |

### Override

Considered: a permission prompt (`ask`, behaviour in bypass mode undocumented), an env flag on the command (the model can set it), a token written from the user's prompt. Picked the token: `UserPromptSubmit` writes the HEAD SHA when the prompt contains "ship anyway". It stays valid while HEAD is unchanged, so one phrase covers the push and the PR of the same ship, and a new commit expires it.

### Base

Counting from the default branch over-counts stacked branches (a feature cut from another feature). Git's own heuristic `%(is-base:HEAD)` (Git 2.47+) picks the ref that minimizes HEAD's first-parent commits missing from it, the "where lanes join" view a graph tool draws. It needs no state, git hooks or gitconfig. `--no-contains HEAD` drops the branch itself, its remote copy and stacked children. It also drops the default branch once that contains HEAD, so a merged branch is silenced before detection runs. `branch.<name>.base` wins when set; no match means "base unknown", never a guess.

Tie-break: a sibling branch that forked from the default branch at the same point gives the same count, and git breaks the tie by ref name. The detected base is then replaced by the default branch when its count is equal. A truly stacked parent gives a lower count and still wins.

The Git 2.47 requirement is a feature check on `is-base`, not a version parse, and applies only when the base has to be detected. A configured base works on older Git. Detection failing on a Git that has `is-base` is "base unknown", not "old".

Verified 2026-12-15 on Git 2.56.1 with temp repos: stacked child (base parent, 3), stacked parent with a child on top (base develop, 2), fresh clone (same counts), child rebased onto develop after the parent merged and was deleted (base develop, 3), after a fold (1), default branch (silent). These cases live in `tests/run.sh`.

### Stop hook: banner only

The first design returned `decision: "block"` at 7+ once per HEAD, so Claude would produce a proposal. A user test showed it taking the turn from a user who had just been asked a question (a finish menu): Claude started folding without the answer. The Stop hook now prints only the banner as `systemMessage`; the over-budget banner names `/pocket-branches:split`, which also reaches Claude through the push gate's deny reason.

Banners are a box-drawing frame starting on a new line. Emoji markers were dropped: their terminal width varies and breaks the frame.

### Two skills

`fold` folds fixups and similar commits on the branch. `split` folds the same way first, then splits the folded commits into new branches per independent goal, and only folds when the branch has one goal. Shared steps up to a checked fold live once in `references/read-and-group.md`; each skill owns its ending (move the branch, or split into new branches). A first version threaded a Target mode (`branch`/`parts`) through the shared steps; it was dropped in review because every step after grouping branched on it.

Rejected after several review rounds: a `split` that folds fixups only. Its parts stayed over budget, and a third command for the same two operations confused the choice.

`fold` is a subset of `split` on purpose: `split` with one goal does exactly what `fold` does. Kept as its own command because `fold` never proposes a split, so it fits a user who wants one branch and one PR whatever the grouping finds. Deleting it was weighed in review and declined.

### Replay with cherry-pick

Fold first used `rebase -i` with a generated todo in `GIT_SEQUENCE_EDITOR` and `exec git commit --amend -m` for messages. The quoting nested three levels deep, and a message containing a quote broke it. Fold and split now replay the same way, `cherry-pick -n` plus `commit -m` on a detached HEAD, and a branch moves or is created only once every new commit passes the check. Split folds first and splits the folded, already checked commits afterwards, in a second proposal with their real SHAs: folding inside each part on its own replay would check the folding and the splitting at once, and a failure would not say which one broke the history. Nothing uses `rebase -i`. A folded commit takes the folder as author and the fold time as date, on purpose: it says who touched the commit last.

### Fixups through the proposal

`fixup!`, `amend!` and `squash!` commits are a Fixup group in the proposal, replayed and checked like every other group. Found in use: a fixup removed a constant a later commit still used, so a plain autosquash left a commit that did not compile. Hence a fixup that changes something a commit in between uses folds with that whole run, and the branch moves only after every new commit passes the check.

Rejected: an autosquash pass that ran before grouping, without asking. It was a second fold pipeline with its own conflict fallback and its own check rule (a failure the original commit already had did not block it, while the same failure blocked the approved plan), so one commit could get two outcomes.

The check is type-check then unit tests, a build only without a type-check. In use, type-check, tests and build on 6 commits took about 7 minutes, close to the 10-minute Bash limit, and the build failed on the same type error anyway. Hence Check commits skips a tree that already passed, so no tree is checked twice.

### Fail-open hooks

Hooks run the script with `bash` because packagers strip exec bits. Each ends in `2>/dev/null || true`, so a broken script (syntax error, conflict markers mid-rebase) never blocks the user: Bash exits 2 on a syntax error, and Claude Code treats exit 2 as a block. The Stop hook ends in `|| echo` with one `systemMessage` instead, so a broken script says once per turn that banners and the push gate are off. The other hooks stay silent, since `PreToolUse` would repeat it on every Bash call.
