#!/usr/bin/env bash
set -eu

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1

REPO=$(mktemp -d "${TMPDIR:-/tmp}/pocket-branches-scenario.XXXXXX")
cd "$REPO"

git init -q -b main
git config user.name Scenario
git config user.email scenario@example.invalid
git config commit.gpgsign false

step() {
  local message=$1 file=$2 content=$3
  mkdir -p "$(dirname "$file")"
  printf '%s\n' "$content" > "$file"
  git add -A
  git commit -q -m "$message"
}

append() {
  local message=$1 file=$2 content=$3
  printf '%s\n' "$content" >> "$file"
  git add -A
  git commit -q -m "$message"
}

step "init project" README.md "# demo"
git switch -q -c feature/reports

step "add date parser" src/parse/date.js "export const parseDate = (s) => new Date(s);"
step "add logger" src/log/logger.js "export const log = (level, msg) => console.log(level, msg);"
step "add duration parser" src/parse/duration.js "export const parseDuration = (s) => Number.parseInt(s, 10) * 1000;"
step "add report command" src/report/report.js "import { parseDate } from '../parse/date.js';
export const report = (rows) => rows.map((r) => ({ ...r, at: parseDate(r.at) }));"
step "fix date parser timezone" src/parse/date.js "export const parseDate = (s) => new Date(s.endsWith('Z') ? s : s + 'Z');"
append "add log levels" src/log/logger.js "export const LEVELS = ['debug', 'info', 'warn', 'error'];"
append "add csv output to report" src/report/report.js "export const toCsv = (rows) => rows.map((r) => [r.at.toISOString(), r.value].join(',')).join('\n');"
step "fix logger level typo" src/log/logger.js "export const log = (level, msg) => console.log(level.toUpperCase(), msg);
export const LEVELS = ['debug', 'info', 'warn', 'error'];"

printf '%s\n' "$REPO"
