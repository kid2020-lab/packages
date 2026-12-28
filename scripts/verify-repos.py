#!/usr/bin/env python3
"""远端仓库全量校验。

用法: verify-repos.py <owner> <manifest.tsv>
manifest.tsv 每行（TAB 分隔）: repo  app  version  platform  chunks  head  local_dir
  - repo: 仓库名；local_dir: 本地分卷目录（相对路径按当前目录解析）
  - chunks / head 可为空；填了就会和远端比对（head 不一致只提示，不算失败；chunks 不一致算失败）
检查项: 仓库存在且 public、默认分支 main、远端 main 文件树与 local_dir 中 ezyZip* 文件集合和大小一致、
        根目录没有非 ezyZip* 文件、Releases 数 0、Tags 数 0。全部通过输出 ALL_OK。
依赖: gh（已登录，能读公开仓库即可）、git。
"""
import json
import os
import subprocess
import sys


def run(cmd, timeout=90):
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    return p.returncode, p.stdout.strip(), p.stderr.strip()


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(2)
    owner, manifest = sys.argv[1], sys.argv[2]
    all_ok = True
    total = 0
    with open(manifest, encoding="utf-8") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if not line or line.startswith("#") or line.startswith("repo\t"):
                continue
            cols = line.split("\t")
            repo, local_dir = cols[0], cols[-1]
            want_chunks = cols[4] if len(cols) > 4 else ""
            want_head = cols[5] if len(cols) > 5 else ""
            total += 1
            problems = []
            local = {}
            if os.path.isdir(local_dir):
                for fn in os.listdir(local_dir):
                    p = os.path.join(local_dir, fn)
                    if fn.startswith("ezyZip") and os.path.isfile(p):
                        local[fn] = os.path.getsize(p)
            else:
                problems.append(f"local_dir_missing={local_dir}")

            rc, out, err = run(["gh", "api", f"repos/{owner}/{repo}"])
            if rc != 0:
                print(f"{repo}: MISSING_OR_ERROR ({(err or out).splitlines()[0][:90]})")
                all_ok = False
                continue
            info = json.loads(out)
            if info.get("private") is not False:
                problems.append("not_public")
            if info.get("default_branch") != "main":
                problems.append(f"default_branch={info.get('default_branch')}")

            rc, out, err = run(["gh", "api", f"repos/{owner}/{repo}/git/trees/main?recursive=1"])
            if rc != 0:
                print(f"{repo}: NO_MAIN_TREE ({(err or out).splitlines()[0][:90]})")
                all_ok = False
                continue
            tree = json.loads(out)
            remote = {e["path"]: e.get("size") for e in tree.get("tree", []) if e.get("type") == "blob"}
            extra = sorted(k for k in remote if not k.startswith("ezyZip"))
            if extra:
                problems.append(f"extra_files={extra[:5]}")
            if set(remote) != set(local):
                problems.append(f"file_set_mismatch remote={len(remote)} local={len(local)}")
            else:
                bad = [k for k in local if remote.get(k) != local[k]]
                if bad:
                    problems.append(f"size_mismatch={bad[:3]}")
            if want_chunks and str(len(remote)) != want_chunks:
                problems.append(f"chunks_remote={len(remote)} expected={want_chunks}")

            _, rel, _ = run(["gh", "api", f"repos/{owner}/{repo}/releases", "--jq", "length"])
            _, tags, _ = run(["gh", "api", f"repos/{owner}/{repo}/tags", "--jq", "length"])
            if rel.strip() != "0":
                problems.append(f"releases={rel.strip()}")
            if tags.strip() != "0":
                problems.append(f"tags={tags.strip()}")

            rc, out, _ = run(["git", "ls-remote", f"https://github.com/{owner}/{repo}.git", "refs/heads/main"])
            head = out.split()[0] if out.strip() else "none"
            note = ""
            if want_head and not head.startswith(want_head):
                note = f" head_changed={head[:10]}(recorded {want_head[:10]})"

            status = "OK" if not problems else "CHECK"
            if problems:
                all_ok = False
            print(f"{repo}: {status} files={len(remote)} bytes={sum(v or 0 for v in remote.values())} head={head[:10]} "
                  f"vis={'public' if not info.get('private') else 'private'} releases={rel.strip()} tags={tags.strip()}{note}"
                  + (f" problems={problems}" if problems else ""))
    print("ALL_OK" if all_ok else "SOME_NOT_READY")
    sys.exit(0 if all_ok else 1)


if __name__ == "__main__":
    main()