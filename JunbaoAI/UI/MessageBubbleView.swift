//
//  MessageBubbleView.swift
//  JunbaoAI
//
//  消息气泡与流式输出气泡。
//

import SwiftUI
import UIKit
import Combine

struct MessageBubbleView: View {

    let message: ChatMessage

    private var isUser: Bool {
        return message.role == .user
    }

    private var bubbleBackground: AnyView {
        if isUser {
            return AnyView(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .fill(Theme.userBubbleGradient))
        }
        return AnyView(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
            .fill(Theme.assistantBubble))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isUser {
                Spacer(minLength: 44)
            } else {
                AssistantAvatar()
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
                Text(message.text)
                    .font(.system(size: 16))
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)
                    .foregroundColor(isUser ? .white : Theme.label)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(bubbleBackground)
                    .contextMenu {
                        Button(action: {
                            UIPasteboard.general.string = message.text
                        }) {
                            Text("复制")
                        }
                    }

                HStack(spacing: 6) {
                    Text(timeText)
                        .font(.system(size: 10))
                        .foregroundColor(Theme.secondaryLabel)
                    if let badge = message.speedBadge {
                        Text(badge)
                            .font(.system(size: 10))
                            .foregroundColor(Theme.secondaryLabel)
                    }
                }
                .padding(.horizontal, 4)
            }

            if !isUser {
                Spacer(minLength: 24)
            }
        }
    }

    private var timeText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: message.createdAt)
    }
}

struct AssistantAvatar: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.avatarGradient)
                .frame(width: 30, height: 30)
            Text("君")
                .font(.system(size: 13, weight: .heavy))
                .foregroundColor(.white)
        }
    }
}

struct StreamingBubbleView: View {

    let text: String

    @State private var dotCount: Int = 1
    private let timer = Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            AssistantAvatar()

            VStack(alignment: .leading, spacing: 4) {
                Group {
                    if text.isEmpty {
                        Text("正在思考" + String(repeating: "·", count: dotCount))
                            .foregroundColor(Theme.secondaryLabel)
                    } else {
                        Text(text)
                            .foregroundColor(Theme.label)
                    }
                }
                .font(.system(size: 16))
                .lineSpacing(3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                        .fill(Theme.assistantBubble)
                )

                Text("本机生成中")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.brand)
                    .padding(.horizontal, 4)
            }

            Spacer(minLength: 24)
        }
        .onReceive(timer) { _ in
            dotCount = dotCount % 3 + 1
        }
    }
}