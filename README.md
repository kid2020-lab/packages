# 桌面软件离线安装包 · 拆仓与上传手册（Playbook）

> 首次记录：2026-12-28；账号：`kid2020-lab`。
> 用途：下次用户说“照上次的手法 / 做同样的动作 / 再拆几个软件”，直接按本手册执行，不用重新摸索。

## 0. 一句话概括

把每个桌面软件的每个平台做成一个**独立公开仓库**：`main` 分支根目录**只放** `ezyZip.z01 … ezyZip.zip` 分卷。
流程：找官方安装包 → 下载并核对 SHA-256 → `zip` 拆成 ezyZip 分卷并自检 → 创建仓库并推送 → 逐仓库校验远端 → 真实 `git clone` 抽查解压。

## 1. 硬性规则（用户要求，不可变）

1. 命名：`<软件>-desktop-windows`、`<软件>-desktop-linux`。已用特例：`grok-build-{windows,linux}`、`minimax-code-{windows,linux}`、`kimicode-desktop-{windows,linux}`。
2. 仓库必须 **public**，默认分支 `main`，根目录**只允许** `ezyZip.z01 … ezyZip.zip`。
3. **不建 Release、不打 tag、不放 README、不放脚本、不放校验文件、不放 `.gitattributes`**。
4. 单个安装包 ≤ 100 MB 时可直接提交原文件；> 100 MB 必须用 ezyZip 分卷（GitHub 单文件上限 100 MB）。本次 8 个软件的实际安装包全部 > 100 MB，所以全部用分卷。
5. 分卷参数固定：`zip -0 -q -j -s 23438k ezyZip.zip <文件…>`，每卷 23,438 KB，最后一个是 `ezyZip.zip`。
6. 一个仓库有多个安装文件时（如 Codex Windows = `ChatGPT-x64.msix` + `ChatGPT-License.xml`）放进同一个分卷包，解压后同在根目录。
7. 不删除、不覆盖用户已有仓库。必须覆盖时：先用 `git bundle` 备份旧版，再 `git push --force-with-lease="refs/heads/main:<旧SHA>"`；禁止裸 `--force`。
8. 不泄露 token；`gh` 已登录 `kid2020-lab`（OAuth token，scopes：`gist`、`read:org`、`repo`、`workflow`，**没有 `delete_repo`**）。
9. 删除任何已有仓库前必须再次征得用户明确同意。

## 2. 环境与工具

- 需要：`7zz`（7-Zip，测试/解压）、`zip`（拆分卷）、`git`、`curl`、`python3`、`gh`（已登录）。
- 磁盘：全程预留 ≥ 15 GB（安装包原件约 4–5 GB + 全部分卷约 6 GB + 推送时临时 `.git` 最多 2–3 GB）。每推完一个仓库立即 `rm -rf split/<repo>/.git`。
- 下载目录约定：`downloads2/<app>/<platform>/<官方原始文件名>`；本地仓库目录：`split/<repo>/`；备份：`backup/`。
- 日志与脚本放 `/tmp/opencode/tools/`（临时），仓库的校验脚本用 `scripts/verify-repos.py`。

## 3. 步骤一：查版本、下载、核对 SHA-256

- 逐个软件找官方下载地址（Windows + Linux；没有 Linux 官方版的见下方特例），下载到 `downloads2/<app>/<platform>/`，保留原始文件名。
- 每个文件核对**官方公布的 SHA-256**；官方没给 SHA-256 的（如 ZCode、Codex、MiniMax Windows）自己算一遍并记录到日志，交付时写明“官方未提供校验值”。
- 记录元数据：
  - deb：`dpkg-deb -f x.deb Package Version Architecture`（必须含 amd64）。
  - Windows：EXE 看文件版本信息；MSIX 解出 `AppxManifest.xml` 看 Identity Name / Version。
