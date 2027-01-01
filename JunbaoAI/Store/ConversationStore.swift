//
//  ConversationStore.swift
//  JunbaoAI
//
//  会话本地持久化：每个会话一个 JSON 文件，存放在沙盒 Documents/Conversations。
//  全部在主线程内存态更新、后台队列写盘，无任何网络行为。
//

import Foundation
import Combine

final class ConversationStore: ObservableObject {

    @Published private(set) var conversations: [Conversation] = []

    private let ioQueue = DispatchQueue(label: "com.junbao.ai.conversation-io", qos: .utility)
    private let fileManager = FileManager.default

    private lazy var directory: URL? = {
        guard let documents = try? fileManager.url(for: .documentDirectory,
                                                   in: .userDomainMask,
                                                   appropriateFor: nil,
                                                   create: true) else {
            return nil
        }
        let dir = documents.appendingPathComponent("Conversations", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            do {
                try fileManager.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
            } catch {
                return nil
            }
        }
        return dir
    }()

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    init() {
        load()
        if conversations.isEmpty {
            _ = createConversation()
        }
    }

    // MARK: - 查询

    func conversation(with id: UUID) -> Conversation? {
        return conversations.first(where: { $0.id == id })
    }

    // MARK: - 变更

    @discardableResult
    func createConversation() -> Conversation {
        let conversation = Conversation()
        conversations.insert(conversation, at: 0)
        persist(conversation)
        return conversation
    }

    func delete(_ conversation: Conversation) {
        conversations.removeAll(where: { $0.id == conversation.id })
        deleteFile(for: conversation.id)
    }

    func delete(atOffsets offsets: IndexSet) {
        let targets = offsets.compactMap { index -> Conversation? in
            guard index >= 0 && index < conversations.count else { return nil }
            return conversations[index]
        }
        for target in targets {
            delete(target)
        }
    }

    func rename(_ conversation: Conversation, to newTitle: String) {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let index = indexOf(conversation.id) else { return }
        conversations[index].title = title
        conversations[index].updatedAt = Date()
        persist(conversations[index])
    }

    func appendMessage(_ message: ChatMessage, to conversationID: UUID) {
        guard let index = indexOf(conversationID) else { return }
        conversations[index].messages.append(message)
        conversations[index].updatedAt = Date()
        if conversations[index].title == Conversation.untitled, message.role == .user {
            conversations[index].title = ConversationStore.makeTitle(from: message.text)
        }
        persist(conversations[index])
        sortByUpdatedAt()
    }

    func updateMessage(_ message: ChatMessage, in conversationID: UUID) {
        guard let index = indexOf(conversationID),
              let messageIndex = conversations[index].messages.firstIndex(where: { $0.id == message.id }) else {
            return
        }
        conversations[index].messages[messageIndex] = message
        conversations[index].updatedAt = Date()
        persist(conversations[index])
    }

    func clearMessages(in conversationID: UUID) {
        guard let index = indexOf(conversationID) else { return }
        conversations[index].messages.removeAll()
        conversations[index].title = Conversation.untitled
        conversations[index].updatedAt = Date()
        persist(conversations[index])
    }

    // MARK: - 持久化

    private func load() {
        guard let dir = directory else { return }
        guard let files = try? fileManager.contentsOfDirectory(at: dir,
                                                               includingPropertiesForKeys: nil,
                                                               options: [.skipsHiddenFiles]) else {
            return
        }
        var loaded: [Conversation] = []
        for file in files where file.pathExtension.lowercased() == "json" {
            if let data = try? Data(contentsOf: file),
               let conversation = try? decoder.decode(Conversation.self, from: data) {
                loaded.append(conversation)
            }
        }
        loaded.sort { $0.updatedAt > $1.updatedAt }
        conversations = loaded
    }

    private func persist(_ conversation: Conversation) {
        guard let dir = directory else { return }
        let target = dir.appendingPathComponent("\(conversation.id.uuidString).json")
        let encoder = self.encoder
        ioQueue.async {
            guard let data = try? encoder.encode(conversation) else { return }
            try? data.write(to: target, options: .atomic)
        }
    }

    private func deleteFile(for id: UUID) {
        guard let dir = directory else { return }
        let target = dir.appendingPathComponent("\(id.uuidString).json")
        ioQueue.async {
            try? FileManager.default.removeItem(at: target)
        }
    }

    private func indexOf(_ id: UUID) -> Int? {
        return conversations.firstIndex(where: { $0.id == id })
    }

    private func sortByUpdatedAt() {
        conversations.sort { $0.updatedAt > $1.updatedAt }
    }

    private static func makeTitle(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let singleLine = trimmed.replacingOccurrences(of: "\n", with: " ")
        if singleLine.isEmpty {
            return Conversation.untitled
        }
        if singleLine.count <= 16 {
            return singleLine
        }
        let endIndex = singleLine.index(singleLine.startIndex, offsetBy: 16)
        return String(singleLine[..<endIndex])
    }
}