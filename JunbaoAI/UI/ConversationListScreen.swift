//
//  ConversationListScreen.swift
//  JunbaoAI
//
//  首页：模型状态卡 + 会话列表。
//

import SwiftUI
import UIKit

struct ConversationListScreen: View {

    @EnvironmentObject var app: AppState
    @EnvironmentObject var conversations: ConversationStore
    @EnvironmentObject var engine: LlamaEngine

    @State private var selection: UUID?
    @State private var showSettings = false
    @State private var showAbout = false
    @State private var renameTarget: Conversation?

    var body: some View {
        List {
            Section {
                ModelStatusCard()
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            }

            Section(header: Text("会话")) {
                ForEach(conversations.conversations) { conversation in
                    NavigationLink(destination: ChatScreen(conversationID: conversation.id),
                                   tag: conversation.id,
                                   selection: $selection) {
                        ConversationRow(conversation: conversation)
                    }
                    .contextMenu {
                        Button(action: { renameTarget = conversation }) {
                            Label("重命名", systemImage: "pencil")
                        }
                        Button(action: { conversations.delete(conversation) }) {
                            Label("删除会话", systemImage: "trash")
                        }
                    }
                }
                .onDelete(perform: { offsets in
                    conversations.delete(atOffsets: offsets)
                })
            }

            Section(header: EmptyView(), footer: aboutFooter) {
                Button(action: { showAbout = true }) {
                    HStack {
                        Label("关于君宝AI", systemImage: "info.circle")
                        Spacer()
                        Text("v\(AppInfo.version) (\(AppInfo.build))")
                            .font(.footnote)
                            .foregroundColor(Theme.secondaryLabel)
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("君宝AI")
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: { showSettings = true }) {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("设置")
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: createConversation) {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("新建会话")
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsScreen()
                .environmentObject(app)
                .environmentObject(app.settings)
                .environmentObject(app.engine)
        }
        .sheet(isPresented: $showAbout) {
            AboutScreen()
        }
        .sheet(item: $renameTarget) { target in
            RenameSheet(conversation: target) { newTitle in
                conversations.rename(target, to: newTitle)
            }
        }
    }

    /// 关于入口下方的说明文字。使用计算属性是因为 iOS 14 的 Section 不支持
    /// `Section { } footer: { }` 这种 iOS 15 才有的闭包写法。
    @ViewBuilder
    private var aboutFooter: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("全部推理在本机完成，App 不发起任何网络请求，也不会上传任何对话内容。")
            Text("模型：\(ModelConfig.displayName) · \(ModelConfig.quantization) · \(ModelConfig.sizeText)")
        }
        .font(.footnote)
    }

    private func createConversation() {
        let conversation = conversations.createConversation()
        selection = conversation.id
        Haptics.tap()
    }
}

// MARK: - 会话行

struct ConversationRow: View {

    let conversation: Conversation
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Theme.brand.opacity(0.12))
                    .frame(width: 38, height: 38)
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.brand)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(conversation.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.label)
                        .lineLimit(1)
                    if app.isStreaming(in: conversation.id) {
                        Text("生成中")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.brand))
                    }
                }
                Text(conversation.subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.secondaryLabel)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Text(conversation.messageCountText)
                .font(.system(size: 11))
                .foregroundColor(Theme.secondaryLabel)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 模型状态卡

struct ModelStatusCard: View {

    @EnvironmentObject var engine: LlamaEngine
    @EnvironmentObject var settings: SettingsStore

    private var dotColor: Color {
        switch engine.phase {
        case .ready:
            return Theme.success
        case .failed:
            return Color.red
        default:
            return Theme.warning
        }
    }

    private var phaseDetail: String {
        switch engine.phase {
        case .idle:
            return "正在准备本地引擎"
        case .installingModel:
            return "首次启动需解压约 1GB 模型权重到沙盒"
        case .loadingModel:
            return "正在把权重读入内存并可卸载到 Metal"
        case .ready:
            return "全部推理在本机完成，全程离线"
        case .failed(let reason):
            return reason
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.avatarGradient)
                        .frame(width: 40, height: 40)
                    Text("君")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 7, height: 7)
                        Text(engine.phase.statusText)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.label)
                    }
                    Text("\(ModelConfig.displayName) · \(ModelConfig.quantization)")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.secondaryLabel)
                }

                Spacer(minLength: 0)

                Text("离线")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Theme.success)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.success.opacity(0.12)))
            }

            if engine.phase == .installingModel || engine.phase == .loadingModel {
                ProgressView(value: min(max(engine.installProgress, 0), 1))
                    .progressViewStyle(LinearProgressViewStyle(tint: Theme.brand))
                Text("\(Int(min(max(engine.installProgress, 0), 1) * 100))%")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.secondaryLabel)
            }

            Text(phaseDetail)
                .font(.system(size: 11))
                .foregroundColor(Theme.secondaryLabel)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 14) {
                Label("上下文 \(settings.contextLength)", systemImage: "text.alignleft")
                Label(settings.useGPU ? "Metal 加速" : "纯 CPU", systemImage: "cpu")
            }
            .font(.system(size: 10))
            .foregroundColor(Theme.secondaryLabel)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .fill(Theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .stroke(Theme.separator.opacity(0.25), lineWidth: 0.5)
        )
    }
}

// MARK: - 重命名

struct RenameSheet: View {

    let conversation: Conversation
    let onCommit: (String) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var text: String = ""

    var body: some View {
        NavigationView {
            Form {
                Section {
                    TextField("会话名称", text: $text)
                }
            }
            .navigationTitle("重命名会话")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onCommit(text)
                        presentationMode.wrappedValue.dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear { text = conversation.title }
    }
}

// MARK: - 应用信息

enum AppInfo {
    static var version: String {
        let value = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return value ?? "1.0.0"
    }

    static var build: String {
        let value = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return value ?? "1"
    }

    static var systemVersion: String {
        return UIDevice.current.systemVersion
    }

    static var deviceModel: String {
        return UIDevice.current.model
    }
}