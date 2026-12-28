#!/usr/bin/env bash
# 用法: overwrite-repo.sh <owner>/<repo> <本地分卷目录> <旧远端SHA> <新提交信息> [新仓库描述]
# 破坏性操作：把已有仓库的 main 替换为本地目录生成的单提交新版本。
# 前置：1) 用户已同意覆盖；2) 已运行 backup-remote-repo.sh 备份；3) 旧 SHA 必须等于当前远端 refs/heads/main。
# 只使用 --force-with-lease，禁止裸 --force。
set -u
FULL="$1"; DIR="$2"; OLD="$3"; MSG="$4"; DESC="${5:-}"
OWNER="${FULL%%/*}"; NAME="${FULL##*/}"
export GIT_TERMINAL_PROMPT=0
log() { echo "[$(date '+%H:%M:%S')] $*"; }

[ -f "$DIR/ezyZip.zip" ] || { log "MISSING_BUILD $DIR/ezyZip.zip"; exit 1; }
if [ -n "$(find "$DIR" -maxdepth 1 -type f ! -name 'ezyZip*' | head -n 1)" ]; then log "EXTRA_FILES_IN $DIR"; exit 1; fi
remote=$(git ls-remote "https://github.com/$FULL.git" refs/heads/main 2>/dev/null | awk '{print $1}')
[ "$remote" = "$OLD" ] || { log "REMOTE_HEAD_UNEXPECTED $FULL remote=${remote:-none} expected_old=$OLD（远端已变，中止）"; exit 1; }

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
git commit -q -m "$MSG" || { log "COMMIT_FAILED $FULL"; exit 1; }
sha=$(git rev-parse HEAD)

ok=0
for try in 1 2 3; do
  log "FORCE-PUSH(lease) $FULL try=$try sha=$sha old=$OLD git=$(du -sh .git | cut -f1)"
  if git push --force-with-lease="refs/heads/main:$OLD" -u origin main; then ok=1; break; fi
  remote=$(git ls-remote origin refs/heads/main 2>/dev/null | awk '{print $1}')
  if [ "$remote" = "$sha" ]; then ok=1; break; fi
  if [ "$remote" != "$OLD" ]; then log "REMOTE_HEAD_CHANGED $FULL remote=${remote:-none}"; exit 1; fi
  sleep 10
done
[ "$ok" -eq 1 ] || { log "PUSH_FAILED $FULL"; exit 1; }
remote=$(git ls-remote origin refs/heads/main 2>/dev/null | awk '{print $1}')
[ "$remote" = "$sha" ] || { log "REMOTE_SHA_MISMATCH $FULL local=$sha remote=$remote"; exit 1; }
if [ -n "$DESC" ] && command -v gh >/dev/null 2>&1; then gh repo edit "$FULL" --description "$DESC" >/dev/null 2>&1 || log "note: 仓库描述更新失败（不影响内容）"; fi
log "OVERWRITE_OK $FULL old=$OLD new=$sha chunks=$(find "$DIR" -maxdepth 1 -type f -name 'ezyZip*' | wc -l)"
rm -rf "$DIR/.git"