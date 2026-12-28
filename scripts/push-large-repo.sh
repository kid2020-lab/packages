#!/usr/bin/env bash
# 用法: push-large-repo.sh <owner>/<repo> <本地分卷目录> [每批文件数=32]
# 用于分卷很多的新仓库（如 Claude 109 / 93 个）：分批 add+commit+push，每批 32 个文件。
# 只用于“已存在但完全为空（0 refs）”或“尚不存在”的仓库；有内容就拒绝。
set -u
FULL="$1"; DIR="$2"; B="${3:-32}"
OWNER="${FULL%%/*}"; NAME="${FULL##*/}"
export GIT_TERMINAL_PROMPT=0
log() { echo "[$(date '+%H:%M:%S')] $*"; }

[ -f "$DIR/ezyZip.zip" ] || { log "MISSING_BUILD $DIR/ezyZip.zip"; exit 1; }
if [ -n "$(find "$DIR" -maxdepth 1 -type f ! -name 'ezyZip*' | head -n 1)" ]; then log "EXTRA_FILES_IN $DIR"; exit 1; fi
if ! gh api "repos/$FULL" >/dev/null 2>&1; then
  gh repo create "$FULL" --public --description "$NAME offline installer (ezyZip volumes)" >/dev/null 2>&1 || { log "CREATE_FAILED $FULL（若被限流，等几分钟后重试或用 push-new-repo.sh）"; exit 1; }
fi
refs=$(git ls-remote "https://github.com/$FULL.git" 2>/dev/null | wc -l)
[ "$refs" -eq 0 ] || { log "REPO_NOT_EMPTY $FULL refs=$refs（拒绝覆盖）"; exit 1; }

cd "$DIR" || exit 1
rm -rf .git
mapfile -t files < <(find . -maxdepth 1 -type f -name 'ezyZip*' -printf '%f\n' | sort)
n=${#files[@]}
[ "$n" -ge 1 ] || { log "TOO_FEW_FILES"; exit 1; }
total=$(( (n + B - 1) / B ))
log "START $FULL files=$n batches=$total batch_size=$B"

git init -q -b main
git config user.name "$OWNER"
git config user.email "$OWNER@users.noreply.github.com"
git config core.looseCompression 0
git config pack.compression 0
git config pack.window 0
git config pack.threads 2
git remote add origin "https://github.com/$FULL.git"

idx=0; batch=0
while [ "$idx" -lt "$n" ]; do
  batch=$((batch + 1))
  slice=("${files[@]:idx:B}")
  log "ADD $FULL batch $batch/$total files=${#slice[@]} range=$((idx + 1))-$((idx + ${#slice[@]}))"
  git add -- "${slice[@]}" || { log "ADD_FAILED $FULL batch=$batch"; exit 1; }
  git commit -q -m "Add $NAME ezyZip volumes (batch $batch/$total)" || { log "COMMIT_FAILED $FULL batch=$batch"; exit 1; }
  sha=$(git rev-parse HEAD)
  ok=0
  for try in 1 2 3 4 5 6; do
    log "PUSH $FULL batch=$batch/$total try=$try sha=$sha git=$(du -sh .git | cut -f1)"
    if git push -u origin main; then ok=1; break; fi
    remote=$(git ls-remote origin refs/heads/main 2>/dev/null | awk '{print $1}')
    if [ "$remote" = "$sha" ]; then ok=1; break; fi
    log "push failed (HTTP 408/断连常见); remote=${remote:-none}; sleep 15s"
    sleep 15
  done
  [ "$ok" -eq 1 ] || { log "PUSH_FAILED $FULL batch=$batch"; exit 1; }
  log "BATCH_OK $FULL $batch/$total sha=$sha"
  idx=$((idx + ${#slice[@]}))
done

final=$(git ls-remote origin refs/heads/main 2>/dev/null | awk '{print $1}')
head=$(git rev-parse HEAD)
heads=$(git ls-remote --heads origin 2>/dev/null | wc -l)
if [ "$final" != "$head" ] || [ "$heads" -ne 1 ]; then
  log "FINAL_CHECK_FAILED $FULL local=$head remote=${final:-none} heads=$heads"; exit 1
fi
log "PUSH_OK $FULL head=$head files=$n"
rm -rf "$DIR/.git"