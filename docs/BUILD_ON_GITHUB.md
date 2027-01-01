# 用 GitHub Actions 编译君宝AI（Windows 全程可操作，不需要 Mac）

本仓库自带 `.github/workflows/build-ios.yml`，会在 GitHub 提供的 macOS 云机器上完成：
装 XcodeGen → 编译 llama.cpp 静态 XCFramework → 下载 Qwen2.5-1.5B 权重 → 生成 Xcode 工程
→ `xcodebuild` 未签名构建 → 打包 `JunbaoAI.ipa` → 上传为 Artifact。

---

## 一、前置条件

| 项目 | 要求 |
| --- | --- |
| GitHub 账号 | 免费账号即可 |
| Apple 开发者账号 | **不需要** |
| 签名证书 / 描述文件 | **不需要**（产物是未签名 IPA） |
| 仓库可见性 | 建议 **Public**（公开仓库 macOS runner 免费不限量） |
| 私有仓库注意 | macOS runner 按 **10 倍**扣分钟；免费额度 2000 分钟/月 ≈ 仅够 3~4 次构建 |

构建单次耗时约 **25~40 分钟**，产物 `JunbaoAI.ipa` 约 **1.0~1.1 GB**。

---

## 二、把代码传上 GitHub

### 方式 A：网页上传（不装任何软件）

1. GitHub 右上角 `+` → **New repository**，名字例如 `junbao-ai`，
   **不要**勾选 Add README / .gitignore / license，创建空仓库。
2. 把 `JunbaoAI-ios-source.zip` 解压，得到含 `JunbaoAI/`、`Scripts/`、`project.yml`、
   `.github/` 等的目录。
3. 仓库页 → **Add file** → **Upload files** → 把解压目录里的**全部内容**拖进去 → Commit。
4. ⚠️ 关键检查：浏览器拖拽**可能漏掉 `.github` 这种以点开头的隐藏目录**。
   上传后刷新仓库首页，确认能看到 `.github/workflows/build-ios.yml`；
   如果没有，用 **Add file → Create new file**，文件名填
   `.github/workflows/build-ios.yml`（斜杠会自动建目录），把工作流内容整段粘进去提交。

### 方式 B：命令行上传（更稳，推荐）

先装 Git for Windows（自带 Git Bash）。在解压后的目录里执行：

```bash
git init
git add -A
git commit -m "init: 君宝AI iOS 工程"
git branch -M main
git remote add origin https://github.com/<你的用户名>/junbao-ai.git
git push -u origin main
```

推送需要认证。最省事的方式是装 GitHub CLI 后 `gh auth login` 走网页授权
（不必手动去设置里造 Token）：

```bash
winget install --id GitHub.cli
gh auth login          # 选 GitHub.com → HTTPS → Login with a web browser
gh repo create junbao-ai --public --source=. --push
```

仓库里的 `.gitignore` 已排除 `.gguf`、`.build/`、`build/`、`Frameworks/llama.xcframework/`，
所以 1GB 权重不会进仓库，放心 `git add -A`。

---

## 三、触发构建

**手动触发（推荐）**：仓库页 → **Actions** → 左侧 **Build Unsigned IPA** →
右侧 **Run workflow** → Branch 选 `main`，`llama_ref` 保持默认 **b6123** → **Run workflow**。

**自动触发**：往 `main`/`master` 推送非 `.md` 改动会自动跑一次。
如果只想省额度、不想每次推代码都编译，可以把 `.github/workflows/build-ios.yml` 里
`push:` 那一段删掉。

日志里可以按步骤看进度，重点看：
- `释放磁盘空间` —— 清理后可用空间应在 30GB 以上
- `构建 llama.xcframework` —— 会打印实际 commit，应接近 `79c1160`
- `下载 Qwen2.5-1.5B-Instruct Q4_K_M 权重` —— 应打印约 1117320736 字节且文件头是 `GGUF`
- `产物信息` —— 打印 IPA 体积与内部结构

---

## 四、下载产物

该次运行页面最下方 **Artifacts** → 点 **JunbaoAI-unsigned-ipa** 下载 zip（约 1GB）
→ 解压得到 `JunbaoAI.ipa`。Artifact 保留 7 天，过期需重跑。

---

## 五、装到 iPhone 11 / iOS 14.7

IPA **完全未签名**，不能直接双击装。iOS 14.7 在 TrollStore 支持范围内，推荐永久签名：

1. 手机上准备 **TrollStore**（iOS 14.0–18.5、arm64 设备可用）。
2. 把 `JunbaoAI.ipa` 传到手机（AirDrop / 微信文件传输 / iCloud 均可）。
3. TrollStore → 右下角 `+` → 选中 IPA → Install。
4. 桌面出现「君宝AI」，首次打开会释放模型（约 1GB 空间占用）。

备选：Sideloadly / AltStore，需要 Apple ID 自签，**每 7 天要重签一次**，长期用不推荐。

---

## 六、常见失败与处理

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `No space left on device` | macOS runner 可用磁盘仅约 14GB | 工作流已内置清理其它 Xcode 版本；若仍爆，把 llama.cpp 的 `JOBS` 降到 2 减少中间文件，或改用 `macos-14` 大磁盘 runner（付费） |
| `无法克隆 llama.cpp 的 'xxx'` | `llama_ref` 写错或 tag 被删 | 保持默认 `b6123`，不要填 `master` |
| 编译 llama 报 C++ 标准/CMake 版本错误 | 误用了 master（上游已进 v1.x） | 同上，确认 `LLAMA_CPP_REF=b6123` |
| 权重下载失败 | HuggingFace 偶发 5xx | 脚本已自动回退 `hf-mirror.com`；连续失败就重跑一次（会命中缓存） |
| 打包时报「App 包内没有 .gguf 权重」 | 权重下载步骤被跳过 | 检查 `Actions → Caches` 里 `gguf-...-v1` 是否存了坏文件，删掉缓存重跑 |
| `xcodebuild: error: Signing ... requires a development team` | 签名参数没被覆盖 | 确认工作流里 `CODE_SIGNING_ALLOWED=NO` 未被改动 |
| 上传 artifact 失败 | 单文件过大或空间不足 | IPA 约 1GB，v4 单件上限 10GB，正常不会触发；多半是前一步磁盘已满 |

---

## 七、与本地黑苹果路径的关系

`Scripts/build_on_mac.command` 是给**本机 macOS/黑苹果**用的（含 macOS 版本自检、
Xcode 版本对应、Homebrew 兜底）。GitHub 上不需要它，云 runner 自带 Xcode 与 CMake，
工作流直接调用 `Scripts/build_llama_xcframework.sh`、`Scripts/download_model.sh`、
`Scripts/package_ipa.sh` 三个脚本。两条路径共用同一份 `project.yml` 与源码。