#!/usr/bin/env bash

PB_TARGET=3
PB_LIMIT=6

pb_json_escape() {
  local s=${1//\\/\\\\}
  s=${s//\"/\\\"}
  printf '%s' "${s//$'\n'/\\n}"
}

pb_emit_system_message() {
  printf '{"systemMessage":"%s"}\n' "$(pb_json_escape "$1")"
}

pb_emit_deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$(pb_json_escape "$1")"
}

pb_default_branch() {
  local ref
  ref=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
  if [ -n "$ref" ]; then
    printf '%s' "${ref#origin/}"
    return
  fi
  local candidate
  for candidate in main master; do
    if git show-ref --verify --quiet "refs/heads/$candidate"; then
      printf '%s' "$candidate"
      return
    fi
  done
}

pb_in_repo_with_head() {
  git rev-parse --verify --quiet HEAD >/dev/null 2>&1
}

pb_count_since() {
  git rev-list --count --first-parent "$1..HEAD" 2>/dev/null
}

pb_supports_is_base() {
  git for-each-ref --format='%(is-base:HEAD)' refs/pocket-branches-probe >/dev/null 2>&1
}

pb_detect_base() {
  local default=$1 refs ref marker
  refs=$(git for-each-ref --no-contains HEAD --format='%(refname) %(is-base:HEAD)' refs/heads refs/remotes 2>/dev/null) || return 1
  while read -r ref marker; do
    case "$ref" in
      */HEAD) continue ;;
    esac
    if [ "$marker" = "(HEAD)" ]; then
      pb_prefer_default "$ref" "$default"
      return 0
    fi
  done <<<"$refs"
  return 1
}

pb_prefer_default() {
  local default=$2 ref
  PB_BASE=$1
  PB_COUNT=$(pb_count_since "$PB_BASE")
  [ -n "$default" ] || return 0
  ref="refs/heads/$default"
  git show-ref --verify --quiet "$ref" || ref="refs/remotes/origin/$default"
  [ "$(pb_count_since "$ref")" = "$PB_COUNT" ] && PB_BASE=$ref
  return 0
}

pb_has_no_own_commits() {
  local branch=$1 ref upstream
  upstream=$(git rev-parse --symbolic-full-name '@{upstream}' 2>/dev/null)
  while read -r ref; do
    case "$ref" in
      */HEAD | "refs/heads/$branch" | "$upstream") continue ;;
      refs/remotes/*/"$branch") continue ;;
    esac
    return 0
  done < <(git for-each-ref --contains HEAD --format='%(refname)' refs/heads refs/remotes 2>/dev/null)
  return 1
}

pb_default_contains_head() {
  local ref
  [ -n "$1" ] || return 1
  for ref in "refs/heads/$1" "refs/remotes/origin/$1"; do
    git merge-base --is-ancestor HEAD "$ref" 2>/dev/null && return 0
  done
  return 1
}

pb_short_ref() {
  local ref=$1
  ref=${ref#refs/heads/}
  printf '%s' "${ref#refs/remotes/}"
}

pb_state() {
  PB_STATUS= PB_BRANCH= PB_BASE= PB_COUNT= PB_BAND= PB_GIT_VERSION=
  pb_in_repo_with_head || return 0
  PB_BRANCH=$(git symbolic-ref --quiet --short HEAD 2>/dev/null)
  [ -n "$PB_BRANCH" ] || return 0
  local default
  default=$(pb_default_branch)
  [ "$PB_BRANCH" = "$default" ] && return 0

  PB_BASE=$(git config --get "branch.$PB_BRANCH.base")
  [ "$PB_BASE" = "$PB_BRANCH" ] && return 0
  if [ -n "$PB_BASE" ]; then
    PB_COUNT=$(pb_count_since "$PB_BASE")
  elif pb_default_contains_head "$default"; then
    return 0
  elif ! pb_supports_is_base; then
    PB_STATUS=old PB_GIT_VERSION=$(pb_git_version)
    return 0
  elif ! pb_detect_base "$default"; then
    pb_has_no_own_commits "$PB_BRANCH" || PB_STATUS=unknown
    return 0
  fi

  if [ -z "$PB_COUNT" ]; then
    PB_STATUS=unknown
    return 0
  fi
  PB_STATUS=ok PB_BAND=$(pb_band "$PB_COUNT")
}

pb_print_state() {
  case "$PB_STATUS" in
    ok) echo "ok $PB_BRANCH $(pb_short_ref "$PB_BASE") $PB_COUNT $PB_TARGET $PB_LIMIT" ;;
    old) echo "old $PB_BRANCH $PB_GIT_VERSION" ;;
    unknown) echo "unknown $PB_BRANCH" ;;
  esac
}

pb_git_version() {
  git version 2>/dev/null | sed -n 's/^git version \([0-9][0-9.]*\).*/\1/p'
}

