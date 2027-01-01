//
//  ChatMessage.swift
//  JunbaoAI
//
//  单条对话消息模型（纯本地，无任何服务端结构）。
//

import Foundation

enum ChatRole: String, Codable {
    case user
    case assistant

    /// ChatML 模板中的角色名。
    var promptRole: String {
        switch self {
        case .user:
            return "user"
        case .assistant:
            return "assistant"
        }
    }

    var displayName: String {
        switch self {
        case .user:
            return "我"
        case .assistant:
            return "君宝AI"
        }
    }
}

struct ChatMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let role: ChatRole
    var text: String
    let createdAt: Date
    /// 助手消息的解码速度（tokens/s），用户消息为 nil。
    var tokensPerSecond: Double?

    init(id: UUID = UUID(),
         role: ChatRole,
         text: String,
         createdAt: Date = Date(),
         tokensPerSecond: Double? = nil) {
        self.id = id
        self.role = role
        self.text = text
        self.createdAt = createdAt
        self.tokensPerSecond = tokensPerSecond
    }

    var speedBadge: String? {
        guard role == .assistant, let speed = tokensPerSecond, speed > 0 else {
            return nil
        }
        return String(format: "%.1f tok/s", speed)
    }
}