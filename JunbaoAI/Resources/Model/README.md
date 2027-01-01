# 模型权重目录

构建阶段由 `Scripts/download_model.sh` 把权重下载到本目录：

```
qwen2.5-1.5b-instruct-q4_k_m.gguf   （约 1.0 GB）
```

该文件体积超过 GitHub 单文件限制，已被 `.gitignore` 忽略，**不要提交到仓库**。
XcodeGen 会把本目录下的 `*.gguf` 作为资源打进 App 包，App 首次启动时再从包内拷贝到沙盒
`Documents/Models/` 目录后加载（见 `Engine/ModelInstaller.swift`）。
