//
//  PromptBuilder.swift
//  JunbaoAI
//
//  按 Qwen2.5-Instruct 的 ChatML 模板拼接提示词，并按上下文预算裁剪历史。
//

import Foundation

/// 粗略的中英混排 token 估算器：中文按 1 字 ≈ 1 token，英文按 3.2 字符 ≈ 1 token。
/// 只用于“历史裁剪预算”，不会影响最终由 llama.cpp 完成的分词结果。
enum TokenEstimator {

    static func estimate(_ text: String) -> Int {
        var cjk = 0
        var other = 0
        for scalar in text.unicodeScalars {
            if isCJK(scalar) {
                cjk += 1
            } else {
                other += 1
            }
        }
        let otherTokens = Int(ceil(Double(other) / 3.2))
        return cjk + otherTokens + 2
    }

    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        if value >= 0x4E00 && value <= 0x9FFF { return true }   // 基本汉字
        if value >= 0x3400 && value <= 0x4DBF { return true }   // 扩展 A
        if value >= 0x3000 && value <= 0x303F { return true }   // 中日标点
        if value >= 0xFF00 && value <= 0xFFEF { return true }   // 全角字符
        return false
    }
}

enum PromptBuilder {

    /// 默认系统提示词。
    static let defaultSystemPrompt = "你是君宝AI，一个完全运行在 iPhone 本地的中文智能助手。回答要准确、简洁、有条理，不确定的信息要明确说明。"

    /// 生成 ChatML 格式提示词。
    /// - Parameters:
    ///   - systemPrompt: 系统提示词
    ///   - messages: 现有对话（按时间正序）
    ///   - contextLength: 上下文长度（tokens）
    ///   - maxNewTokens: 预留的生成空间
    static func build(systemPrompt: String,
                      messages: [ChatMessage],
                      contextLength: Int,
                      maxNewTokens: Int) -> String {

        var system = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if system.isEmpty {
            system = defaultSystemPrompt
        }

        let head = "<|im_start|>system\n\(system)<|im_end|>\n"
        let tail = "<|im_start|>assistant\n"

        // 预留：生成空间 + 模板开销
        let budget = max(256, contextLength - maxNewTokens - 32)
        var used = TokenEstimator.estimate(head) + TokenEstimator.estimate(tail)

        var body: [String] = []
        for message in messages.reversed() {
            let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty {
                continue
            }
            let segment = render(role: message.role, text: text)
            let cost = TokenEstimator.estimate(segment)
            if used + cost > budget {
                break
            }
            body.insert(segment, at: 0)
            used += cost
        }

        return head + body.joined() + tail
    }

    private static func render(role: ChatRole, text: String) -> String {
        return "<|im_start|>\(role.promptRole)\n\(text)<|im_end|>\n"
    }
}