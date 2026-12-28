#!/usr/bin/env bash
# 用法: build-ezyzip.sh <输出目录> <安装包文件> [更多文件...]
# 在 <输出目录> 生成 ezyZip.z01..ezyZip.zip（每卷 23,438 KB），并做 7zz 测试、全量解压、SHA-256 与文件集合校验。
set -euo pipefail

if [ "$#" -lt 2 ]; then
  echo "用法: $0 <输出目录> <安装包文件> [更多文件...]" >&2
  exit 2
fi
OUT="$1"; shift

for tool in zip 7zz sha256sum; do
  command -v "$tool" >/dev/null 2>&1 || { echo "缺少命令: $tool（7zz 来自 7-Zip）" >&2; exit 1; }
done

FILES=()
for f in "$@"; do
  [ -f "$f" ] || { echo "MISSING_SOURCE $f" >&2; exit 1; }
  FILES+=("$(cd "$(dirname "$f")" && pwd)/$(basename "$f")")
done

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
rm -f "$OUT"/ezyZip.*

( cd "$OUT" && zip -0 -q -j -s 23438k ezyZip.zip "${FILES[@]}" )
[ -f "$OUT/ezyZip.zip" ] || { echo "NO_ARCHIVE" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
7zz t -y -bso0 -bsp0 "$OUT/ezyZip.zip" >/dev/null
7zz x -y -bso0 -bsp0 -o"$TMP" "$OUT/ezyZip.zip" >/dev/null

ok=1
want=""
for f in "${FILES[@]}"; do
  b="$(basename "$f")"
  want+="$b"$'\n'
  if [ ! -f "$TMP/$b" ]; then echo "EXTRACT_MISSING $b"; ok=0; continue; fi
  a="$(sha256sum "$TMP/$b" | awk '{print $1}')"
  s="$(sha256sum "$f" | awk '{print $1}')"
  if [ "$a" != "$s" ]; then echo "SHA_MISMATCH $b extracted=$a source=$s"; ok=0; fi
done
got="$(find "$TMP" -maxdepth 1 -type f -printf '%f\n' | sort)"
if [ "$got" != "$(printf '%s' "$want" | sort)" ]; then
  echo "FILE_SET_MISMATCH got=[$got]"
  ok=0
fi
[ "$ok" -eq 1 ] || exit 1

echo "VERIFY_OK chunks=$(find "$OUT" -maxdepth 1 -type f -name 'ezyZip*' | wc -l) bytes=$(du -sb "$OUT" | awk '{print $1}') files=$(for f in "${FILES[@]}"; do basename "$f"; done | tr '\n' ' ')"