---
AIGC:
    Label: "1"
    ContentProducer: 001191440300708461136T1XGW3
    ProduceID: f5ae09d4d475069efffcdec8128d5e57_b6a9583105d711f2b8f452540038ca45
    ReservedCode1: RDlNUWoWIAZwhgz7a9hrnU0QRCFWCGJVSh+l6sfR/PdXTHsriA7/qSoQuNpoKqI/AJJ5sapEbrvGFEXAPTxqOJI1nrlbki3o/qcaZKBgfJglHsfzcQfJvPpmlwouA6551FP6/OfofHdh26f67LatA9JEz0fFW10v2nOl6r/6O2mOOWvw5vpjg3g0myM=
    ContentPropagator: 001191440300708461136T1XGW3
    PropagateID: f5ae09d4d475069efffcdec8128d5e57_b6a9583105d711f2b8f452540038ca45
    ReservedCode2: RDlNUWoWIAZwhgz7a9hrnU0QRCFWCGJVSh+l6sfR/PdXTHsriA7/qSoQuNpoKqI/AJJ5sapEbrvGFEXAPTxqOJI1nrlbki3o/qcaZKBgfJglHsfzcQfJvPpmlwouA6551FP6/OfofHdh26f67LatA9JEz0fFW10v2nOl6r/6O2mOOWvw5vpjg3g0myM=
---

# 君宝AI（JunbaoAI）

一款**完全离线**的 iOS 本地大模型聊天 App：SwiftUI 界面 + llama.cpp 端侧推理引擎，
把 **Qwen2.5-1.5B-Instruct（Q4_K_M，约 1.0 GB）** 直接打进 App 包里，
在 iPhone 上本地推理、本地保存会话，**运行期不发起任何网络请求，不依赖任何云端 AI 服务**。

- Bundle ID：`com.junbao.ai`
- 部署目标：**iOS 14.7**（已针对 iPhone 11 / A13 优化，仅 arm64）
- 产物：**未签名 `.ipa`**，可通过 TrollStore / AltStore / Sideloadly 安装
- 构建环境：**不需要 Mac**，全部在 GitHub Actions 的 macOS runner 上完成

> 关键约束：模型文件约 1 GB，App 包本身约 1.0 GB；首次启动会把权重从 App 包拷贝到沙盒
> `Documents/Models/`，因此装机后设备上会占用约 2 GB 空间（包 1 GB + 沙盒副本 1 GB）。

---

## 一、功能清单

| 模块 | 说明 |
| --- | --- |
| 对话界面 | 气泡式聊天流，助手回复**逐字流式输出**（按 UTF-8 完整字符下发，不会出现半个汉字） |
| 会话管理 | 多会话列表、新建、重命名、删除（含左滑删除）、更新时间排序 |
| 本地持久化 | 每个会话单独一个 JSON 文件存放在 `Documents/Conversations/`，冷启动自动恢复 |
| 生成控制 | 生成中可**停止生成**（已生成内容保留入库），生成中禁止重复发送 |
| 会话清空 | 一键清空当前会话消息（二次确认），不影响其他会话 |
| 设置页 | 上下文长度（1024/2048/3072/4096）、温度、top-p、top-k、重复惩罚、单轮最大生成、系统提示词、Metal 加速开关，可保存并重新加载模型 |
| 关于页 | 版本、设备与系统信息、模型信息、包内/沙盒权重体积、隐私声明 |
| 状态反馈 | 首页模型状态卡（拷贝进度、加载状态、Metal 状态）、生成速度徽章（tok/s） |

---

## 二、目录结构

