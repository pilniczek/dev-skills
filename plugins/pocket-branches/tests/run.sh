#!/usr/bin/env bash
set -u

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCRIPT="$HERE/../scripts/pocket-branches.sh"

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid GIT_AUTHOR_DATE="2026-01-01T00:00:00Z"
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid GIT_COMMITTER_DATE="2026-01-01T00:00:00Z"

TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT
export GIT_CEILING_DIRECTORIES="$TMP_ROOT"

FAILED=0

assert_eq() {
  if [ "$1" = "$2" ]; then
    echo "PASS $3"
  else
    echo "FAIL $3: expected [$1] got [$2]"
    FAILED=1
  fi
}

assert_contains() {
  if [[ "$2" == *"$1"* ]]; then
    echo "PASS $3"
  else
    echo "FAIL $3: [$1] not in [$2]"
    FAILED=1
  fi
}

commit() {
  echo "$1" >> "file-$1.txt"
  git add -A
  git commit -q -m "$1"
}

mkrepo() {
  local dir
  dir=$(mktemp -d "$TMP_ROOT/repo.XXXXXX")
  cd "$dir" || exit 1
  git init -q -b develop
  commit base
  git update-ref refs/remotes/origin/develop HEAD
  git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop
}

stack() {
  git switch -q -c parent
  commit p1
  commit p2
  git switch -q -c child
  commit c1
  commit c2
  commit c3
}

count() { bash "$SCRIPT" count 2>&1; }

mkrepo
stack
assert_eq "ok child parent 3 3 6" "$(count)" "stacked child counts from parent"
git switch -q parent
assert_eq "ok parent develop 2 3 6" "$(count)" "stacked parent counts from develop"

SRC=$(pwd)
CLONE="$TMP_ROOT/clone"
git clone -q "$SRC" "$CLONE"
cd "$CLONE" && git switch -q child
assert_eq "3" "$(count | awk '{print $4}')" "fresh clone counts 3"

mkrepo
stack
git switch -q develop
git merge -q --no-ff parent -m "merge parent"
git branch -q -D parent
git switch -q child
git rebase -q --onto develop HEAD~3
assert_eq "ok child develop 3 3 6" "$(count)" "parent merged and deleted, child rebased"

mkrepo
stack
git reset -q --soft develop
git commit -q -m squashed
assert_eq "1" "$(count | awk '{print $4}')" "squash leaves count 1"

mkrepo
stack
git switch -q develop
assert_eq "" "$(count)" "default branch is silent"

git switch -q --detach child
assert_eq "" "$(count)" "detached HEAD is silent"

git switch -q child
git config branch.child.base develop
assert_eq "ok child develop 5 3 6" "$(count)" "configured base wins"

mkrepo
git switch -q -c aaa-sibling
commit s1
git switch -q develop
git switch -q -c feat
commit f1
commit f2
assert_eq "ok feat develop 2 3 6" "$(count)" "sibling tie prefers default branch"

