---
AIGC:
    Label: "1"
    ContentProducer: 001191440300708461136T1XGW3
    ProduceID: f5ae09d4d475069efffcdec8128d5e57_5d255ee205d911f292fc5254008d8a86
    ReservedCode1: DSBXCP6v6S7o+r4KJbjoQv3vmi/vdgzSK3/HezSWINlBXkMnBZziw9ALEsGwRrPgu+urEOngDELSHaDjNDCekqgZynv62LNwJIlAHtrHC4LLh5K8P36rCEFVSQXrqK5B6jVq1aJPSZmf06Sgp7I4wu1ngs004PeGlgaxNLrgEm+dxVIBQXxm3XouYTs=
    ContentPropagator: 001191440300708461136T1XGW3
    PropagateID: f5ae09d4d475069efffcdec8128d5e57_5d255ee205d911f292fc5254008d8a86
    ReservedCode2: DSBXCP6v6S7o+r4KJbjoQv3vmi/vdgzSK3/HezSWINlBXkMnBZziw9ALEsGwRrPgu+urEOngDELSHaDjNDCekqgZynv62LNwJIlAHtrHC4LLh5K8P36rCEFVSQXrqK5B6jVq1aJPSZmf06Sgp7I4wu1ngs004PeGlgaxNLrgEm+dxVIBQXxm3XouYTs=
---



# 在黑苹果 / Mac 上构建君宝AI IPA

本文档覆盖从 Windows 到 macOS 的完整落地流程。全程不需要 Apple 开发者账号，不需要签名证书。

---

## 零、30 秒自检（进 macOS 后第一件事）

打开「终端」，依次执行下面三条，结果决定你能不能继续：

```bash
xcodebuild -version
```
- 输出 `Xcode 14.3.1` 或 `Xcode 15.2` 之类 → 正常（macOS 13 的上限就这两档，见第二节）
- 输出 `xcode-select: error: tool 'xcodebuild' requires Xcode` → **Xcode 没装或没选对**，看第二节

```bash
xcrun --sdk iphoneos --show-sdk-version
```
- 输出一个版本号（如 `17.5`）→ iOS SDK 就绪
- 报错 → Xcode 不完整

```bash
sysctl -n hw.memsize | awk '{print $1/1073741824" GB"}'
```
- 8 GB 的话后面构建一定要用 `JOBS=3` 或更低

---

## 零·五、需要下载的版本清单（速查）

**只有 Xcode 需要你自己下；其余全部由脚本自动搞定。**

| 组件 | 版本 | 谁负责 |
|---|---|---|
| **Xcode** | 13.0–13.4 → **14.3.1**；13.5–13.6 → **15.2** | **你手动下载安装**（见第二节） |
| iOS SDK | 随 Xcode 附带（16.4 / 17.2） | 不用单独下 |
| CMake | 3.29.6（官方通用二进制） | 脚本自动下载到 `build/tools` |
| XcodeGen | 2.43.0（官方二进制） | 脚本自动下载到 `build/tools` |
| llama.cpp | **b6123**（已固定，2025-08-09） | 脚本自动 clone |
| Qwen2.5-1.5B-Instruct | Q4_K_M，1.04 GB | 脚本自动下载（含镜像回退） |

> llama.cpp 已从 `master` 改为固定 `b6123`。上游现已是 v1.x 语义化版本，`master` 会要求更新的 CMake 与 C++ 标准，在 macOS 13 + Xcode 14.3.1 上大概率编译失败。**不要改回 master。**

---

## 一、把工程传到 macOS

### 情况 A：同一台电脑装的双系统（你现在的情况）

**最快：U 盘。** 在 Windows 里把
`...\output\JunbaoAI-ios-source.zip`
拷进 U 盘（exFAT 格式），重启进 macOS 后从 U 盘拖到桌面解压即可。

**没有 U 盘就用终端。** macOS 能只读访问 NTFS 分区，打开「终端」整段粘贴执行：

