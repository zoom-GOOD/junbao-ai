//
//  GrowingTextView.swift
//  JunbaoAI
//
//  UIKit 自适应的多行输入框（iOS 14 无 TextEditor 自动撑高能力）。
//

import SwiftUI
import UIKit

struct GrowingTextView: UIViewRepresentable {

    @Binding var text: String
    @Binding var dynamicHeight: CGFloat

    var maxHeight: CGFloat = 132

    func makeCoordinator() -> Coordinator {
        return Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.font = UIFont.systemFont(ofSize: 16)
        textView.backgroundColor = .clear
        textView.textColor = UIColor.label
        textView.textContainerInset = UIEdgeInsets(top: 8, left: 2, bottom: 8, right: 2)
        textView.textContainer.lineFragmentPadding = 0
        textView.isScrollEnabled = false
        textView.keyboardDismissMode = .interactive
        textView.autocorrectionType = .no
        textView.text = text
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
        context.coordinator.parent = self
        DispatchQueue.main.async {
            resize(uiView)
        }
    }

    private func resize(_ uiView: UITextView) {
        let width = uiView.bounds.width
        guard width > 1 else { return }
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        let target = min(max(38, fitting.height), maxHeight)
        uiView.isScrollEnabled = fitting.height > maxHeight
        if abs(dynamicHeight - target) > 0.5 {
            dynamicHeight = target
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {

        var parent: GrowingTextView

        init(_ parent: GrowingTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            let width = textView.bounds.width
            guard width > 1 else { return }
            let fitting = textView.sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
            let target = min(max(38, fitting.height), parent.maxHeight)
            textView.isScrollEnabled = fitting.height > parent.maxHeight
            if abs(parent.dynamicHeight - target) > 0.5 {
                parent.dynamicHeight = target
            }
        }
    }
}