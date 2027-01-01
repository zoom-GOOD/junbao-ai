//
//  SettingsScreen.swift
//  JunbaoAI
//
//  设置页：上下文长度、温度、系统提示词等端侧推理参数。
//

import SwiftUI

struct SettingsScreen: View {

    @Environment(\.presentationMode) private var presentationMode

    @EnvironmentObject var app: AppState
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var engine: LlamaEngine

    @State private var systemPromptDraft: String = ""
    @State private var needsReload: Bool = false

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("模型与内存"),
                         footer: Text("上下文越长占用内存越多。iPhone 11（4GB）建议 1024–2048；修改后需要重新加载模型才会生效。")) {
                    Picker("上下文长度", selection: $settings.contextLength) {
                        ForEach(SettingsStore.contextOptions, id: \.self) { length in
                            Text("\(length) tokens").tag(length)
                        }
                    }
                    Toggle("启用 Metal 加速（推荐）", isOn: $settings.useGPU)
                    HStack {
                        Text("本地模型")
                        Spacer()
                        Text("\(ModelConfig.quantization) · \(ModelConfig.sizeText)")
                            .foregroundColor(Theme.secondaryLabel)
                    }
                }

                Section(header: Text("采样参数"),
                         footer: Text("温度越高回答越发散，越低越严谨；topP 与 topK 用于限制候选词范围。")) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("温度")
                            Spacer()
                            Text(String(format: "%.2f", settings.temperature))
                                .foregroundColor(Theme.secondaryLabel)
                        }
                        Slider(value: $settings.temperature, in: 0.1...1.5, step: 0.05)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("topP")
                            Spacer()
                            Text(String(format: "%.2f", settings.topP))
                                .foregroundColor(Theme.secondaryLabel)
                        }
                        Slider(value: $settings.topP, in: 0.1...1.0, step: 0.05)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("topK")
                            Spacer()
                            Text("\(settings.topK)")
                                .foregroundColor(Theme.secondaryLabel)
                        }
                        Slider(value: Binding(get: { Double(settings.topK) },
                                              set: { settings.topK = Int($0) }),
                               in: 10...100,
                               step: 1)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("重复惩罚")
                            Spacer()
                            Text(String(format: "%.2f", settings.repeatPenalty))
                                .foregroundColor(Theme.secondaryLabel)
                        }
                        Slider(value: $settings.repeatPenalty, in: 1.0...1.5, step: 0.02)
                    }

                    Picker("单轮最大生成", selection: $settings.maxNewTokens) {
                        ForEach(SettingsStore.maxNewTokenOptions, id: \.self) { value in
                            Text("\(value) tokens").tag(value)
                        }
                    }
                }

                Section(header: Text("系统提示词"),
                         footer: Text("用于设定助手的人设与回答风格。留空则使用默认提示词。")) {
                    TextEditor(text: $systemPromptDraft)
                        .frame(minHeight: 110)
                        .font(.system(size: 14))
                    HStack {
                        Button("恢复默认") {
                            systemPromptDraft = PromptBuilder.defaultSystemPrompt
                            settings.systemPrompt = systemPromptDraft
                        }
                        Spacer()
                        Text("\(systemPromptDraft.count) 字")
                            .font(.footnote)
                            .foregroundColor(Theme.secondaryLabel)
                    }
                }

                Section(header: Text("操作")) {
                    Button(action: applyAndReload) {
                        HStack {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Text("保存并重新加载模型")
                        }
                        .foregroundColor(Theme.brand)
                    }

                    Button(action: {
                        settings.resetToDefaults()
                        systemPromptDraft = settings.systemPrompt
                        needsReload = true
                    }) {
                        Text("恢复全部默认设置")
                            .foregroundColor(.red)
                    }
                }

                Section(header: Text("运行状态")) {
                    HStack {
                        Text("引擎状态")
                        Spacer()
                        Text(engine.phase.statusText)
                            .foregroundColor(Theme.secondaryLabel)
                    }
                    if let stats = engine.lastStats {
                        HStack {
                            Text("上次生成")
                            Spacer()
                            Text(stats.summaryText)
                                .foregroundColor(Theme.secondaryLabel)
                        }
                    }
                    HStack {
                        Text("线程数")
                        Spacer()
                        Text("\(settings.engineConfig.threadCount)")
                            .foregroundColor(Theme.secondaryLabel)
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("完成") {
                saveSystemPromptIfNeeded()
                presentationMode.wrappedValue.dismiss()
            })
            .onAppear {
                systemPromptDraft = settings.systemPrompt
            }
            .onDisappear {
                saveSystemPromptIfNeeded()
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func saveSystemPromptIfNeeded() {
        let trimmed = systemPromptDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = trimmed.isEmpty ? PromptBuilder.defaultSystemPrompt : systemPromptDraft
        if target != settings.systemPrompt {
            settings.systemPrompt = target
        }
    }

    private func applyAndReload() {
        saveSystemPromptIfNeeded()
        needsReload = false
        app.reloadModel()
        Haptics.success()
    }
}