//
//  JunbaoAIApp.swift
//  JunbaoAI
//
//  应用入口。
//

import SwiftUI

@main
struct JunbaoAIApp: App {

    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .environmentObject(appState.settings)
                .environmentObject(appState.conversations)
                .environmentObject(appState.engine)
                .preferredColorScheme(nil)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationView {
                ConversationListScreen()
                    .navigationBarTitleDisplayMode(.inline)
            }
            .navigationViewStyle(StackNavigationViewStyle())

            if let toast = app.toastMessage {
                ToastView(text: toast)
            }
        }
        .alert(item: $app.alertItem) { item in
            Alert(title: Text(item.title),
                  message: Text(item.message),
                  dismissButton: .default(Text("好的")))
        }
    }
}