//
//  Theme.swift
//  JunbaoAI
//
//  统一的视觉样式（兼容 iOS 14 与深色模式）。
//

import SwiftUI
import UIKit

enum Theme {

    static let brand = Color(red: 0.16, green: 0.47, blue: 0.93)
    static let brandLight = Color(red: 0.24, green: 0.60, blue: 0.98)
    static let brandDeep = Color(red: 0.07, green: 0.19, blue: 0.44)

    static var userBubbleGradient: LinearGradient {
        return LinearGradient(gradient: Gradient(colors: [brand, brandLight]),
                              startPoint: .topLeading,
                              endPoint: .bottomTrailing)
    }

    static var avatarGradient: LinearGradient {
        return LinearGradient(gradient: Gradient(colors: [brandDeep, brand]),
                              startPoint: .top,
                              endPoint: .bottom)
    }

    static let assistantBubble = Color(UIColor.secondarySystemBackground)
    static let pageBackground = Color(UIColor.systemBackground)
    static let groupedBackground = Color(UIColor.systemGroupedBackground)
    static let cardBackground = Color(UIColor.secondarySystemGroupedBackground)
    static let label = Color(UIColor.label)
    static let secondaryLabel = Color(UIColor.secondaryLabel)
    static let separator = Color(UIColor.separator)
    static let placeholder = Color(UIColor.placeholderText)
    static let success = Color(red: 0.13, green: 0.65, blue: 0.42)
    static let warning = Color(red: 0.94, green: 0.60, blue: 0.13)

    static let cornerRadius: CGFloat = 16
}

enum Haptics {
    static func tap() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }

    static func success() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
    }

    static func warning() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
    }
}

/// 轻量 Toast，用于“已停止生成”等即时反馈。
struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(Color.black.opacity(0.78))
            )
            .padding(.bottom, 18)
            .transition(.opacity)
    }
}