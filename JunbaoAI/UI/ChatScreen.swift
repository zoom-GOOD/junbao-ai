//
//  ChatScreen.swift
//  JunbaoAI
//
//  对话界面：流式逐字输出、停止生成、清空会话。
//

import SwiftUI
import UIKit

struct ChatScreen: View {

    let conversationID: UUID

    @EnvironmentObject var app: AppState
    @EnvironmentObject var conversations: ConversationStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var engine: LlamaEngine

    @State private var draft: String = ""
    @State private var inputHeight: CGFloat = 38
    @State private var showClearAlert = false
    @State private var showRenameSheet = false

    private var conversation: Conversation? {
        return conversations.conversation(with: conversationID)
    }

    private var messages: [ChatMessage] {
        return conversation?.messages ?? []
    }

    private var isStreaming: Bool {
        return app.isStreaming(in: conversationID)
    }

    var body: some View {
        VStack(spacing: 0) {
            if !engine.phase.isReady {
                engineBanner
            }

            messageList

            Divider()

            composer
        }
        .background(Theme.pageBackground)
        .navigationTitle(conversation?.title ?? "对话")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarItems(trailing: menuButton)
        .alert(isPresented: $showClearAlert) {
            Alert(title: Text("清空会话"),
                  message: Text("将删除当前会话的全部消息，且无法恢复。"),
                  primaryButton: .destructive(Text("清空")) {
                      app.clear(conversationID: conversationID)
                  },
                  secondaryButton: .cancel(Text("取消")))
        }
        .sheet(isPresented: $showRenameSheet) {
            renameSheetContent
        }
        .onAppear {
            if !engine.phase.isReady {
                engine.prepare(config: settings.engineConfig)
            }
        }
    }

    /// 重命名弹窗内容。iOS 14 的 sheet 闭包不支持 `if let` 直接返回不同视图，
    /// 这里用 Group 包裹条件分支（空视图兜底），保证在 iOS 14.7 上可编译。
    @ViewBuilder
    private var renameSheetContent: some View {
        if let current = conversation {
            RenameSheet(conversation: current) { newTitle in
                conversations.rename(current, to: newTitle)
            }
        }
    }

    // MARK: - 引擎提示横幅

    private var engineBanner: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: engine.phase.statusText.contains("失败") ? "exclamationmark.triangle.fill" : "hourglass")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.warning)
                Text(bannerText)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            if engine.phase.isBusy {
                ProgressView(value: min(max(engine.installProgress, 0), 1))
                    .progressViewStyle(LinearProgressViewStyle(tint: Theme.brand))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.warning.opacity(0.10))
    }

    private var bannerText: String {
        switch engine.phase {
        case .failed(let reason):
            return "本地模型加载失败：\(reason)"
        case .installingModel:
            return "正在解压本地模型（约 1GB），完成后即可对话…"
        case .loadingModel:
            return "正在加载模型到内存，请稍候…"
        default:
            return "本地引擎准备中…"
        }
    }

    // MARK: - 消息列表

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if messages.isEmpty && !isStreaming {
                        emptyState
                    }

                    ForEach(messages) { message in
                        MessageBubbleView(message: message)
                            .id(message.id)
                    }

                    if isStreaming {
                        StreamingBubbleView(text: app.streamingText)
                            .id("__streaming__")
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("__bottom__")
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 8)
            }
            .onChange(of: messages.count) { _ in
                scrollToBottom(proxy)
            }
            .onChange(of: app.streamingText) { _ in
                scrollToBottom(proxy)
            }
            .onChange(of: isStreaming) { _ in
                scrollToBottom(proxy)
            }
            .onAppear {
                scrollToBottom(proxy, animated: false)
            }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool = true) {
        let anchor: String = isStreaming ? "__streaming__" : "__bottom__"
        if animated {
            withAnimation(.easeOut(duration: 0.15)) {
                proxy.scrollTo(anchor, anchor: .bottom)
            }
        } else {
            proxy.scrollTo(anchor, anchor: .bottom)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Theme.brand.opacity(0.12))
                    .frame(width: 74, height: 74)
                Text("君")
                    .font(.system(size: 32, weight: .heavy))
                    .foregroundColor(Theme.brand)
            }
            Text("君宝AI 已在本机待命")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.label)
            Text("所有推理都在 iPhone 本地完成，不需要、也不会联网。")
                .font(.system(size: 12))
                .foregroundColor(Theme.secondaryLabel)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
        }
        .padding(.top, 46)
        .padding(.bottom, 30)
    }

    // MARK: - 输入区

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ZStack(alignment: .topLeading) {
                if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("说点什么…")
                        .font(.system(size: 16))
                        .foregroundColor(Theme.placeholder)
                        .padding(.leading, 8)
                        .padding(.top, 9)
                        .allowsHitTesting(false)
                }
                GrowingTextView(text: $draft, dynamicHeight: $inputHeight)
                    .frame(height: inputHeight)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.assistantBubble)
            )

            if isStreaming {
                Button(action: {
                    Haptics.warning()
                    app.stopGeneration()
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.red.opacity(0.12))
                            .frame(width: 38, height: 38)
                        Image(systemName: "stop.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.red)
                    }
                }
                .accessibilityLabel("停止生成")
            } else {
                Button(action: send) {
                    ZStack {
                        Circle()
                            .fill(canSend ? Theme.brand : Theme.brand.opacity(0.28))
                            .frame(width: 38, height: 38)
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .disabled(!canSend)
                .accessibilityLabel("发送")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Theme.pageBackground)
    }

    private var canSend: Bool {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !isStreaming && engine.phase.isReady
    }

    private func send() {
        let text = draft
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        Haptics.tap()
        draft = ""
        inputHeight = 38
        app.send(text, in: conversationID)
    }

    // MARK: - 菜单

    private var menuButton: some View {
        Menu {
            Button(action: { showRenameSheet = true }) {
                Label("重命名会话", systemImage: "pencil")
            }
            Button(action: { UIPasteboard.general.string = transcript }) {
                Label("复制全部对话", systemImage: "doc.on.doc")
            }
            Button(action: { showClearAlert = true }) {
                Label("清空会话", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("更多操作")
    }

    private var transcript: String {
        return messages.map { "\($0.role.displayName)：\($0.text)" }.joined(separator: "\n\n")
    }
}
