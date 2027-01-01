//
//  SettingsStore.swift
//  JunbaoAI
//
//  用户设置持久化（UserDefaults）。设置只影响端侧推理参数，不涉及任何账号体系。
//

import Foundation
import Combine

struct SettingsSnapshot: Codable, Equatable {
    var contextLength: Int
    var temperature: Double
    var topP: Double
    var topK: Int
    var repeatPenalty: Double
    var maxNewTokens: Int
    var systemPrompt: String
    var useGPU: Bool
}

final class SettingsStore: ObservableObject {

    static let contextOptions = [1024, 2048, 3072, 4096]
    static let maxNewTokenOptions = [128, 256, 512, 1024]

    static let defaultSnapshot = SettingsSnapshot(contextLength: 2048,
                                                 temperature: 0.7,
                                                 topP: 0.9,
                                                 topK: 40,
                                                 repeatPenalty: 1.1,
                                                 maxNewTokens: 512,
                                                 systemPrompt: PromptBuilder.defaultSystemPrompt,
                                                 useGPU: true)

    private static let storageKey = "com.junbao.ai.settings.v1"

    @Published var contextLength: Int {
        didSet { persist() }
    }
    @Published var temperature: Double {
        didSet { persist() }
    }
    @Published var topP: Double {
        didSet { persist() }
    }
    @Published var topK: Int {
        didSet { persist() }
    }
    @Published var repeatPenalty: Double {
        didSet { persist() }
    }
    @Published var maxNewTokens: Int {
        didSet { persist() }
    }
    @Published var systemPrompt: String {
        didSet { persist() }
    }
    @Published var useGPU: Bool {
        didSet { persist() }
    }

    private let defaults: UserDefaults
    private var cancellables = Set<AnyCancellable>()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let snapshot = SettingsStore.loadSnapshot(from: defaults) ?? SettingsStore.defaultSnapshot
        self.contextLength = snapshot.contextLength
        self.temperature = snapshot.temperature
        self.topP = snapshot.topP
        self.topK = snapshot.topK
        self.repeatPenalty = snapshot.repeatPenalty
        self.maxNewTokens = snapshot.maxNewTokens
        self.systemPrompt = snapshot.systemPrompt
        self.useGPU = snapshot.useGPU

        // 任一参数变化后延迟落盘，避免拖动滑块时频繁写 UserDefaults。
        objectWillChange
            .debounce(for: .milliseconds(250), scheduler: DispatchQueue.main)
            .sink { [weak self] in
                self?.persist()
            }
            .store(in: &cancellables)
    }

    /// 当前采样参数快照，用于一次生成。
    var snapshot: GenerationSettings {
        return GenerationSettings(contextLength: contextLength,
                                  temperature: temperature,
                                  topP: topP,
                                  topK: topK,
                                  repeatPenalty: repeatPenalty,
                                  maxNewTokens: maxNewTokens,
                                  systemPrompt: systemPrompt,
                                  useGPU: useGPU)
    }

    /// 引擎加载配置（上下文长度 / GPU 层数变化需重新加载模型）。
    var engineConfig: EngineConfig {
        return EngineConfig.make(contextLength: contextLength,
                                 useGPU: useGPU,
                                 threadCount: LlamaEngine.defaultThreadCount())
    }

    func resetToDefaults() {
        let snapshot = SettingsStore.defaultSnapshot
        contextLength = snapshot.contextLength
        temperature = snapshot.temperature
        topP = snapshot.topP
        topK = snapshot.topK
        repeatPenalty = snapshot.repeatPenalty
        maxNewTokens = snapshot.maxNewTokens
        systemPrompt = snapshot.systemPrompt
        useGPU = snapshot.useGPU
    }

    // MARK: - 持久化

    private func persist() {
        let snapshot = SettingsSnapshot(contextLength: contextLength,
                                        temperature: temperature,
                                        topP: topP,
                                        topK: topK,
                                        repeatPenalty: repeatPenalty,
                                        maxNewTokens: maxNewTokens,
                                        systemPrompt: systemPrompt,
                                        useGPU: useGPU)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: SettingsStore.storageKey)
    }

    private static func loadSnapshot(from defaults: UserDefaults) -> SettingsSnapshot? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(SettingsSnapshot.self, from: data)
    }
}