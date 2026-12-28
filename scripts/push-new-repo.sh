#!/usr/bin/env bash
# 用法: push-new-repo.sh <owner>/<repo> <本地分卷目录> "<仓库描述>"
# 新建公开仓库并推送单提交。只认领完全为空（0 refs）的同名仓库，绝不覆盖有内容的仓库。
# 新建接口遇到 GitHub 二级限流时自动退避：90s 起，每次 +30s，封顶 300s，最多 40 次。
set -u
FULL="$1"; DIR="$2"; DESC="$3"
OWNER="${FULL%%/*}"; NAME="${FULL##*/}"
export GIT_TERMINAL_PROMPT=0
log() { echo "[$(date '+%H:%M:%S')] $*"; }

[ -f "$DIR/ezyZip.zip" ] || { log "MISSING_BUILD $DIR/ezyZip.zip"; exit 1; }
if [ -n "$(find "$DIR" -maxdepth 1 -type f ! -name 'ezyZip*' | head -n 1)" ]; then log "EXTRA_FILES_IN $DIR（仓库根目录只允许 ezyZip 分卷）"; exit 1; fi
command -v gh >/dev/null || { log "缺少 gh"; exit 1; }
gh auth status >/dev/null 2>&1 || { log "gh 未登录"; exit 1; }

if gh api "repos/$FULL" >/dev/null 2>&1; then
  refs=$(git ls-remote "https://github.com/$FULL.git" 2>/dev/null | wc -l)
  if [ "$refs" -ne 0 ]; then log "REPO_NOT_EMPTY $FULL refs=$refs（拒绝覆盖已有仓库；覆盖请走 backup-remote-repo.sh + overwrite-repo.sh）"; exit 1; fi
  log "REPO_EXISTS_EMPTY $FULL（上次建好但未推送，认领）"
else
  wait=90; attempt=0
  while true; do
    attempt=$((attempt + 1))
    if gh repo create "$FULL" --public --description "$DESC" >/dev/null 2>&1; then
      log "CREATED $FULL"; break
    fi
    if gh api "repos/$FULL" >/dev/null 2>&1; then log "CREATED_BY_RETRY $FULL"; break; fi
    if [ "$attempt" -ge 40 ]; then log "CREATE_GAVE_UP $FULL after $attempt tries"; exit 1; fi
    log "create blocked (try $attempt); sleeping ${wait}s（多半是 GitHub 新建仓库二级限流，实测约 33 分钟解除）"
    sleep "$wait"
    wait=$((wait + 30)); [ "$wait" -gt 300 ] && wait=300
  done
fi

cd "$DIR" || exit 1
rm -rf .git
git init -q -b main
git config user.name "$OWNER"
git config user.email "$OWNER@users.noreply.github.com"
git config core.looseCompression 0
git config pack.compression 0
git config pack.window 0
git config pack.threads 2
git remote add origin "https://github.com/$FULL.git"
git add -A || { log "ADD_FAILED $FULL"; exit 1; }
git commit -q -m "Add $NAME offline installer (ezyZip volumes)" || { log "COMMIT_FAILED $FULL"; exit 1; }
sha=$(git rev-parse HEAD)

ok=0
for try in 1 2 3 4 5 6; do
  log "PUSH $FULL try=$try sha=$sha git=$(du -sh .git | cut -f1)"
  if git push -u origin main; then ok=1; break; fi
  remote=$(git ls-remote origin refs/heads/main 2>/dev/null | awk '{print $1}')
  if [ "$remote" = "$sha" ]; then ok=1; break; fi
  log "push try $try failed; remote=${remote:-none}; sleep 12s"
  sleep 12
done
[ "$ok" -eq 1 ] || { log "PUSH_FAILED $FULL"; exit 1; }

remote=$(git ls-remote origin refs/heads/main 2>/dev/null | awk '{print $1}')
heads=$(git ls-remote --heads origin 2>/dev/null | wc -l)
if [ "$remote" != "$sha" ] || [ "$heads" -ne 1 ]; then
  log "REMOTE_CHECK_FAILED $FULL local=$sha remote=${remote:-none} heads=$heads"; exit 1
fi
log "PUSH_OK $FULL sha=$sha chunks=$(find "$DIR" -maxdepth 1 -type f -name 'ezyZip*' | wc -l)"
rm -rf "$DIR/.git"