stop() { printf '{}' | bash "$SCRIPT" stop 2>&1; }
prepush() { printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$1" | bash "$SCRIPT" pre-push 2>&1; }
prompt_hook() { printf '{"prompt":"%s"}' "$1" | bash "$SCRIPT" prompt 2>&1; }
expect_deny() { assert_contains '"permissionDecision":"deny"' "$2" "$1"; }
every_mode() { printf '%s' "$(count)$(stop)$(prompt_hook 'ship anyway')$(prepush 'git push')"; }

mkrepo
git switch -q --orphan orphan
commit o1
assert_eq "unknown orphan" "$(count)" "orphan has unknown base"
UNKNOWN='{"systemMessage":"pocket-branches: base unknown on orphan, set git config branch.orphan.base <parent>"}'
assert_eq "$UNKNOWN" "$(stop)" "stop reports unknown base"
assert_eq "$UNKNOWN" "$(prepush 'git push')" "gate reports unknown base, never denies"

cd "$(mktemp -d "$TMP_ROOT/unborn.XXXXXX")"
git init -q -b feat
assert_eq "" "$(every_mode)" "unborn HEAD silent in every mode"

cd "$(mktemp -d "$TMP_ROOT/plain.XXXXXX")"
assert_eq "" "$(every_mode)" "outside repo silent in every mode"

mkrepo
stack
SHIM="$TMP_ROOT/shim"
mkdir -p "$SHIM"
REAL_GIT=$(command -v git)
cat > "$SHIM/git" <<SHIMEOF
#!/usr/bin/env bash
if [ "\${1:-}" = "version" ]; then echo "git version 2.43.0"; exit 0; fi
case "\$*" in *is-base*) echo "fatal: unknown field name: is-base:HEAD" >&2; exit 128 ;; esac
exec "$REAL_GIT" "\$@"
SHIMEOF
chmod +x "$SHIM/git"
assert_eq "old child 2.43.0" "$(PATH="$SHIM:$PATH" bash "$SCRIPT" count 2>&1)" "old git reports requirement"
git config branch.child.base parent
assert_eq "ok child parent 3 3 6" "$(PATH="$SHIM:$PATH" bash "$SCRIPT" count 2>&1)" "old git with configured base counts"
git config --unset branch.child.base
BROKEN="$TMP_ROOT/broken"
mkdir -p "$BROKEN"
cat > "$BROKEN/git" <<BROKENEOF
#!/usr/bin/env bash
case "\$*" in *--no-contains*) echo "fatal: simulated failure" >&2; exit 128 ;; esac
exec "$REAL_GIT" "\$@"
BROKENEOF
chmod +x "$BROKEN/git"
assert_eq "unknown child" "$(PATH="$BROKEN:$PATH" bash "$SCRIPT" count 2>&1)" "other detection failure on new git is unknown, not old"

mkrepo
git switch -q -c feat
commit s1
commit s2
commit s3
assert_eq "" "$(stop)" "stop silent at 3 commits"

commit s4
assert_eq '{"systemMessage":"\n╔─ pocket-branches: WARNING ─────────╗\n│ 4/6 commits on feat                │\n│ Time to finalize, review and ship. │\n╚────────────────────────────────────╝"}' "$(stop)" "stop warns at 4 commits in a frame"

commit s5
commit s6
commit s7
assert_eq '{"systemMessage":"\n╔─ pocket-branches: OVER BUDGET ───────────────╗\n│ 7 commits on feat (limit 6)                  │\n│ Fold or split before shipping.               │\n│ Type \"ship anyway\" to override.              │\n│ Run /pocket-branches:split to fold or split. │\n╚──────────────────────────────────────────────╝"}' "$(stop)" "stop shows framed over-budget banner at 7, never blocks"

mkrepo
git switch -q -c 'feat/a"b'
commit q1
commit q2
commit q3
commit q4
assert_contains 'feat/a\"b' "$(stop)" "stop escapes quote in branch"

