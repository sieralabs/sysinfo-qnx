#!/usr/bin/env bash
# Clone upstream sysinfo at the pinned SHA into build/sysinfo and apply the
# hackathon patch series as commits. build/ is disposable and git-ignored.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PINNED_SHA=${PINNED_SHA:-2dc5b474121117461ab469b096b8df1ba6bdba7a}
UPSTREAM=${UPSTREAM:-https://github.com/GuillaumeGomez/sysinfo.git}
DEST="$ROOT/build/sysinfo"

mkdir -p "$ROOT/build"
if [ ! -d "$DEST/.git" ]; then
    git clone "$UPSTREAM" "$DEST"
fi
cd "$DEST"
if [ -d .git/rebase-apply ]; then
    git am --abort >/dev/null 2>&1 || rm -rf .git/rebase-apply
fi
git fetch --tags "$UPSTREAM" '+refs/heads/*:refs/remotes/upstream/*'
git checkout --detach "$PINNED_SHA"
git reset --hard "$PINNED_SHA"
git clean -fdx

shopt -s nullglob
patch_files=("$ROOT"/patches/*.patch)
if ((${#patch_files[@]})); then
    git -c user.name=0xcuy -c user.email=0xcuy@users.noreply.github.com am --whitespace=nowarn "${patch_files[@]}"
fi
printf 'sysinfo pinned at %s with %s patch file(s) committed\n' "$PINNED_SHA" "${#patch_files[@]}"