```
JunbaoAI/
├── project.yml                        # XcodeGen 工程描述（仓库内不保存 pbxproj）
├── .gitignore
├── README.md
├── .github/
│   └── workflows/
│       └── build-ios.yml              # macOS runner：编译引擎 → 下载权重 → 打包未签名 ipa
├── Scripts/
│   ├── build_llama_xcframework.sh     # 构建 llama.xcframework（ios-arm64 静态库）
│   ├── download_model.sh              # 下载 Qwen2.5-1.5B-Instruct Q4_K_M gguf
│   └── package_ipa.sh                 # 手工组装 Payload 生成未签名 ipa
├── Frameworks/                        # 构建期生成 llama.xcframework（不提交）
├── JunbaoAI/
│   ├── App/
│   │   └── JunbaoAIApp.swift          # @main 入口 + 根视图
│   ├── Engine/
│   │   ├── JunbaoAI-Bridging-Header.h # Swift ↔ ObjC++ 桥接头
│   │   ├── LlamaBridge.h              # 引擎对外 ObjC 接口
│   │   ├── LlamaBridge.mm             # llama.cpp 调用实现（C++17 / ObjC++）
│   │   ├── LlamaEngine.swift          # 引擎封装：加载、流式生成、取消、降级重试
│   │   ├── ModelInstaller.swift       # 首启动把 bundle 权重拷贝到沙盒
│   │   ├── PromptBuilder.swift        # ChatML 模板 + 历史裁剪
│   │   └── EngineTypes.swift          # 配置/统计/错误类型
│   ├── Model/
│   │   ├── ChatMessage.swift
│   │   └── Conversation.swift
│   ├── Store/
│   │   ├── ConversationStore.swift    # 会话 JSON 持久化
│   │   └── SettingsStore.swift        # 参数持久化（UserDefaults）
│   ├── UI/
│   │   ├── ConversationListScreen.swift
│   │   ├── ChatScreen.swift
│   │   ├── MessageBubbleView.swift
│   │   ├── GrowingTextView.swift
│   │   ├── SettingsScreen.swift
│   │   ├── AboutScreen.swift
│   │   └── Theme.swift
│   ├── Support/
│   │   ├── AppState.swift             # 全局状态与业务流程编排
│   │   └── Info.plist
│   └── Resources/
│       ├── Assets.xcassets            # AppIcon / AccentColor / LaunchBackground
│       └── Model/                     # 构建期放入 *.gguf（不提交）
└── build/                             # 构建输出（CI 生成，不提交）
```

---

## 三、技术架构

```
SwiftUI 视图层
   │  @Published 状态 / 绑定
AppState（业务流程：发消息、流式回填、停止、清空、重载）
   │
ConversationStore / SettingsStore（本地持久化，无网络）
   │
LlamaEngine（串行队列、后台线程推理、失败降级）
   │  ObjC 接口
JBLlamaContext（LlamaBridge.mm，ObjC++ / C++17）
   │  llama.cpp C API
llama.xcframework（llama + ggml + ggml-cpu + ggml-metal 静态合并库）
   │
qwen2.5-1.5b-instruct-q4_k_m.gguf（打包在 App 资源中）
```

### 端侧推理要点

1. **首启动解压**：`ModelInstaller` 以 8 MB 分块把包内 `.gguf` 拷贝到
   `Documents/Models/`，写入 `*.partial` 后原子改名，中途被杀进程不会留下半截文件；
   之后每次都直接从沙盒加载。
2. **Metal 加速**：`GGML_METAL_EMBED_LIBRARY=ON` 编译，着色器随二进制嵌入，
   无需额外打包 `default.metallib`；`gpuLayers = 99` 表示尽可能全部卸载到 GPU。
3. **失败降级**：加载失败自动回退纯 CPU → 再回退到 1024 上下文，保证低内存机型也能出词。
4. **流式中止**：ObjC 层用原子标志位 `cancel`，token 循环每步检查，点击“停止”即时生效，
   已生成内容照常入库。
5. **UTF-8 安全**：token 解码结果按完整 UTF-8 字符边界下发，避免中文/emoji 被截断成乱码。
6. **上下文裁剪**：`PromptBuilder` 预留系统提示 + 输出预算，从最新消息向前保留历史，
   保证 prompt 不超过设定上下文长度。
7. **系统框架依赖**：`Foundation`、`Metal`、`MetalKit`、`Accelerate`、`libc++`。
8. **零网络**：工程内没有任何 `URLSession` / 网络 SDK / 云端 AI SDK；
   模型权重来自构建期打包，推理完全在本机完成。

---

## 四、如何构建

### 方案 A：GitHub Actions（推荐，无需 Mac）

1. 把本目录（`JunbaoAI/` 下的所有内容）作为一个新仓库上传到 GitHub：

   ```bash
   cd JunbaoAI
   git init
   git add .
   git commit -m "feat: 君宝AI 本地大模型 iOS App"
   git branch -M main
   git remote add origin https://github.com/<你的账号>/<仓库名>.git
   git push -u origin main
   ```

   > `.gitignore` 已排除 `*.xcodeproj`、`Frameworks/llama.xcframework`、`*.gguf`、`build/`，
   > 因此仓库里只会有源码（几 MB），二进制全部由 CI 现场生成。

2. 打开仓库 **Actions** 页 → 选择 **Build Unsigned IPA** → 点 **Run workflow**
   （也可以直接 push 触发）。`llama_ref` **保持默认 `b6123`**，不要填 `master`：
   上游 llama.cpp 已进入 v1.x 语义化版本，master 会要求更新的 CMake/C++ 标准，
   与已固定的编译脚本（默认 `b6123`）不一致，容易编译失败。

   > 仓库可见性建议设为 **Public**：公开仓库的 macOS runner 免费不限量；
   > 私有仓库 macOS 按 **10 倍**扣分钟，免费额度 2000 分钟/月仅够 3~4 次构建。

   > 完整图文步骤、配额说明与失败排查见 [`docs/BUILD_ON_GITHUB.md`](docs/BUILD_ON_GITHUB.md)。

