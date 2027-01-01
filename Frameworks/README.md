# Frameworks 目录

本目录存放构建期生成的 `llama.xcframework`（静态库，仅 `ios-arm64`）：

```
Frameworks/llama.xcframework/
└── ios-arm64/
    ├── libllama_all.a
    └── Headers/*.h
```

由 `Scripts/build_llama_xcframework.sh` 在 macOS 上生成，体积几十 MB，**不提交到仓库**
（见 `.gitignore`）。首次生成前，`project.yml` 中的框架依赖会因文件缺失而无法链接，
请先跑构建脚本，或在 CI 中由 workflow 自动完成。
