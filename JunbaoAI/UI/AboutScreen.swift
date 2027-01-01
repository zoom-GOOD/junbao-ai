//
//  AboutScreen.swift
//  JunbaoAI
//
//  关于页：版本、模型、隐私与技术说明。
//

import SwiftUI

struct AboutScreen: View {

    @Environment(\.presentationMode) private var presentationMode
    @EnvironmentObject var engine: LlamaEngine

    private var modelSizeText: String {
        return ModelInstaller.installedModelSizeText()
    }

    var body: some View {
        NavigationView {
            List {
                Section {
                    VStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Theme.avatarGradient)
                                .frame(width: 76, height: 76)
                            Text("君")
                                .font(.system(size: 36, weight: .heavy))
                                .foregroundColor(.white)
                        }
                        Text("君宝AI")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Theme.label)
                        Text("版本 \(AppInfo.version)（Build \(AppInfo.build)）")
                            .font(.footnote)
                            .foregroundColor(Theme.secondaryLabel)
                        Text("纯端侧本地大模型对话助手")
                            .font(.footnote)
                            .foregroundColor(Theme.secondaryLabel)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }

                Section(header: Text("本地模型")) {
                    InfoRow(title: "模型", value: "\(ModelConfig.displayName)")
                    InfoRow(title: "量化方式", value: ModelConfig.quantization)
                    InfoRow(title: "权重文件", value: ModelConfig.fileName)
                    InfoRow(title: "权重大小", value: ModelConfig.sizeText)
                    InfoRow(title: "沙盒占用", value: modelSizeText)
                    InfoRow(title: "推理引擎", value: "llama.cpp（Metal / Accelerate）")
                    InfoRow(title: "运行状态", value: engine.phase.statusText)
                }

                Section(header: Text("隐私与实现"),
                        footer: Text("本 App 不包含任何联网代码、不集成任何云端 AI SDK，也不收集设备信息。卸载 App 会一并删除本地模型副本，不会残留。")) {
                    Label("所有推理在本机完成，零网络请求", systemImage: "wifi.slash")
                    Label("不集成云端 AI SDK，不需要账号", systemImage: "person.crop.circle.badge.xmark")
                    Label("对话仅保存在本机沙盒", systemImage: "lock.shield")
                    Label("不支持云端同步与遥测", systemImage: "antenna.radiowaves.left.and.right.slash")
                }

                Section(header: Text("运行环境")) {
                    InfoRow(title: "系统版本", value: "iOS \(AppInfo.systemVersion)")
                    InfoRow(title: "设备", value: AppInfo.deviceModel)
                    InfoRow(title: "最低支持", value: "iOS 14.7 / arm64")
                }

                Section {
                    Text("君宝AI 的技术栈：SwiftUI 界面 + ObjC++ 桥接 llama.cpp，Qwen2.5-1.5B-Instruct 量化权重随 App 打包，首次启动时解压到沙盒后加载。")
                        .font(.footnote)
                        .foregroundColor(Theme.secondaryLabel)
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("关于")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("关闭") {
                presentationMode.wrappedValue.dismiss()
            })
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct InfoRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(title)
                .foregroundColor(Theme.label)
            Spacer(minLength: 12)
            Text(value)
                .foregroundColor(Theme.secondaryLabel)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 14))
    }
}