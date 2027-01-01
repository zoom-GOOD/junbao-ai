//
//  EngineTypes.swift
//  JunbaoAI
//
//  推理引擎对外暴露的数据结构与错误定义。
//

import Foundation

/// 引擎相关错误。
enum EngineError: LocalizedError {
    case modelFileMissing
    case modelNotInstalled
    case modelLoadFailed(String)
    case engineNotReady
    case generationFailed(String)
    case storageUnavailable

    var errorDescription: String? {
        switch self {
        case .modelFileMissing:
            return "App 内置资源中未找到模型文件。请确认构建流程已下载 GGUF 权重并打包进 App。"
        case .modelNotInstalled:
            return "模型尚未解压到沙盒目录。"
        case .modelLoadFailed(let reason):
            return "模型加载失败：\(reason)"
        case .engineNotReady:
            return "本地引擎尚未就绪，请稍候再试。"
        case .generationFailed(let reason):
            return "生成中断：\(reason)"
        case .storageUnavailable:
            return "沙盒目录不可用，无法拷贝模型。"
        }
    }
}

/// 单次生成使用的采样参数（由设置页决定）。
struct GenerationSettings: Equatable {
    var contextLength: Int
    var temperature: Double
    var topP: Double
    var topK: Int
    var repeatPenalty: Double
    var maxNewTokens: Int
    var systemPrompt: String
    var useGPU: Bool
}

/// 单次生成的统计信息。
struct GenerationStats: Equatable {
    var tokenCount: Int
    var tokensPerSecond: Double
    var elapsed: TimeInterval

    var speedText: String {
        if tokensPerSecond <= 0 {
            return "—"
        }
        return String(format: "%.1f tok/s", tokensPerSecond)
    }

    var tokenText: String {
        return "\(tokenCount) tokens"
    }
    /// 一行式的统计摘要，用于设置页/关于页展示。
    var summaryText: String {
        return String(format: "%d tokens · %.1f tok/s · %.1fs", tokenCount, tokensPerSecond, elapsed)
    }
}

/// 引擎加载配置。配置变化时需要重建上下文。
struct EngineConfig: Equatable {
    var contextLength: Int
    var gpuLayers: Int
    var threadCount: Int

    static func make(contextLength: Int, useGPU: Bool, threadCount: Int) -> EngineConfig {
        var layers = 0
        if useGPU {
            // 全量卸载到 Metal；失败时引擎会自动回退 CPU
            layers = 99
        }
        return EngineConfig(contextLength: contextLength,
                            gpuLayers: layers,
                            threadCount: threadCount)
    }
}

/// 本地模型的静态信息。
enum ModelConfig {
    /// 打包进 App 的模型文件名（构建脚本会下载同名文件）。
    static let fileName = "qwen2.5-1.5b-instruct-q4_k_m.gguf"
    /// 展示名。
    static let displayName = "Qwen2.5-1.5B-Instruct"
    /// 量化方式。
    static let quantization = "Q4_K_M"
    /// 参数量。
    static let parameterSize = "1.5B"
    /// 体积描述。
    static let sizeText = "约 1.0 GB"
    /// 判定“已正确安装”的最小字节数，用于识别零字节或残缺文件。
    static let minimumBytes: Int64 = 900 * 1024 * 1024
}
