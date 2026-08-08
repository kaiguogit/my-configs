#!/bin/bash
# Claude Code status line
# Converted from the PS1 defined in ~/.bashrc:
#   PS1='${debian_chroot:+($debian_chroot)}\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[01;31m\]$(parse_git_branch)\[\033[00m\]\$ '
#
# \u -> $(whoami)          \h -> $(hostname -s)
# \w -> current directory  $(parse_git_branch) -> current git branch in parens
# Trailing \$ prompt char removed per status-line conventions.

input=$(cat)

cwd=$(echo "$input" | jq -r '.workspace.current_dir // empty')
[ -z "$cwd" ] && cwd=$(pwd)

user=$(whoami)
host=$(hostname -s)

# git branch (skip optional locks so this never blocks/writes lock files)
branch=$(git --no-optional-locks -C "$cwd" branch --show-current 2>/dev/null)
[ -n "$branch" ] && branch="($branch)"

chroot_prefix=""
[ -n "$debian_chroot" ] && chroot_prefix="($debian_chroot)"

# Extra Claude Code context (kept from the previous status line)
model=$(echo "$input" | jq -r '.model.display_name // empty')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
extra=""
if [ -n "$model" ]; then
  extra="[$model]"
  if [ -n "$used_pct" ]; then
    extra="$extra $(printf '%.0f' "$used_pct")% context"
  fi
fi

printf '%s\033[01;32m%s@%s\033[00m:\033[01;34m%s\033[01;31m%s\033[00m' \
  "$chroot_prefix" "$user" "$host" "$cwd" "$branch"

[ -n "$extra" ] && printf ' | %s' "$extra"

printf '\n'