- 已知特例（截至 2026-12-28）：
  - **Codex = ChatGPT 桌面应用（含 Codex）**：Windows 只有 MSIX（`OpenAI.Codex` 26.1218.6710.0）+ 必需的 `ChatGPT-License.xml`，没有独立 EXE/MSI，需管理员 `Add-AppxProvisionedPackage`；Linux（`chatgpt_amd64.deb` 26.1218.51550）只支持 Ubuntu 24.04/26.04、Debian 13、Fedora 43/44，不支持 Ubuntu 22.04。
  - **MiniMax Code**：官方只有 macOS/Windows；Linux 用社区重打包 `unfallenwill/minimax-code-linux`，仓库描述必须带 `community-repackaged`，交付说明必须注明“非官方社区包”。
  - **openhanako**：实际软件名 `HanaAgent`；Windows 安装包未签名。
  - **Magpie Linux**：产物是可直接执行的二进制，运行需 GTK 3 + WebKitGTK 4.1。
  - **ZCode**：官方无 SHA-256。
  - **Kimi Code**：沿用已有仓库 `kimicode-desktop-*`，升级版本时要覆盖旧仓库（走 5.3 备份 + lease 强推）。

## 4. 步骤二：生成 ezyZip 分卷并自检

对每个仓库一个目录执行（或直接跑 `scripts/build-ezyzip.sh <目录> <文件…>`）：

```bash
mkdir -p split/<repo> && cd split/<repo>
rm -f ezyZip.*
zip -0 -q -j -s 23438k ezyZip.zip /abs/path/<安装包> [/abs/path/<第二个文件> …]
7zz t ezyZip.zip                                   # 归档完整性
7zz x -y -o/tmp/verify-<repo> ezyZip.zip           # 全量解压
# 对每个文件：解压结果 SHA-256 == 原件 SHA-256；且解压目录文件集合 == 输入文件集合（basename）
rm -rf /tmp/verify-<repo>
```

- `-0` 不压缩（安装包本身已压缩，省时且保证字节一致）；`-j` 只存文件名；`-s 23438k` 拆分卷。
- 每个仓库必须看到 `VERIFY_OK` 才能进入上传。
- 批量脚本的整体退出码非 0 只代表“至少一个失败”，要按日志逐行找失败仓库，修好后单独重跑（见 `scripts/build-ezyzip.sh`），不要整批重来。

## 5. 步骤三：上传（三种情况）

通用 git 配置（卷文件压缩收益≈0，关压缩让 `git add`/push 快一个数量级）：

```bash
git init -q -b main
git config user.name "kid2020-lab"
git config user.email "kid2020-lab@users.noreply.github.com"
git config core.looseCompression 0
git config pack.compression 0
git config pack.window 0
git config pack.threads 2
git remote add origin "https://github.com/kid2020-lab/<repo>.git"
```

### 5.1 全新仓库（单提交）—— `scripts/push-new-repo.sh kid2020-lab/<repo> split/<repo> "<英文描述>"`

1. 本地必须有 `ezyZip.zip`。
2. `gh api repos/kid2020-lab/<repo>` 若存在则**拒绝**（不覆盖）。
3. 创建公开仓库（带限流重试，见第 6 节）。
4. 若仓库已存在但**完全为空**（`git ls-remote` 0 行，例如上次创建成功但推送失败）可认领；只要有任意 ref 就拒绝。
5. `git add -A && git commit -m "Add <repo> offline installer (ezyZip volumes)"`（或带版本号）。
6. `git push -u origin main`；失败最多重试 6 次（每次先查远端 main 是否已等于本地 SHA；HTTP 408/断连很常见，重试即可）。
7. 校验：`git ls-remote origin refs/heads/main` == 本地 `HEAD`，且 `git ls-remote --heads origin | wc -l` == 1。
8. `rm -rf split/<repo>/.git`，等 20 秒再处理下一个仓库（给创建接口留间隔）。

### 5.2 分卷很多的大仓库（如 Claude 109 / 93 个）—— `scripts/push-large-repo.sh kid2020-lab/<repo> split/<repo> 32`

