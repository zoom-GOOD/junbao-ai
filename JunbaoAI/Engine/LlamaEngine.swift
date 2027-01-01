//
//  LlamaEngine.swift
//  JunbaoAI
//
//  端侧推理引擎的外层封装：
//   - 管理“解压模型 → 加载模型 → 生成 → 释放”的完整生命周期
//   - 生成全程在串行队列执行，主线程只接收增量文本
//   - 全流程不产生任何网络请求
//

import Foundation
import Combine

final class LlamaEngine: ObservableObject {

    /// 引擎所处阶段。
    enum Phase: Equatable {
        case idle
        case installingModel
        case loadingModel
        case ready
        case failed(String)

        var isReady: Bool {
            if case .ready = self {
                return true
            }
            return false
        }

        var isBusy: Bool {
            switch self {
            case .installingModel, .loadingModel:
                return true
            default:
                return false
            }
        }

        var statusText: String {
            switch self {
            case .idle:
                return "准备中"
            case .installingModel:
                return "正在解压模型"
            case .loadingModel:
                return "正在加载模型"
            case .ready:
                return "本地模型已就绪"
            case .failed:
                return "模型加载失败"
            }
        }
    }

    /// 模型解压进度（0…1），仅在 installingModel 阶段有意义。
    @Published private(set) var installProgress: Double = 0
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var isGenerating: Bool = false
    @Published private(set) var lastStats: GenerationStats?

    private let workQueue = DispatchQueue(label: "com.junbao.ai.engine", qos: .userInitiated)
    private let installer = ModelInstaller()

    /// 以下状态只在 workQueue 上访问。
    private var context: JBLlamaContext?
    private var activeConfig: EngineConfig?

    // MARK: - 生命周期