mkrepo
git switch -q -c feat
for n in g1 g2 g3 g4 g5 g6; do commit $n; done
assert_eq "" "$(prepush 'git push')" "gate allows push at 6"
commit g7
expect_deny "gate denies git push -u at 7" "$(prepush 'git push -u origin feat')"
assert_contains 'Run /pocket-branches:split to fold or split.' "$(prepush 'git push')" "gate deny reason names split"
expect_deny "gate denies chained push at 7" "$(prepush 'npm test && git push')"
expect_deny "gate denies gh pr create at 7" "$(prepush 'gh pr create --fill')"
expect_deny "gate denies git -C push, counted against the current repo" "$(prepush 'git -C /tmp/x push')"
expect_deny "gate denies push behind an env assignment" "$(prepush 'GIT_TRACE=0 git push')"
expect_deny "gate denies command git push" "$(prepush 'command git push')"
expect_deny "gate denies env -i git push" "$(prepush 'env -i git push')"
expect_deny "gate denies git by absolute path" "$(prepush '/usr/bin/git push')"
expect_deny "gate denies git --git-dir x push" "$(prepush 'git --git-dir .git push')"
expect_deny "gate denies push in backticks" "$(prepush 'echo `git push`')"
expect_deny "gate denies push in a brace group" "$(prepush '{ git push; }')"
expect_deny "gate denies gh by absolute path" "$(prepush '/usr/bin/gh pr create')"
assert_eq "" "$(prepush 'git -C')" "gate survives a dangling -C"
expect_deny "gate denies git -c k=v push" "$(prepush 'git -c core.pager=cat push')"
expect_deny "gate denies git --no-pager push" "$(prepush 'git --no-pager push')"
expect_deny "gate denies push in a subshell" "$(prepush '(cd . && git push)')"
assert_eq "" "$(prepush 'git pushx')" "gate ignores a push lookalike"
assert_eq "" "$(prepush 'gh pr list')" "gate ignores gh pr list"
expect_deny "gate denies push after escaped newline" "$(prepush 'echo hi\ngit push')"
assert_eq "" "$(prepush 'git status')" "gate ignores git status at 7"
assert_eq "" "$(prepush 'git commit -m \"explain git push\"')" "gate never blocks a commit mentioning push"
assert_eq "" "$(prompt_hook 'should we ship?')" "prompt without phrase is silent"
assert_eq "" "$(cat "$(git rev-parse --git-dir)/pocket-branches-override" 2>/dev/null)" "no override without phrase"
assert_eq "" "$(prompt_hook 'Ship Anyway, the rest comes later')" "prompt override is silent"
assert_eq "$(git rev-parse HEAD)" "$(cat "$(git rev-parse --git-dir)/pocket-branches-override")" "override records HEAD"
assert_eq "" "$(prepush 'git push')" "override lets push through"
assert_eq "" "$(prepush 'gh pr create')" "override lets pr create through"
commit g8
expect_deny "new commit expires override" "$(prepush 'git push')"

mkrepo
stack
OUT=$(PATH="$SHIM:$PATH" prepush 'git push')
assert_eq '{"systemMessage":"pocket-branches: needs Git 2.47+ to detect the base (found 2.43.0), or set git config branch.child.base <parent>"}' "$OUT" "gate reports old git without deny"
assert_eq "" "$(PATH="$SHIM:$PATH" prepush 'git status')" "gate silent on old git for other commands"
git switch -q develop
assert_eq "" "$(PATH="$SHIM:$PATH" every_mode)" "old git on the default branch silent in every mode"

mkrepo
git switch -q -c feat
assert_eq "" "$(count)$(stop)" "fresh branch with 0 commits is silent"

mkrepo
git switch -q -c old-feat
commit o1
git switch -q develop
git merge -q --no-ff old-feat -m "merge old-feat"
for n in m1 m2 m3 m4; do commit $n; done
git update-ref refs/remotes/origin/develop HEAD
git switch -q -c merged
assert_eq "" "$(count)$(stop)" "branch merged into default with older branch around is silent"
git update-ref -d refs/heads/develop
assert_eq "" "$(count)$(stop)" "branch contained only in origin default is silent"

mkrepo
git switch -q -c release
for n in r1 r2 r3 r4 r5 r6 r7 r8; do commit $n; done
git config branch.release.base release
assert_eq "" "$(every_mode)" "opt-out silent in every mode"

BROKEN_ROOT=$(mktemp -d "$TMP_ROOT/broken.XXXXXX")
mkdir -p "$BROKEN_ROOT/scripts"
printf '<<<<<<< HEAD\n' > "$BROKEN_ROOT/scripts/pocket-branches.sh"
HOOKS=0
while IFS= read -r CMD; do
  HOOKS=$((HOOKS + 1))
  CMD=${CMD//\\\"/\"}
  OUT=$(printf '{}' | CLAUDE_PLUGIN_ROOT="$BROKEN_ROOT" bash -c "$CMD" 2>&1)
  assert_eq "0" "$?" "broken script fails open: $CMD"
  case "$CMD" in
    *" stop "*) assert_eq '{"systemMessage":"pocket-branches: script failed, banners and push gate are off"}' "$OUT" "broken script reported at stop" ;;
    *) assert_eq "" "$OUT" "broken script silent: $CMD" ;;
  esac
done < <(grep -oE '"command": "([^"\\]|\\.)*"' "$HERE/../hooks/hooks.json" | sed -E 's/^"command": "//; s/"$//')
assert_eq "3" "$HOOKS" "every hook command tested"

exit "$FAILED"
