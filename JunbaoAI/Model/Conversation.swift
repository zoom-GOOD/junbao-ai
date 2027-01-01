//
//  Conversation.swift
//  JunbaoAI
//
//  会话模型：一个会话包含多条消息，持久化为单个 JSON 文件。
//

import Foundation

struct Conversation: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var messages: [ChatMessage]
    let createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(),
         title: String = Conversation.untitled,
         messages: [ChatMessage] = [],
         createdAt: Date = Date(),
         updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    static let untitled = "新对话"

    var isEmpty: Bool {
        return messages.isEmpty
    }

    var subtitle: String {
        guard let last = messages.last else {
            return "还没有消息"
        }
        let trimmed = last.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let singleLine = trimmed.replacingOccurrences(of: "\n", with: " ")
        if singleLine.count <= 40 {
            return singleLine
        }
        let endIndex = singleLine.index(singleLine.startIndex, offsetBy: 40)
        return String(singleLine[..<endIndex]) + "…"
    }

    var messageCountText: String {
        return "\(messages.count) 条消息"
    }
}