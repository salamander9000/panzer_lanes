#!/usr/bin/env bash
# One git worktree per task (design/process/WORKFLOW.md#worktree-per-task).
#
#   tools/worktree.sh new <task>    fetch, branch task/<task> from origin/main, worktree /data/worktrees/pl-<task>,
#                                   copy the main checkout's Godot import cache (.godot), print the path
#   tools/worktree.sh done <task>   remove the worktree and delete the branch; refuses if the worktree has
#                                   uncommitted changes or task/<task> is not merged into origin/main
#   tools/worktree.sh done <task> --discard   abandon a task: remove worktree and branch even if unmerged/dirty
#   (git-ignored files in the worktree - .godot, scratch - go with it; copy evidence first)
#   tools/worktree.sh list          worktrees and their branches
#
# Works from the main checkout or from any worktree. Worktrees live on /data (the root disk is nearly full);
# override the parent directory with PL_WORKTREES (default /data/worktrees).
set -euo pipefail
MAIN="$(git -C "$(dirname "${BASH_SOURCE[0]}")/.." rev-parse --path-format=absolute --git-common-dir)"
MAIN="$(dirname "$MAIN")"   # the main checkout (also when called from inside a worktree)
PARENT="${PL_WORKTREES:-/data/worktrees}"

die() { echo "worktree.sh: $*" >&2; exit 1; }

check_name() {
	[[ "${1:-}" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || die "task name must be lowercase snake/kebab case (got '${1:-}')"
}

cmd_new() {
	check_name "${1:-}"
	local dir="$PARENT/pl-$1" branch="task/$1"
	if [[ -d "$dir" ]]; then
		git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "$dir exists but is not a worktree"
		echo "worktree exists: $dir ($(git -C "$dir" branch --show-current))"
		echo "$dir"
		return
	fi
	mkdir -p "$PARENT"
	git -C "$MAIN" fetch -q origin
	if git -C "$MAIN" show-ref --verify --quiet "refs/heads/$branch"; then
		echo "branch $branch exists, reusing it"
		git -C "$MAIN" merge-base --is-ancestor origin/main "$branch" \
			|| echo "warning: $branch does not contain origin/main; rebase it (git -C <wt> rebase origin/main)" >&2
		git -C "$MAIN" worktree add -q "$dir" "$branch"
	else
		git -C "$MAIN" worktree add -q -b "$branch" "$dir" origin/main
		git -C "$dir" branch -q --unset-upstream 2>/dev/null || true
	fi
	local t0=$SECONDS
	if [[ -d "$MAIN/.godot" ]]; then
		cp -a --reflink=auto "$MAIN/.godot" "$dir/.godot"
		echo "copied .godot in $((SECONDS - t0)) s"
	fi
	# LFS objects are shared through the common .git; make sure the checkout has the real files.
	if command -v git-lfs >/dev/null 2>&1; then
		git -C "$dir" lfs pull >/dev/null 2>&1 || echo "warning: git lfs pull failed in $dir" >&2
	fi
	echo "branch $branch from origin/main ($(git -C "$dir" rev-parse --short HEAD))"
	echo "$dir"
}

cmd_done() {
	check_name "${1:-}"
	local dir="$PARENT/pl-$1" branch="task/$1" discard=0
	[[ "${2:-}" == "--discard" ]] && discard=1
	if [[ -d "$dir" && $discard -eq 0 ]]; then
		[[ -z "$(git -C "$dir" status --porcelain)" ]] || die "$dir has uncommitted changes; commit them (or --discard)"
	fi
	if [[ $discard -eq 0 ]] && git -C "$MAIN" show-ref --verify --quiet "refs/heads/$branch"; then
		git -C "$MAIN" fetch -q origin
		git -C "$MAIN" merge-base --is-ancestor "$branch" origin/main \
			|| die "$branch is not merged into origin/main; finish it first (WORKFLOW.md#worktree-per-task) or --discard"
	fi
	if [[ -d "$dir" ]]; then
		git -C "$MAIN" worktree remove --force "$dir"   # --force: the copied .godot is untracked by design
		echo "removed $dir"
	fi
	git -C "$MAIN" worktree prune
	if git -C "$MAIN" show-ref --verify --quiet "refs/heads/$branch"; then
		git -C "$MAIN" branch -q -d "$branch" 2>/dev/null || git -C "$MAIN" branch -q -D "$branch"
		echo "deleted branch $branch"
	fi
	git -C "$MAIN" push -q origin --delete "$branch" 2>/dev/null || true
}

cmd_list() {
	git -C "$MAIN" worktree list
}

case "${1:-}" in
	new) shift; cmd_new "$@" ;;
	done) shift; cmd_done "$@" ;;
	list) cmd_list ;;
	*) echo "usage: $0 new <task> | done <task> [--discard] | list" >&2; exit 64 ;;
esac