pb_band() {
  if [ "$1" -gt "$PB_LIMIT" ]; then
    echo over
  elif [ "$1" -gt "$PB_TARGET" ]; then
    echo warning
  else
    echo silent
  fi
}

pb_report_unusable() {
  case "$PB_STATUS" in
    old) pb_emit_system_message "pocket-branches: needs Git 2.47+ to detect the base (found $PB_GIT_VERSION), or set git config branch.$PB_BRANCH.base <parent>" ;;
    unknown) pb_emit_system_message "pocket-branches: base unknown on $PB_BRANCH, set git config branch.$PB_BRANCH.base <parent>" ;;
  esac
}

pb_frame() {
  local title="pocket-branches: $1"
  shift
  local width=$(( ${#title} + 3 )) line
  for line in "$@"; do
    (( ${#line} > width )) && width=${#line}
  done
  local out pad
  out=$'\n'"╔─ $title $(pb_rule "$(( width - ${#title} - 1 ))")╗"
  for line in "$@"; do
    printf -v pad '%*s' "$(( width - ${#line} ))" ''
    out+=$'\n'"│ $line$pad │"
  done
  out+=$'\n'"╚$(pb_rule "$(( width + 2 ))")╝"
  printf '%s' "$out"
}

pb_rule() {
  local rule
  printf -v rule '%*s' "$1" ''
  printf '%s' "${rule// /─}"
}

pb_banner() {
  case "$PB_BAND" in
    over) pb_frame "OVER BUDGET" "$PB_COUNT commits on $PB_BRANCH (limit $PB_LIMIT)" "Fold or split before shipping." 'Type "ship anyway" to override.' "Run /pocket-branches:split to fold or split." ;;
    warning) pb_frame WARNING "$PB_COUNT/$PB_LIMIT commits on $PB_BRANCH" "Time to finalize, review and ship." ;;
  esac
}

pb_cmd_stop() {
  cat >/dev/null
  pb_state
  pb_report_unusable
  case "$PB_BAND" in
    warning | over) pb_emit_system_message "$(pb_banner)" ;;
  esac
}

pb_says_ship_anyway() {
  [[ "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" == *"ship anyway"* ]]
}

pb_cmd_prompt() {
  pb_says_ship_anyway "$(cat)" || return 0
  pb_in_repo_with_head || return 0
  git rev-parse HEAD > "$(git rev-parse --git-dir)/pocket-branches-override" 2>/dev/null
  return 0
}

pb_hook_command() {
  local re='"command"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)"'
  [[ "$1" =~ $re ]] || return 1
  local command=${BASH_REMATCH[1]}
  command=${command//\\\\/$'\x01'}
  command=${command//\\n/$'\n'}
  command=${command//\\t/$'\t'}
  command=${command//\\\"/\"}
  printf '%s' "${command//$'\x01'/\\}"
}

pb_words_gated() {
  while [ $# -gt 0 ]; do
    case "$1" in
      *=* | -* | '{' | '!' | command | env | exec | nohup | time) shift ;;
      *) break ;;
    esac
  done
  case "${1:-}" in
    git | */git)
      shift
      while [ $# -gt 0 ]; do
        case "$1" in
          -C | -c | --git-dir | --work-tree | --namespace | --config-env) shift; [ $# -gt 0 ] && shift ;;
          -*) shift ;;
          *) break ;;
        esac
      done
      [ "${1:-}" = push ]
      ;;
    gh | */gh) [ "${2:-}" = pr ] && [ "${3:-}" = create ] ;;
    *) return 1 ;;
  esac
}

pb_is_gated() {
  local part words
  while IFS= read -r part; do
    read -ra words <<<"$part"
    pb_words_gated "${words[@]}" && return 0
  done <<<"${1//[;&|()\`]/$'\n'}"
  return 1
}

pb_cmd_pre_push() {
  local command
  command=$(pb_hook_command "$(cat)") || return 0
  pb_is_gated "$command" || return 0

  pb_state
  pb_report_unusable
  [ "$PB_BAND" = over ] || return 0

  local override
  override=$(cat "$(git rev-parse --git-dir)/pocket-branches-override" 2>/dev/null)
  [ "$override" = "$(git rev-parse HEAD)" ] && return 0
  pb_emit_deny "$(pb_banner)"
}

pb_main() {
  case "${1:-}" in
    count) pb_state; pb_print_state ;;
    stop) pb_cmd_stop ;;
    prompt) pb_cmd_prompt ;;
    pre-push) pb_cmd_pre_push ;;
  esac
  return 0
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  pb_main "$@"
fi