3. 等待构建完成（首次约 25-45 分钟，主要在编译 llama.cpp + 下载 1 GB 权重）。

4. 进入构建记录页面，在 **Artifacts** 区域下载 `JunbaoAI-unsigned-ipa`，
   解压得到 `JunbaoAI.ipa`（约 1 GB）。
   若构建失败，下载 `build-log` 查看 `xcodebuild` 完整日志。

Workflow 实际执行的动作：

```
安装 xcodegen
  → Scripts/build_llama_xcframework.sh   （cmake 交叉编译 ios-arm64 静态库，libtool 合并，xcodebuild -create-xcframework）
  → Scripts/download_model.sh            （curl 拉取 gguf 并校验 GGUF 魔数与体积）
  → xcodegen generate --spec project.yml （生成 JunbaoAI.xcodeproj）
  → xcodebuild ... CODE_SIGNING_ALLOWED=NO（未签名构建）
  → Scripts/package_ipa.sh               （mkdir Payload + cp .app + zip）
  → actions/upload-artifact
```

### 方案 B：本地 macOS 构建（如果你有 Mac）

```bash
# 依赖：Xcode 15+、cmake、xcodegen
brew install xcodegen cmake

Scripts/build_llama_xcframework.sh
Scripts/download_model.sh
xcodegen generate --spec project.yml

xcodebuild -project JunbaoAI.xcodeproj -scheme JunbaoAI \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  ARCHS=arm64 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" build

Scripts/package_ipa.sh build/DerivedData/Build/Products/Release-iphoneos/JunbaoAI.app
# 产物：build/JunbaoAI.ipa
```

---

## 五、在 iOS 14.7 的 iPhone 11 上安装

产出的 `JunbaoAI.ipa` **没有任何签名**，不能直接双击安装，必须走下面三条路径之一。
iPhone 11 + iOS 14.7 三条路径都可用，区别只是「是否掉签」和「是否需要电脑」。

### 路径 1：TrollStore（强烈推荐，永久可用、不掉签）

TrollStore 利用系统签名漏洞安装，装完之后 IPA 永久生效，重启不掉签，也不需要 Apple ID。

1. 在电脑或手机上按 TrollStore 官方 README 的指引，先把 **TrollStore** 装到设备上
   （iOS 14.0–15.4.1 的 arm64e 设备可用 TrollHelperOTA / TrollHelper 等方式，
   具体支持范围与步骤请以 TrollStore 官方说明为准）。
2. 用 AirDrop / 微信文件传输 / 数据线把 `JunbaoAI.ipa` 传到手机的「文件」App。
3. 打开 **TrollStore** → 右上角 `+` → 选择 `JunbaoAI.ipa` → 等待安装完成。
4. 桌面出现「君宝AI」图标即可打开。

> TrollStore 安装时会对 IPA 做伪签名（ldid/fakesign），这也是本仓库只需要产出
> 未签名 IPA 的原因。

### 路径 2：AltStore（需要一台 Windows 电脑常驻 AltServer）

免费 Apple ID 签名，**7 天需重签一次**（同一 Apple ID 最多 3 个自签 App、10 个 App ID/周）。

1. Windows 上安装 **iTunes**（Apple 官网版，不能用 Microsoft Store 版）与 **iCloud**（官网版），
   确保电脑能识别 iPhone。
2. 从 https://altstore.io 下载 **AltServer** 安装并运行，任务栏出现图标。
3. 手机用数据线连电脑，解锁并“信任此电脑”；
   AltServer 图标 → `Install AltStore` → 选择你的设备 → 输入 Apple ID 与密码（App 专用密码）。
4. 手机 **设置 → 通用 → VPN与设备管理** 中信任对应的开发者证书；
   再到 **设置 → 通用 → 关于本机 → 证书信任设置** 打开 AltStore 的开关。
5. AltStore 内 **My Apps → 左上角 + →** 选择从「文件」App 里导入的 `JunbaoAI.ipa`，
   输入同一 Apple ID 完成签名安装。
6. 保持手机与 AltServer 同一 Wi-Fi，AltStore 会在后台自动续签；否则 7 天后 App 打不开，
   重新在 AltStore 里点 `Refresh` 即可（会话数据不会丢）。

### 路径 3：Sideloadly（Windows 直装，最省事的临时签名）