- 每批 32 个文件：`git add -- <一批> && git commit -m "Add <repo> ezyZip volumes (batch i/N)" && git push -u origin main`。
- 每次 push 失败等 12–15 秒重试，最多 4–6 次；重试前先比对远端 SHA（若已等于本地 SHA 说明上一次其实成功）。
- 结束校验：远端 main == 本地 HEAD，且 `git ls-remote --heads origin` 只有 1 行。
  - **坑**：`git ls-remote origin`（不带 `--heads`）会同时列出 `HEAD` 和 `refs/heads/main` 两行，别把它当“远端有异常引用”。
- 本次 Claude：Windows 109 文件 / 4 批 / 约 2.6 GB；Linux 93 文件 / 3 批 / 约 2.2 GB。单批 32 个卷一次 push 约 600–800 MB，约 20–40 秒。

### 5.3 覆盖已有仓库（破坏性，必须先备份）—— `scripts/backup-remote-repo.sh` + `scripts/overwrite-repo.sh`

1. 先问用户 / 确认已有授权；`git ls-remote https://github.com/kid2020-lab/<repo>.git refs/heads/main` 记下旧 SHA。
2. 备份：
   ```bash
   git clone --mirror https://github.com/kid2020-lab/<repo>.git /tmp/backup-<repo>.git
   git -C /tmp/backup-<repo>.git bundle create backup/<repo>-<旧版本>.bundle --all
   git bundle verify backup/<repo>-<旧版本>.bundle
   rm -rf /tmp/backup-<repo>.git
   ```
3. 本地按 5.1 重建单提交新版本（`git commit -m "Update <repo> to <新版本> (ezyZip volumes)"`）。
4. `git push --force-with-lease="refs/heads/main:<旧SHA>" -u origin main`；若远端已不是旧 SHA 立刻中止排查；最多重试 3 次。
5. `gh repo edit kid2020-lab/<repo> --description "<新描述>"`，校验远端 SHA，删 `.git`。
6. 本次实例：Kimi Code 1.8.0 → 1.8.1，旧 SHA windows `6f40493e…`、linux `c895f443…`，备份在 `backup/kimicode-desktop-{windows,linux}-1.8.0.bundle`（约 257 MB）。

## 6. GitHub 创建仓库限流（每次批量建仓都会遇到）

- 症状一：`gh repo create` 返回 `GraphQL: You have created too many repositories, too quickly. Please try again later. (createRepository)`。
- 症状二：REST `POST /user/repos` 返回 HTTP 403 `You have exceeded a secondary rate limit and have been temporarily blocked from content creation.`；**没有 `Retry-After`**，核心 API 配额仍充足（约 4975/5000），与核心限流无关。
- 实测（2026-12-28）：连续建了 13 个仓库后从 16:02:56 开始被锁，**约 33 分钟后（16:35:38）自动解除**；解除后连续建 8 个都成功。被锁期间 `git push` 到已有仓库完全正常。
- 正确做法（`scripts/push-new-repo.sh` 已实现）：
  - 串行创建，每成功一个后等 20 秒；
  - 失败退避：初始 90 秒，每次 +30 秒，封顶 300 秒，单个仓库最多 40 次尝试（约 3 小时）；
  - 不要因为一次失败就并发猛刷；不要高频手动探测。
- 一次批量超过 ~10 个新仓库时，直接把脚本放后台（`setsid nohup bash -c '…; echo $? > x.exit' &`）并轮询日志/退出码，不要把会话卡在长 `sleep` 上。

## 7. 步骤四：校验（每次必做）

1. **全量校验脚本**：`scripts/verify-repos.py kid2020-lab scripts/repos.tsv`
   逐仓库检查：存在且 public、默认分支 `main`、远端 recursive tree 的文件集合与大小和本地 `split/<repo>/` 完全一致、无任何非 `ezyZip*` 文件、Releases 数 0、Tags 数 0；全部通过输出 `ALL_OK`。
