//
//  ModelInstaller.swift
//  JunbaoAI
//
//  首次启动把 App 内置的 GGUF 权重拷贝到沙盒 Documents/Models 目录。
//  采用分块拷贝 + 临时文件 + 原子替换，避免中途被杀进程导致半截文件。
//

import Foundation

struct ModelInstaller {

    /// 沙盒内的模型目录。
    private var modelsDirectory: URL? {
        let fm = FileManager.default
        guard let documents = try? fm.url(for: .documentDirectory,
                                          in: .userDomainMask,
                                          appropriateFor: nil,
                                          create: true) else {
            return nil
        }
        let dir = documents.appendingPathComponent("Models", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
            } catch {
                return nil
            }
        }
        return dir
    }

    /// 沙盒内已安装模型的最终路径。
    var installedModelURL: URL? {
        return modelsDirectory?.appendingPathComponent(ModelConfig.fileName)
    }

    /// 准备模型：已存在且体积正常则直接返回，否则从 bundle 拷贝。
    /// - Parameter progress: 拷贝进度（0…1），回调在调用线程执行。
    func prepareModel(progress: (Double) -> Void) throws -> URL {
        let fm = FileManager.default
        guard let dir = modelsDirectory else {
            throw EngineError.storageUnavailable
        }
        let destination = dir.appendingPathComponent(ModelConfig.fileName)

        if isUsableFile(at: destination) {
            progress(1.0)
            return destination
        }

        guard let bundled = ModelInstaller.bundledModelURL() else {
            throw EngineError.modelFileMissing
        }

        let totalBytes = ModelInstaller.fileSize(at: bundled) ?? 0
        let partial = dir.appendingPathComponent("\(ModelConfig.fileName).partial")

        if fm.fileExists(atPath: partial.path) {
            try? fm.removeItem(at: partial)
        }
        guard fm.createFile(atPath: partial.path, contents: nil, attributes: nil) else {
            throw EngineError.storageUnavailable
        }

        guard let reader = try? FileHandle(forReadingFrom: bundled) else {
            throw EngineError.modelLoadFailed("无法读取内置模型")
        }
        defer { reader.closeFile() }

        guard let writer = try? FileHandle(forWritingTo: partial) else {
            throw EngineError.modelLoadFailed("无法写入沙盒模型文件")
        }
        defer { writer.closeFile() }

        let chunkSize = 8 * 1024 * 1024
        var written: Int64 = 0
        while true {
            let chunk = reader.readData(ofLength: chunkSize)
            if chunk.isEmpty {
                break
            }
            writer.write(chunk)
            written += Int64(chunk.count)
            if totalBytes > 0 {
                let ratio = Double(written) / Double(totalBytes)
                progress(min(0.995, max(0.0, ratio)))
            }
        }
        writer.synchronizeFile()

        if written <= 0 {
            try? fm.removeItem(at: partial)
            throw EngineError.modelLoadFailed("模型拷贝结果为空")
        }

        if fm.fileExists(atPath: destination.path) {
            try? fm.removeItem(at: destination)
        }
        do {
            try fm.moveItem(at: partial, to: destination)
        } catch {
            try? fm.removeItem(at: partial)
            throw EngineError.modelLoadFailed("模型落盘失败")
        }

        progress(1.0)
        return destination
    }

    /// 删除沙盒内的模型（用于“重新解压模型”）。
    func removeInstalledModel() {
        guard let url = installedModelURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// 已安装模型占用空间。
    func installedModelSize() -> Int64? {
        guard let url = installedModelURL, let size = ModelInstaller.fileSize(at: url) else {
            return nil
        }
        return size
    }

    // MARK: - 工具

    private func isUsableFile(at url: URL) -> Bool {
        guard let size = ModelInstaller.fileSize(at: url) else { return false }
        return size >= ModelConfig.minimumBytes
    }

    static func fileSize(at url: URL) -> Int64? {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        if let number = attrs?[.size] as? NSNumber {
            return number.int64Value
        }
        return nil
    }

    /// 在 App 包内定位 GGUF 资源。XcodeGen 会把资源扁平化到包根目录，
    /// 因此这里同时兼容根目录与 Model 子目录两种布局。
    static func bundledModelURL() -> URL? {
        let base = (ModelConfig.fileName as NSString).deletingPathExtension
        var candidates: [URL] = []
        if let url = Bundle.main.url(forResource: base, withExtension: "gguf") {
            candidates.append(url)
        }
        if let url = Bundle.main.url(forResource: base, withExtension: "gguf", subdirectory: "Model") {
            candidates.append(url)
        }
        if let url = Bundle.main.url(forResource: ModelConfig.fileName, withExtension: nil) {
            candidates.append(url)
        }
        candidates.append(Bundle.main.bundleURL.appendingPathComponent(ModelConfig.fileName))
        candidates.append(Bundle.main.bundleURL.appendingPathComponent("Model").appendingPathComponent(ModelConfig.fileName))

        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }

    /// 沙盒内模型占用空间的展示文案（用于设置页/关于页）。
    static func installedModelSizeText() -> String {
        guard let size = ModelInstaller().installedModelSize(), size > 0 else {
            return "尚未解压"
        }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    /// App 包内模型是否完整（用于诊断信息展示）。
    static func bundledModelStatusText() -> String {
        guard let url = bundledModelURL() else {
            return "未打包（请在构建流程中下载 GGUF 权重）"
        }
        let size = ModelInstaller.fileSize(at: url) ?? 0
        if size <= 0 {
            return "存在但为空文件"
        }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}