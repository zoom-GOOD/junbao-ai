//
//  AppState.swift
//  JunbaoAI
//
//  全局状态协调层：串联设置、会话、推理引擎与流式输出。
//

import Foundation
import Combine

struct AlertItem: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

final class AppState: ObservableObject {

    let settings: SettingsStore
    let conversations: ConversationStore
    let engine: LlamaEngine

    /// 正在流式输出的会话 ID（nil 表示当前没有生成任务）。
    @Published var streamingConversationID: UUID?
    /// 流式输出中的文本（尚未落库）。
    @Published var streamingText: String = ""
    /// 全局错误提示。
    @Published var alertItem: AlertItem?
    /// 轻提示（自动消失）。
    @Published var toastMessage: String?

    private var toastWorkItem: DispatchWorkItem?

    init(settings: SettingsStore = SettingsStore(),
         conversations: ConversationStore = ConversationStore(),
         engine: LlamaEngine = LlamaEngine()) {
        self.settings = settings
        self.conversations = conversations
        self.engine = engine

        // 冷启动即开始“解压模型 → 加载模型”，进入对话界面时通常已就绪
        self.engine.prepare(config: settings.engineConfig)
    }

    // MARK: - 状态查询

    func isStreaming(in conversationID: UUID) -> Bool {
        return streamingConversationID == conversationID
    }

    var isBusy: Bool {
        return streamingConversationID != nil || engine.isGenerating
    }

    // MARK: - 发送

    func send(_ rawText: String, in conversationID: UUID) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard !isBusy else {
            showToast("请先停止当前生成")
            return
        }
        guard engine.phase.isReady else {
            alertItem = AlertItem(title: "模型未就绪", message: "本地模型尚未加载完成，请稍候再发送。")
            return
        }

        conversations.appendMessage(ChatMessage(role: .user, text: text), to: conversationID)
        guard let conversation = conversations.conversation(with: conversationID) else { return }

        let prompt = PromptBuilder.build(systemPrompt: settings.systemPrompt,
                                         messages: conversation.messages,
                                         contextLength: settings.contextLength,
                                         maxNewTokens: settings.maxNewTokens)

        streamingConversationID = conversationID
        streamingText = ""

        engine.generate(prompt: prompt,
                        settings: settings.snapshot,
                        onDelta: { [weak self] piece in
                            guard let self = self else { return }
                            guard self.streamingConversationID == conversationID else { return }
                            self.streamingText.append(piece)
                        },
                        onFinish: { [weak self] result in
                            guard let self = self else { return }
                            let finishedText = self.streamingText
                            self.streamingConversationID = nil
                            self.streamingText = ""

                            switch result {
                            case .success(let stats):
                                let trimmed = finishedText.trimmingCharacters(in: .whitespacesAndNewlines)
                                if trimmed.isEmpty {
                                    self.showToast("本轮没有生成内容")
                                } else {
                                    let message = ChatMessage(role: .assistant,
                                                              text: trimmed,
                                                              tokensPerSecond: stats.tokensPerSecond)
                                    self.conversations.appendMessage(message, to: conversationID)
                                }
                            case .failure(let error):
                                self.alertItem = AlertItem(title: "生成失败", message: error.localizedDescription)
                            }
                        })
    }

    /// 停止生成。
    func stopGeneration() {
        engine.stop()
        showToast("已停止生成")
    }

    /// 清空某个会话的全部消息。
    func clear(conversationID: UUID) {
        if streamingConversationID == conversationID {
            engine.stop()
            streamingConversationID = nil
            streamingText = ""
        }
        conversations.clearMessages(in: conversationID)
        showToast("会话已清空")
    }

    // MARK: - 模型

    func reloadModel() {
        engine.reload(config: settings.engineConfig)
        showToast("正在按新设置重新加载模型")
    }

    // MARK: - Toast

    func showToast(_ message: String) {
        toastMessage = message
        toastWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.toastMessage = nil
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: item)
    }
}