2. **raw 抽查**：`curl -sL https://raw.githubusercontent.com/kid2020-lab/<repo>/main/ezyZip.zip` 与本地 `split/<repo>/ezyZip.zip` 比 SHA-256（至少抽查若干，本次 20 个全做了）。
3. **真实 clone 抽查**：`git clone --depth 1` 一个仓库 → `7zz t ezyZip.zip` → `7zz x` → 解压产物 SHA-256 与官方值比对。
   本次抽了 `opencode-desktop-windows`、`kimicode-desktop-linux`（1.8.1），以及最大的 `codex-desktop-windows`（855 MB，确认解出 `ChatGPT-x64.msix` 与 `ChatGPT-License.xml` 且 SHA 与原件一致）。
4. 清理：`rm -rf split/*/.git /tmp/clone-*`；检查 `find split -maxdepth 2 -name .git` 为空。

## 8. 步骤五：交付说明（给用户的中文总结要点）

- 表格列出 20 个仓库（软件、版本、Windows 仓库链接、Linux 仓库链接、分卷数）。
- 解压方式：拿齐 `ezyZip.z01 … ezyZip.zip`（同一目录，**不能只下 `ezyZip.zip`**）→ `7zz x ezyZip.zip -o<目录>`；Windows 用 7-Zip 右键 `ezyZip.zip` 解压。
- 逐个写出特例与风险：Codex 的 MSIX/License/系统要求、MiniMax Linux 社区包、ZCode 无官方 SHA、openhanako 未签名、Magpie Linux 依赖、Kimi 备份位置。
- 如涉及旧仓库，问清是否删除（当前 token 无 `delete_repo`，删仓库需要用户授权，见第 9 节）。

## 9. 删除 / 重建 GitHub 仓库

- 当前 `gh` 登录的 token **没有 `delete_repo` scope**：`gh repo delete` 会报 `HTTP 403: Must have admin rights to Repository` / `This API operation needs the "delete_repo" scope`。
- 要真正删除仓库：需要用户执行 `gh auth refresh -h github.com -s delete_repo` 并在浏览器里批准一次性代码（或用户自己在网页上删除），之后 `gh repo delete kid2020-lab/<repo> --yes`。
- 没有 `delete_repo` 时，想让旧仓库“清空并改放别的内容”，可用**孤立分支替换**法（不动仓库本体）：
  ```bash
  cd <staging-dir>            # 只放想保留的新内容
  git init -q -b main && git config user.name kid2020-lab && git config user.email kid2020-lab@users.noreply.github.com
  git add -A && git commit -m "…"
  git remote add origin https://github.com/kid2020-lab/<repo>.git
  git push --force-with-lease="refs/heads/main:<旧SHA>" origin main
  ```
  因为新提交没有父提交，`main` 上不再包含任何旧文件；旧 commit/blob 变成不可达对象，GitHub 之后会垃圾回收（仓库的 `size` 字段可能滞后一段时间）。推送前确认本地有旧仓库完整备份（`git clone --mirror` 或本地完整 clone）。
- 删除仓库后若同名重建，注意可能再次触发第 6 节的新建限流。

## 10. 本次结果存档（2026-12-28）

- 20 个仓库全部 `OK`（public、main、仅 ezyZip 分卷、无 Release/tag），远端 raw `ezyZip.zip` SHA-256 与本地全部一致。
- 明细见 `repos.tsv`（仓库名、软件、版本、平台、分卷数、head SHA）。
- 旧的 `kid2020-lab/packages`（原 Claude/Grok 早期 ezyZip 分卷大杂烩，224 blobs）在用户同意后被替换为本手册仓库；旧内容本地完整副本保留在项目 `repo/` 目录（`01562bd`）。

## 11. 仓库结构

```
README.md                     ← 本手册
repos.tsv                     ← 20 个仓库清单（verify-repos.py 的输入）
scripts/build-ezyzip.sh       ← 生成分卷 + 自检
scripts/push-new-repo.sh      ← 新建公开仓库并推送（含限流退避）
scripts/push-large-repo.sh    ← 大仓库分批推送
scripts/backup-remote-repo.sh ← 远端仓库 bundle 备份
scripts/overwrite-repo.sh     ← 备份后的 force-with-lease 覆盖
scripts/verify-repos.py       ← 远端仓库全量校验
```