```bash
SRC="/Users/zoom/AppData/Roaming/Tencent/Marvis/User/oAN1i2S_MR52nKKtSAacVaqFwzek/workspace/conv_9ddac9b0f5f340038d6cf7460e570556/output/JunbaoAI-ios-source.zip"
for v in /Volumes/*; do
  if [ -f "$v$SRC" ]; then
    cp "$v$SRC" ~/Desktop/ && echo "已复制到桌面"
    break
  fi
done
cd ~/Desktop && unzip -q JunbaoAI-ios-source.zip -d JunbaoAI && echo "已解压到 ~/Desktop/JunbaoAI"
```

看到最后一行提示就说明工程已在桌面。若循环结束后什么都没输出，说明 Windows 分区没挂载，用 U 盘。

### 情况 B：另一台机器上跑的黑苹果

U 盘（exFAT）、网盘、或隔空投送均可。传到桌面后解压，得到 `JunbaoAI` 文件夹。

---

## 二、按 macOS 版本选 Xcode（关键，决定能不能装）

Xcode 能装哪一版由 macOS 版本卡死。**App Store 只提供最新版，装旧版必须去 Apple 开发者下载页。**

| macOS | 可装最高 Xcode | 获取方式 |
|---|---|---|
| 13.0 – 13.4 Ventura | **Xcode 14.3.1**（要求 13.0+） | 开发者下载页 |
| 13.5 – 13.6 Ventura | **Xcode 15.2**（要求 13.5+） | App Store 或下载页 |
| 14.x Sonoma | Xcode 16.2 | App Store |
| 15.x Sequoia | Xcode 16.3 及以上 | App Store |

先确认自己的小版本：
```bash
sw_vers -productVersion
```
- 输出 `13.5` 及以上 → 可装 Xcode 15.2，App Store 直接装。
- 输出 `13.0` ~ `13.4` → 只能装 Xcode 14.3.1。App Store 装不了旧版，必须手动下载：
  1. 浏览器打开 https://developer.apple.com/download/all/
  2. 用 Apple ID 登录（免费账号即可，不需要付费开发者会员）
  3. 搜索 `Xcode 14.3.1`，下载 `.xip`（约 7.7 GB）
  4. 双击解压出 `Xcode.app`，拖进 `/Applications`
  5. 磁盘至少预留 40 GB（下载 7.7 GB + 解压约 15 GB + 编译缓存）

**两个版本都能编出本工程的 IPA**：Xcode 14.3.1 自带 iOS 16.4 SDK，Xcode 15.2 自带 iOS 17.2 SDK，都能把 Deployment Target 设为 iOS 14.7 并只产出 arm64 真机包。工程未使用 iOS 15+ 才有的 SwiftUI API，不依赖新 SDK。