1. Windows 安装 **iTunes** 与 **iCloud**（官网版），并用数据线连接 iPhone。
2. 从 https://sideloadly.io 下载并运行 **Sideloadly**。
3. `IPA File` 选择 `JunbaoAI.ipa`；`Apple ID` 填入你的 Apple ID；
   设备栏选择已连接的 iPhone。
4. 点 **Start**，输入 Apple ID 密码（如开启双重认证，请用 App 专用密码），等待注入完成。
5. 手机 **设置 → 通用 → VPN与设备管理** 信任该开发者证书后即可打开。
6. 同样受 7 天限制，到期需用 Sideloadly 重新 sideload（覆盖安装，数据保留）。

> 三者对比：
> | 方式 | 是否掉签 | 需要电脑 | 数据是否保留 |
> | --- | --- | --- | --- |
> | TrollStore | 永不过期 | 仅首次 | 保留 |
> | AltStore | 7 天（可自动续签） | 需要 AltServer 常驻 | 覆盖安装保留 |
> | Sideloadly | 7 天（需重新 sideload） | 每次都需要 | 覆盖安装保留 |

---

## 六、性能与参数建议（iPhone 11 / A13 / 4 GB RAM）

下表为按照 1.5B Q4_K_M 模型 + A13 芯片的通用经验给出的**预期参考值**，
用于判断装机后是否正常；实际数值受系统版本、后台负载与上下文长度影响，请以 App 内
「关于页 / 生成速度徽章」显示的真实数据为准。

| 项目 | 预期参考值 |
| --- | --- |
| 首次启动 | 拷贝 1 GB 权重约 15–40 秒（App 内显示进度），随后加载模型 3–10 秒 |
| 生成速度 | 2048 上下文下 Metal 加速约 **12–20 tok/s**；纯 CPU 约 5–8 tok/s |
| 内存占用 | 权重约 1.0 GB + KV Cache（2048 上下文约 0.3 GB）+ 运行时开销，整体约 1.8–2.2 GB |
| 建议上下文 | 默认 2048；如遇系统因内存杀掉 App，可降到 1024 |
| 首 token 延迟 | 数百毫秒（prompt 越长越慢） |

设置页里「保存并重新加载模型」会在后台卸载并重新加载引擎，生效新的上下文长度 / Metal 开关。
若设备内存吃紧，关闭 Metal 加速可降低 GPU 侧内存压力（但速度会下降）。

---

## 七、常见问题

**Q1：构建成功但打开 App 提示“模型文件缺失”？**
说明 `.gguf` 没打进 App。检查 CI 日志中“下载 Qwen2.5-1.5B-Instruct Q4_K_M 权重”步骤是否成功，
`Scripts/package_ipa.sh` 也会在打包前校验包内是否存在 `.gguf`。

**Q2：`Frameworks/llama.xcframework` 不存在导致链接失败？**
仓库故意不提交二进制。请先执行 `Scripts/build_llama_xcframework.sh` 再 `xcodegen generate`；
CI 中 workflow 已按正确顺序执行。

**Q3：安装时报 `The app is not signed` / `Unable to install`？**
这是未签名 IPA，必须通过上面三条路径之一安装；不要尝试直接拖进 Finder 或用 Apple Configurator 安装。

**Q4：生成中途 App 被系统杀掉？**
通常是内存压力。把上下文长度降到 1024、单轮最大生成长度降到 256，或关闭 Metal 加速再试。

**Q5：能否上架 App Store？**
本工程按“侧载 + 完全离线”定位设计，未做签名与上架配置；如需上架需自行补齐签名、
隐私清单（PrivacyInfo）与 App Store 审核相关要求。

**Q6：想换更小的模型？**
把 `Scripts/download_model.sh` 里的 `FILE_NAME` / `MODEL_BASE_URL` 换掉，并同步修改
`Engine/EngineTypes.swift` 中的 `ModelConfig.fileName` 与 `minimumBytes`（建议不低于 500 MB）。

---

## 八、隐私与合规

- App 运行期**不联网**，不采集、不上传任何数据；会话与设置仅存于本机沙盒。
- 模型权重为阿里云通义千问 Qwen2.5-1.5B-Instruct，遵循其原始许可（Apache-2.0）；
  llama.cpp 遵循 MIT 许可。二次分发请遵守各自许可证要求。
- 本工程仅用于个人学习与离线使用，请勿用于生成违法违规内容。

---

## 九、版本

| 版本 | 说明 |
| --- | --- |
| 1.0.0 | 首个版本：SwiftUI 聊天界面、llama.cpp 端侧推理、会话持久化、设置与关于页、CI 未签名打包 |
*（内容由AI生成，仅供参考）*
