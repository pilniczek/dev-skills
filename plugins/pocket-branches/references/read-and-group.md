# Read and group

Shared steps of the `fold` and `split` skills, run in order. [Replay commands](#replay-commands) is not a step: it holds the command shapes that Propose writes out and Run the approved plan runs. `<base dir>` is the "Base directory for this skill" shown when the skill loaded; the plugin root is `<base dir>/../..`.

These steps fold fixups and same-intent commits into a checked result on a detached HEAD. What happens to it after that is in each skill's own Finish section.

A branch moves or is created only after every commit on it passes [Check commits](#check-commits). Every replay runs on a detached HEAD, so a conflict or a failing check leaves every branch as it was.

Propose first, change history only after the user approves that exact proposal, never push. History-changing commands are left out of `allowed-tools` on purpose, so each one prompts the user.

## Read the branch

Run `bash <base dir>/../../scripts/pocket-branches.sh count`. Act on its one line:

- `ok <branch> <base> <count> <target> <limit>`: continue, with `<branch>`, `<base>` and `<target>` as used in later steps. Say "<count> commits (limit <limit>)". At `<target>` or less, tell the user the branch is within budget and stop unless they asked for a fold or split anyway.
- `unknown <branch>`: ask the user which branch this one was cut from, suggest `git config branch.<branch>.base <parent>`, and rerun `count` once they set it.
- `old <branch> <version>`: tell the user base detection needs Git 2.47+, or `git config branch.<branch>.base <parent>` on older Git, and stop.
- No output: default branch, detached HEAD or not a repo. Say there is nothing to fold and stop.

The start point is the parent of the oldest commit: `git rev-parse <oldest>~1`, with the oldest from `git rev-list --first-parent --reverse <base>..HEAD | head -1`. If `git rev-list --merges <base>..HEAD` prints anything, stop and tell the user pocket-branches handles linear branches only.

## Group the commits

Read the commits oldest first with `git log --first-parent --reverse --stat <base>..HEAD`, and `git show <sha>` wherever the stat does not show what a commit does or what it depends on.

Put every commit in exactly one group:

- **Fixup**: a `fixup!`, `amend!` or `squash!` commit, which names its target in its subject (one whose target is not on the branch is grouped like any other commit), or a later commit that touches the same lines or files as an earlier one to correct it, often "fix…", "typo", "address review…". It folds into the earlier one; an `amend!` or `squash!` message goes into the new message.
- **Same intent**: same area, one goal. Fold together.
- **Independent**: disjoint files and a separate goal. Split candidate.

Keep commits in their original order inside a group. A fixup that would have to move past another commit touching the same file, or one that changes something a commit in between uses, folds together with that whole run instead, so the replay does not conflict and every new commit still passes the check.

Group B depends on group A when B's diff uses what A adds (imports, calls, edits a file A created). Check the diffs, not only the messages.

Fold every fixup into the commit it fixes and each same-intent group into one commit. Distinct reviewable steps stay separate commits. The budget is `<target>` commits per resulting branch: when a branch or part still holds more, say so in the proposal instead of folding distinct steps to reach it. Every commit that absorbs others gets a new message covering the whole group, written into the proposal.

## Replay commands

Command shapes only: Propose fills them in, and nothing runs before the user approves. No block moves or creates a branch; only the skill's Finish does, after the check.

Replay the fold onto the start point. `cherry-pick -n` plus `commit -m` folds several commits into one with its new message; a plain `cherry-pick` keeps a commit as it is.

```bash
git switch -q --detach <start>
git cherry-pick -n <a> <b> && git commit -q -m "<message>"
git cherry-pick <c>
```

## Propose

Reply in chat with, in this order:

1. **Groups**: each group named, with its commits as `<short sha> <subject>`, and the dependency between groups if any.
2. **Plan**: fold or split, the resulting branches with their parent and commit count, and the ship order.
3. **Commands**: the exact commands with real SHAs, branch names and the new message of every folded commit, in one block, then the check commands to run on each new commit.
4. A last line asking the user to approve or change the plan.

Then stop and wait. Run nothing that changes history until the user approves this proposal. If they change it, propose again with the new commands.

## Run the approved plan

1. Check `git status --porcelain` is empty, else ask the user to commit or stash first and stop.
2. Print the undo point: `Undo point: <sha>` from `git rev-parse HEAD`, on the first approved round only. The branch keeps pointing there until the skill's Finish.
3. Run the approved commands one at a time, exactly as proposed. Their first `git switch` leaves the branch untouched; all later commands run off it.
4. If any command fails or stops on a conflict, stop at once. Show `git status`, name the commit that conflicted, and leave the resolution to the user, mentioning `git cherry-pick --abort`, then `git switch <branch>`, which returns to the branch as it was: no branch has moved or been created yet. Never resolve a conflict, skip a commit, edit files to get past it or delete anything.
5. Run [Check commits](#check-commits) on every new commit. If any fails, move and create no branch, return with `git switch <branch>`, and report the failing commit and the result's tip SHA, so the user can still take it. Never fix a failing commit without a new approved proposal.
6. Only when every new commit passes, continue with what the skill says follows this round: its next round if it names one, else its Finish. Never push.

## Check commits

Use the project's own type-check and unit-test commands from its docs or manifest (for example `package.json` scripts), chained with `&&`, type-check first, so a commit that fails to type-check skips its tests. Run a build only when the project has no type-check. If no command is clear, ask the user which to run.

Note the current HEAD SHA. For each commit, oldest first, run `git switch -q --detach <sha>`, then the chained command, then `git status --porcelain`. A check that leaves any change in the tree counts as failing: report the changed files, discard them with `git reset -q --hard` and `git clean -fdq` (the tree was clean before the check, so only the check's output goes), and fold nothing. Skip a commit whose tree (`git rev-parse <sha>^{tree}`) already passed during this skill's use, earlier rounds included, and report it as passing. Afterwards return with `git switch -q --detach <noted sha>`. Report each commit as passing or failing, with the first error line for a failure.