    func prepare(config: EngineConfig) {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            if let current = self.context, self.activeConfig == config, current.loaded {
                return
            }
            do {
                try self.loadLocked(config: config)
            } catch {
                // loadLocked 内部已把失败原因写入 phase
            }
        }
    }

    /// 设置变更后重新加载（上下文长度 / GPU 层数变化必须重建上下文）。
    func reload(config: EngineConfig) {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            self.context?.unload()
            self.context = nil
            self.activeConfig = nil
            self.setPhase(.idle, progress: 0)
            do {
                try self.loadLocked(config: config)
            } catch {
                // loadLocked 内部已把失败原因写入 phase
            }
        }
    }

    func unload() {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            self.context?.unload()
            self.context = nil
            self.activeConfig = nil
            self.setPhase(.idle, progress: 0)
        }
    }

    // MARK: - 生成

    /// 流式生成。
    /// - Parameters:
    ///   - prompt: 已按 ChatML 模板拼好的提示词
    ///   - settings: 采样参数
    ///   - onDelta: 增量文本（主线程回调）
    ///   - onFinish: 结束回调（主线程）
    func generate(prompt: String,
                  settings: GenerationSettings,
                  onDelta: @escaping (String) -> Void,
                  onFinish: @escaping (Result<GenerationStats, EngineError>) -> Void) {

        let config = EngineConfig.make(contextLength: settings.contextLength,
                                       useGPU: settings.useGPU,
                                       threadCount: LlamaEngine.defaultThreadCount())

        dispatchOnMain { self.isGenerating = true }

        workQueue.async { [weak self] in
            guard let self = self else { return }
            do {
                let needsLoad = (self.context == nil)
                    || !((self.context?.loaded) ?? false)
                    || self.activeConfig != config
                if needsLoad {
                    try self.loadLocked(config: config)
                }
                guard let ctx = self.context else {
                    throw EngineError.engineNotReady
                }

                let startedAt = Date()
                let finishedNormally = ctx.generate(withPrompt: prompt,
                                                    maxNewTokens: Int32(settings.maxNewTokens),
                                                    temperature: Float(settings.temperature),
                                                    topK: Int32(settings.topK),
                                                    topP: Float(settings.topP),
                                                    repeatPenalty: Float(settings.repeatPenalty),
                                                    repetitionLastN: 96,
                                                    stopSequences: ["<|im_end|>", "<|im_start|>"],
                                                    onPiece: { piece, _ in
                                                        if !piece.isEmpty {
                                                            DispatchQueue.main.async {
                                                                onDelta(piece)
                                                            }
                                                        }
                                                    })

                let elapsed = Date().timeIntervalSince(startedAt)
                let stats = GenerationStats(tokenCount: Int(ctx.lastGeneratedTokenCount),
                                            tokensPerSecond: ctx.lastTokensPerSecond,
                                            elapsed: elapsed)

                if !finishedNormally && !ctx.lastGenerationCancelled {
                    throw EngineError.generationFailed(ctx.lastErrorText ?? "生成中断：未知原因")
                }

                self.dispatchOnMain {
                    self.isGenerating = false
                    self.lastStats = stats
                    onFinish(.success(stats))
                }
            } catch let error as EngineError {
                self.dispatchOnMain {
                    self.isGenerating = false
                    onFinish(.failure(error))
                }
            } catch {
                self.dispatchOnMain {
                    self.isGenerating = false
                    onFinish(.failure(.generationFailed(error.localizedDescription)))
                }
            }
        }
    }

    /// 请求停止生成（可从主线程调用）。
    func stop() {
        context?.cancel()
    }

    // MARK: - 内部：加载

    /// 依次尝试：用户配置 → 纯 CPU → 缩短上下文，保证老设备也能跑起来。
    private func loadLocked(config: EngineConfig) throws {
        setPhase(.installingModel, progress: 0)

        let modelURL: URL
        do {
            modelURL = try installer.prepareModel { [weak self] ratio in
                self?.setProgress(ratio)
            }
        } catch let error as EngineError {
            setPhase(.failed(error.localizedDescription), progress: 0)
            throw error
        } catch {
            setPhase(.failed(error.localizedDescription), progress: 0)
            throw EngineError.modelLoadFailed(error.localizedDescription)
        }

        setPhase(.loadingModel, progress: 1.0)

        var candidates: [EngineConfig] = [config]
        if config.gpuLayers > 0 {
            candidates.append(EngineConfig(contextLength: config.contextLength,
                                           gpuLayers: 0,
                                           threadCount: config.threadCount))
        }
        let reducedLength = min(1024, config.contextLength)
        if reducedLength >= 512 && reducedLength != config.contextLength {
            candidates.append(EngineConfig(contextLength: reducedLength,
                                           gpuLayers: 0,
                                           threadCount: config.threadCount))
        }

        var lastErrorText: String?
        for candidate in candidates {
            let attempt = attemptLoad(modelURL: modelURL, config: candidate)
            if let ctx = attempt.context {
                context = ctx
                activeConfig = candidate
                setPhase(.ready, progress: 1.0)
                return
            }
            lastErrorText = attempt.errorText
        }

        let message = lastErrorText ?? "可用内存不足或模型文件损坏"
        setPhase(.failed(message), progress: 0)
        throw EngineError.modelLoadFailed(message)
    }

    private func attemptLoad(modelURL: URL,
                             config: EngineConfig) -> (context: JBLlamaContext?, errorText: String?) {
        var createError: NSString?
        let created = JBLlamaContext.create(withModelPath: modelURL.path,
                                            contextSize: Int32(config.contextLength),
                                            gpuLayers: Int32(config.gpuLayers),
                                            threadCount: Int32(config.threadCount),
                                            errorText: &createError)
        guard let candidate = created else {
            return (nil, (createError as String?) ?? "创建推理上下文失败")
        }

        var loadError: NSString?
        let succeeded = candidate.loadModel(&loadError)
        if !succeeded {
            candidate.unload()
            return (nil, (loadError as String?) ?? candidate.lastErrorText)
        }
        return (candidate, nil)
    }

    // MARK: - 内部：状态派发

    private func setProgress(_ value: Double) {
        dispatchOnMain { self.installProgress = min(max(value, 0), 1) }
    }

    private func setPhase(_ newPhase: Phase, progress: Double) {
        dispatchOnMain {
            self.phase = newPhase
            self.installProgress = min(max(progress, 0), 1)
        }
    }

    private func dispatchOnMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    /// iPhone 11（A13，6 核）取 5 线程比较稳妥，同时避免占用过高导致发热。
    static func defaultThreadCount() -> Int {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        return max(2, min(6, cores - 1))
    }
}