1. 按上表装好 Xcode（App Store 下载，或从开发者下载页取 `.xip` 解压后拖入 `/Applications`）
2. 安装完成后，终端执行：

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -license accept
xcodebuild -runFirstLaunch
```

3. 验证：

```bash
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
```

第二条命令必须输出一个 iOS SDK 版本号（如 `17.5`）。如果报 `SDK "iphoneos" cannot be located`，说明 Xcode 没装完整，或 `xcode-select` 还指向 Command Line Tools。

> 黑苹果注意：Xcode 需要可用的图形加速。如果你的核显（UHD 620）没做 framebuffer 补丁、或只有 MX150 独显在起作用（NVIDIA 现代显卡在黑苹果下无驱动），Xcode 可能无法正常启动。这种情况请先修好核显加速再继续。

---

## 三、一键构建

终端执行：

```bash
cd ~/Desktop/JunbaoAI
chmod +x Scripts/*.sh Scripts/*.command
./Scripts/build_on_mac.command
```

也可以在访达里直接**双击** `Scripts/build_on_mac.command`。

脚本会自动完成：环境自检 → 安装 cmake / xcodegen → 编译 llama.cpp → 下载 1.04 GB 模型 → 生成 Xcode 工程 → 编译 App → 打包 IPA。

**8 GB 内存的机器**建议限制并行度，避免编译期内存耗尽：

```bash
JOBS=3 ./Scripts/build_on_mac.command
```

**总耗时**：约 30~50 分钟（编译 10~25 分钟，模型下载取决于网速）。

**产物**：`build/JunbaoAI.ipa`，约 1.03 GB。脚本结束时会自动在访达里选中它。

---

## 四、安装到 iPhone 11（iOS 14.7）

### 路径 1：TrollStore（推荐，永久签名，不会过期）

iOS 14.7 在 TrollStore 支持范围（14.0~18.5）内，装上后 ipa 永久有效，不用每 7 天续签。

1. 如果手机还没装 TrollStore：用 AltStore 或 Sideloadly 侧载 TrollStore 安装器，按提示完成 TrollStore 本体安装
2. 把 `JunbaoAI.ipa` 传到手机（数据线 / 隔空投送 / 网盘均可）
3. 打开 TrollStore → 底部 `+` → 选择该 ipa → 安装
4. 首次打开君宝AI，会把权重从 App 包内解压到沙盒（约 1~2 分钟），之后即可完全离线对话

### 路径 2：AltStore / Sideloadly（免费 Apple ID 自签）

不需要装 TrollStore，但**每 7 天要用电脑重签一次**，过期后 App 打不开，且本地会话数据可能受影响。不推荐长期使用。

---

## 五、常见错误对照表

| 报错 | 原因 | 处理 |
|---|---|---|
| `bad interpreter: /usr/bin/env: bash^M` | 脚本被转成了 Windows 换行 | 仓库内已是 LF；若自行编辑过，执行 `dos2unix Scripts/*.sh` |
| `SDK "iphoneos" cannot be located` | Xcode 未完整安装或 xcode-select 指向错误 | 重做第二步 |
| `clang: error: invalid version number in '14.7'` | Xcode 过旧 | 升级到 Xcode 14.3.1 或更高 |
| 装 Xcode 时提示需要 `macOS 13.5 or later`，或双击 `.xip` 无法展开 | 系统小版本低于该 Xcode 要求 | 升到 13.5+，或改装 Xcode 14.3.1（支持 13.0+） |
| `brew: your OS X is too old` / brew 直接拒绝安装 | Homebrew 已停止支持当前 macOS | 脚本已内置官方二进制兜底；也可手动装 CMake 与 XcodeGen 后重跑 |
| Xcode 启动即闪退、界面全黑 | 黑苹果核显 Metal 不可用 | 先修 UHD 620 framebuffer / Metal，Xcode 无法在纯软件渲染下运行 |
| Metal / metallib 相关编译错误 | 黑苹果 Metal 工具链异常 | `GGML_METAL=OFF JOBS=3 ./Scripts/build_on_mac.command`（App 退化为 CPU 推理，较慢但可用） |
| 编译中途进程被杀、无报错退出 | 内存不足 | `JOBS=2 ./Scripts/build_on_mac.command` |
| 模型下载超时 | 国内直连 HuggingFace 不稳定 | 脚本已内置镜像回退；仍失败时重跑，会断点续传 |
| IPA 打包阶段提示「包内没有 .gguf」 | 模型没下载成功 | 先单独跑 `Scripts/download_model.sh` |
| 装到手机后打开闪退 | 未签名 ipa 用普通方式安装 | 必须走 TrollStore，或用工具签名后再装 |

---

## 六、关于智能水平的一句话说明

君宝AI 内嵌的是 Qwen2.5-1.5B-Instruct 的 Q4 量化权重，在 iPhone 11 的 A13 上纯本地推理，速度大约 5~12 token/s。它能完成日常问答、文本润色、简单推理和中文对话，但**无法达到云端大模型（包括我）的智力水平**——写复杂代码、长链路逻辑推理会明显吃力。这是「完全离线、不调用任何外部 AI」这一约束下的必然代价。
*（内容由AI生成，仅供参考）*
*（内容由AI生成，仅供参考）*
