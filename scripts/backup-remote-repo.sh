#!/usr/bin/env bash
# 用法: backup-remote-repo.sh <owner>/<repo> <输出.bundle>
# 覆盖已有仓库前的强制步骤：镜像克隆远端全部 refs，打成 git bundle 并校验。
set -euo pipefail
FULL="$1"; OUT="$2"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export GIT_TERMINAL_PROMPT=0

git clone -q --mirror "https://github.com/$FULL.git" "$TMP/repo.git"
mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
git -C "$TMP/repo.git" bundle create "$OUT" --all >/dev/null
git bundle verify "$OUT" >/dev/null
echo "BACKUP_OK $OUT bytes=$(stat -c %s "$OUT") refs=$(git -C "$TMP/repo.git" for-each-ref --format='%(refname:short)' | tr '\n' ' ') head=$(git -C "$TMP/repo.git" rev-parse HEAD)"