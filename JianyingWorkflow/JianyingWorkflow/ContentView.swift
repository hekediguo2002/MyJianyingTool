//
//  ContentView.swift
//  JianyingWorkflow
//
//  Created by yunhom on 2026/6/22.
//

import AppKit
import SwiftUI

private enum SceneMaterialKind: String {
    case image
    case video

    var jsonKey: String {
        switch self {
        case .image:
            return "background_image"
        case .video:
            return "background_video"
        }
    }

    var label: String {
        switch self {
        case .image:
            return "图片"
        case .video:
            return "视频"
        }
    }
}

private struct CopyLine: Identifiable, Equatable {
    let id = UUID()
    var text: String
}

private struct VideoScene: Identifiable, Equatable {
    let id = UUID()
    var materialName = ""
    var materialURL: URL?
    var materialKind: SceneMaterialKind?
    var copyLines: [CopyLine] = [CopyLine(text: "")]
}

private struct GeneratedArtifact {
    let folder: URL
    let scenesFile: URL
    let scriptFile: URL
}

private struct GenerationResult {
    let artifact: GeneratedArtifact
    let log: String
}

struct ContentView: View {
    @AppStorage("defaultSaveDirectory") private var storedSaveDirectory = ""

    @State private var videoName = "新建视频"
    @State private var scenes = [VideoScene()]
    @State private var isGenerating = false
    @State private var statusTitle = "准备就绪"
    @State private var statusDetail = "选择保存目录、素材和文案后生成草稿。"
    @State private var lastArtifact: GeneratedArtifact?
    @State private var showingLog = false
    @State private var generationLog = ""

    private let imageExtensions = Set(["png", "jpg", "jpeg", "heic", "webp", "tiff", "bmp"])
    private let videoExtensions = Set(["mp4", "mov", "m4v"])

    var body: some View {
        ZStack {
            AppColors.background
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                ScrollView {
                    VStack(spacing: 16) {
                        headerStrip

                        ForEach(Array(scenes.indices), id: \.self) { index in
                            SceneCard(
                                index: index,
                                scene: $scenes[index],
                                canRemove: scenes.count > 1,
                                onSelectMaterial: { selectMaterial(for: index) },
                                onAddCopyLine: { addCopyLine(to: index) },
                                onRemoveCopyLine: { lineID in removeCopyLine(lineID, from: index) },
                                onRemoveScene: { removeScene(at: index) }
                            )
                        }

                        Button {
                            addScene()
                        } label: {
                            Label("添加场景", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryActionButtonStyle())
                        .disabled(isGenerating)
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 18)
                    .padding(.bottom, 118)
                }
            }

            VStack {
                Spacer()
                bottomBar
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .frame(minWidth: 920, minHeight: 720)
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("我的剪映工具")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(AppColors.primaryText)
                    Text("剪映草稿脚本生成器")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(AppColors.secondaryText)
                }

                Spacer(minLength: 20)

                VStack(alignment: .leading, spacing: 6) {
                    Text("脚本保存目录")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(AppColors.secondaryText)
                    Button {
                        selectSaveDirectory()
                    } label: {
                        Label(saveDirectoryTitle, systemImage: "folder")
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 260)
                    }
                    .buttonStyle(CompactToolbarButtonStyle())
                    .disabled(isGenerating)
                    .help("生成的 scenes.json、script.txt 和 pipeline.log 会保存到：\(defaultSaveDirectory.path)")
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("视频名")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(AppColors.secondaryText)
                    HStack(spacing: 8) {
                        Image(systemName: "film")
                            .foregroundColor(AppColors.accent)
                        TextField("例如：端午短视频", text: $videoName)
                            .textFieldStyle(.plain)
                            .foregroundColor(AppColors.primaryText)
                    }
                    .padding(.horizontal, 12)
                    .frame(width: 280, height: 36)
                    .background(AppColors.input)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(AppColors.border, lineWidth: 1)
                    )
                    .cornerRadius(8)
                    .disabled(isGenerating)
                    .help("视频名会用于保存文件夹名称和剪映草稿名称。")
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 14)

            Divider()
                .background(AppColors.border)
        }
        .background(AppColors.topBar)
    }

    private var headerStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 18) {
                metric(title: "场景", value: "\(scenes.count)")
                metric(title: "文案", value: "\(copyLineCount)")
                metric(title: "素材", value: "\(selectedMaterialCount)")

                Spacer()

                Text(statusTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(statusColor)
            }

            Text("使用顺序：选择脚本保存目录和视频名，为每个场景选择图片/视频素材，确认或编辑素材名称，再填写一条或多条文案。")
                .font(.system(size: 12))
                .foregroundColor(AppColors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(AppColors.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(AppColors.border, lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Divider()
                .background(AppColors.border)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(statusTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(statusColor)
                    Text(statusDetail)
                        .font(.system(size: 12))
                        .foregroundColor(AppColors.secondaryText)
                        .lineLimit(2)
                }

                Spacer()

                if !generationLog.isEmpty {
                    Button {
                        showingLog.toggle()
                    } label: {
                        Label(showingLog ? "收起日志" : "查看日志", systemImage: "terminal")
                    }
                    .buttonStyle(CompactToolbarButtonStyle())
                }

                if let artifact = lastArtifact {
                    Button {
                        NSWorkspace.shared.open(artifact.folder)
                    } label: {
                        Label("打开目录", systemImage: "arrow.up.forward.app")
                    }
                    .buttonStyle(CompactToolbarButtonStyle())
                }

                Button {
                    generate()
                } label: {
                    HStack(spacing: 9) {
                        if isGenerating {
                            ProgressView()
                                .scaleEffect(0.65)
                                .progressViewStyle(.circular)
                        } else {
                            Image(systemName: "wand.and.stars")
                        }
                        Text(isGenerating ? "生成中" : "生成")
                    }
                    .frame(width: 128)
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(isGenerating)
            }
            .padding(.horizontal, 28)
            .padding(.top, 14)
            .padding(.bottom, showingLog ? 10 : 18)

            if showingLog {
                ScrollView {
                    Text(generationLog)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(AppColors.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .frame(height: 118)
                .background(AppColors.input)
                .cornerRadius(8)
                .padding(.horizontal, 28)
                .padding(.bottom, 18)
            }
        }
        .background(AppColors.bottomBar)
    }

    private func metric(title: String, value: String) -> some View {
        HStack(spacing: 7) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(AppColors.secondaryText)
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(AppColors.primaryText)
        }
    }

    private var statusColor: Color {
        if isGenerating {
            return AppColors.accent
        }
        if statusTitle.contains("失败") || statusTitle.contains("缺少") {
            return AppColors.warning
        }
        if statusTitle.contains("完成") {
            return AppColors.success
        }
        return AppColors.secondaryText
    }

    private var saveDirectoryTitle: String {
        let folderName = defaultSaveDirectory.lastPathComponent
        return folderName.isEmpty ? "保存目录" : folderName
    }

    private var defaultSaveDirectory: URL {
        if !storedSaveDirectory.isEmpty {
            return URL(fileURLWithPath: storedSaveDirectory)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop")
            .appendingPathComponent("JianyingWorkflowScripts")
    }

    private var copyLineCount: Int {
        scenes.reduce(0) { count, scene in
            count + scene.copyLines.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        }
    }

    private var selectedMaterialCount: Int {
        scenes.filter { $0.materialURL != nil }.count
    }

    private func selectSaveDirectory() {
        let panel = NSOpenPanel()
        panel.title = "选择脚本保存目录"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = defaultSaveDirectory.deletingLastPathComponent()

        if panel.runModal() == .OK, let url = panel.url {
            storedSaveDirectory = url.path
            statusTitle = "保存目录已更新"
            statusDetail = url.path
        }
    }

    private func selectMaterial(for index: Int) {
        guard scenes.indices.contains(index) else { return }

        let panel = NSOpenPanel()
        panel.title = "选择场景素材"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedFileTypes = Array(imageExtensions.union(videoExtensions)).sorted()

        if panel.runModal() == .OK, let url = panel.url {
            let ext = url.pathExtension.lowercased()
            if imageExtensions.contains(ext) {
                scenes[index].materialKind = .image
            } else if videoExtensions.contains(ext) {
                scenes[index].materialKind = .video
            } else {
                scenes[index].materialKind = nil
            }
            scenes[index].materialURL = url
            if scenes[index].materialName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                scenes[index].materialName = url.deletingPathExtension().lastPathComponent
            }
            statusTitle = "素材已选择"
            statusDetail = "已选择 \(url.lastPathComponent)，可继续编辑素材名称和文案。"
        }
    }

    private func addScene() {
        scenes.append(VideoScene())
        statusTitle = "已添加场景"
        statusDetail = "当前共有 \(scenes.count) 个场景。"
    }

    private func removeScene(at index: Int) {
        guard scenes.indices.contains(index), scenes.count > 1 else { return }
        scenes.remove(at: index)
        statusTitle = "已移除场景"
        statusDetail = "当前共有 \(scenes.count) 个场景。"
    }

    private func addCopyLine(to index: Int) {
        guard scenes.indices.contains(index) else { return }
        scenes[index].copyLines.append(CopyLine(text: ""))
    }

    private func removeCopyLine(_ id: UUID, from index: Int) {
        guard scenes.indices.contains(index), scenes[index].copyLines.count > 1 else { return }
        scenes[index].copyLines.removeAll { $0.id == id }
    }

    private func generate() {
        guard !isGenerating else { return }

        do {
            let artifact = try writeScriptFiles()
            let draftName = sanitizedName(videoName)
            isGenerating = true
            statusTitle = "正在生成"
            statusDetail = artifact.scenesFile.path
            generationLog = ""
            showingLog = false

            Task {
                do {
                    let result = try await runPipeline(artifact: artifact, draftName: draftName)
                    await MainActor.run {
                        lastArtifact = result.artifact
                        generationLog = result.log
                        statusTitle = "生成完成"
                        statusDetail = "脚本已保存，剪映草稿已创建。"
                        isGenerating = false
                    }
                } catch {
                    await MainActor.run {
                        lastArtifact = artifact
                        generationLog = error.localizedDescription
                        statusTitle = "生成失败"
                        statusDetail = error.localizedDescription
                        showingLog = true
                        isGenerating = false
                    }
                }
            }
        } catch {
            statusTitle = "缺少信息"
            statusDetail = error.localizedDescription
        }
    }

    private func writeScriptFiles() throws -> GeneratedArtifact {
        let cleanName = sanitizedName(videoName)
        guard !cleanName.isEmpty else {
            throw WorkflowError.validation("请输入视频名。")
        }

        let normalizedScenes = try normalizedScenePayload()
        let stamp = Self.timestampFormatter.string(from: Date())
        let folder = defaultSaveDirectory.appendingPathComponent("\(cleanName)_\(stamp)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let scenesFile = folder.appendingPathComponent("scenes.json")
        let scriptFile = folder.appendingPathComponent("script.txt")

        let jsonData = try JSONSerialization.data(
            withJSONObject: ["scenes": normalizedScenes.json],
            options: [.prettyPrinted, .sortedKeys]
        )
        try jsonData.write(to: scenesFile)
        try normalizedScenes.script.write(to: scriptFile, atomically: true, encoding: .utf8)

        return GeneratedArtifact(folder: folder, scenesFile: scenesFile, scriptFile: scriptFile)
    }

    private func normalizedScenePayload() throws -> (json: [[String: Any]], script: String) {
        var jsonScenes: [[String: Any]] = []
        var scriptSections: [String] = []

        for (offset, scene) in scenes.enumerated() {
            let sceneNumber = offset + 1
            guard let materialURL = scene.materialURL, let materialKind = scene.materialKind else {
                throw WorkflowError.validation("第 \(sceneNumber) 个场景还没有选择素材。")
            }

            let lines = scene.copyLines
                .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }

            guard !lines.isEmpty else {
                throw WorkflowError.validation("第 \(sceneNumber) 个场景还没有填写文案。")
            }

            let materialName = scene.materialName.trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackName = materialURL.deletingPathExtension().lastPathComponent
            let displayName = materialName.isEmpty ? fallbackName : materialName

            var sceneJSON: [String: Any] = [
                materialKind.jsonKey: materialURL.path,
                "text": lines
            ]
            sceneJSON["name"] = displayName.isEmpty ? "Scene \(sceneNumber)" : displayName
            sceneJSON["material_name"] = displayName
            jsonScenes.append(sceneJSON)
            scriptSections.append(lines.joined(separator: "\n"))
        }

        return (jsonScenes, scriptSections.joined(separator: "\n\n") + "\n")
    }

    private func runPipeline(artifact: GeneratedArtifact, draftName: String) async throws -> GenerationResult {
        try await Task.detached(priority: .userInitiated) {
            let toolRoot = Self.cutCLIToolRoot
            let script = toolRoot.appendingPathComponent("scripts/cutcli_pipeline.py")
            guard FileManager.default.fileExists(atPath: script.path) else {
                throw WorkflowError.validation("找不到 CutCLI 脚本：\(script.path)")
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.currentDirectoryURL = toolRoot
            process.arguments = [
                "python3",
                script.path,
                "run",
                "--scenes",
                artifact.scenesFile.path,
                "--name",
                draftName
            ]
            process.environment = Self.processEnvironment()

            let outputPipe = Pipe()
            let errorPipe = Pipe()
            process.standardOutput = outputPipe
            process.standardError = errorPipe

            try process.run()
            process.waitUntilExit()

            let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: outputData, encoding: .utf8) ?? ""
            let errorOutput = String(data: errorData, encoding: .utf8) ?? ""
            let combinedLog = [output, errorOutput].filter { !$0.isEmpty }.joined(separator: "\n")

            let logFile = artifact.folder.appendingPathComponent("pipeline.log")
            try combinedLog.write(to: logFile, atomically: true, encoding: .utf8)

            guard process.terminationStatus == 0 else {
                throw WorkflowError.process("流水线退出码 \(process.terminationStatus)\n\(combinedLog)")
            }

            return GenerationResult(artifact: artifact, log: combinedLog)
        }.value
    }

    private func sanitizedName(_ rawName: String) -> String {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
            .union(.init(charactersIn: "\u{4e00}"..."\u{9fff}"))
        let scalars = trimmed.unicodeScalars.map { scalar in
            allowed.contains(scalar) ? Character(scalar) : "_"
        }
        let collapsed = String(scalars)
            .replacingOccurrences(of: "_+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_-"))
        return String(collapsed.prefix(40))
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter
    }()

    private static var cutCLIToolRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("CutCLITool", isDirectory: true)
    }

    private static func processEnvironment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPaths = [
            "\(home)/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin"
        ]
        let currentPath = environment["PATH"] ?? ""
        environment["PATH"] = (extraPaths + [currentPath])
            .filter { !$0.isEmpty }
            .joined(separator: ":")
        environment["PYTHONUNBUFFERED"] = "1"
        return environment
    }
}

private struct SceneCard: View {
    let index: Int
    @Binding var scene: VideoScene
    let canRemove: Bool
    let onSelectMaterial: () -> Void
    let onAddCopyLine: () -> Void
    let onRemoveCopyLine: (UUID) -> Void
    let onRemoveScene: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Text(String(format: "%02d", index + 1))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(AppColors.background)
                    .frame(width: 34, height: 28)
                    .background(AppColors.accent)
                    .cornerRadius(7)

                VStack(alignment: .leading, spacing: 3) {
                    Text("场景 \(index + 1)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(AppColors.primaryText)
                    Text(materialSummary)
                        .font(.system(size: 12))
                        .foregroundColor(AppColors.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                Button(action: onRemoveScene) {
                    Image(systemName: "trash")
                        .frame(width: 18)
                }
                .buttonStyle(IconOnlyButtonStyle())
                .disabled(!canRemove)
                .help("删除场景")
            }

            HStack(alignment: .center, spacing: 16) {
                Button(action: onSelectMaterial) {
                    Label("选择图片/视频素材", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(CompactToolbarButtonStyle())

                Text("素材名称")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AppColors.primaryText)

                TextField("例如：开场背景、产品特写、结尾画面", text: $scene.materialName)
                    .textFieldStyle(.plain)
                    .foregroundColor(AppColors.primaryText)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(AppColors.input)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(AppColors.border, lineWidth: 1)
                    )
                    .cornerRadius(8)
            }
            .padding(14)
            .background(AppColors.input.opacity(0.62))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(AppColors.border, lineWidth: 1)
            )
            .cornerRadius(8)

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("文案")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AppColors.primaryText)
                Text("每条文案会单独生成配音和字幕，按顺序出现在当前场景中。")
                    .font(.system(size: 11))
                    .foregroundColor(AppColors.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }

            VStack(spacing: 10) {
                ForEach(Array(scene.copyLines.indices), id: \.self) { lineIndex in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(lineIndex + 1)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(AppColors.secondaryText)
                            .frame(width: 26, height: 30)
                            .background(AppColors.input)
                            .cornerRadius(7)

                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $scene.copyLines[lineIndex].text)
                                .font(.system(size: 14))
                                .foregroundColor(AppColors.primaryText)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .frame(minHeight: 62)
                                .scrollContentBackgroundIfAvailable()
                                .background(AppColors.input)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(AppColors.border, lineWidth: 1)
                                )
                                .cornerRadius(8)

                            if scene.copyLines[lineIndex].text.isEmpty {
                                Text("输入这一条字幕/配音文案，例如：第一段展示产品外观。")
                                    .font(.system(size: 14))
                                    .foregroundColor(AppColors.secondaryText.opacity(0.72))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 14)
                                    .allowsHitTesting(false)
                            }
                        }
                        .help("一条文案会生成一段配音和一条字幕。需要多段字幕时点击“添加文案”。")

                        Button {
                            onRemoveCopyLine(scene.copyLines[lineIndex].id)
                        } label: {
                            Image(systemName: "minus")
                                .frame(width: 18)
                        }
                        .buttonStyle(IconOnlyButtonStyle())
                        .disabled(scene.copyLines.count == 1)
                        .help("删除文案")
                    }
                }
            }

            Button(action: onAddCopyLine) {
                Label("添加一条文案", systemImage: "text.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryActionButtonStyle())
        }
        .padding(18)
        .background(AppColors.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(AppColors.border, lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private var materialSummary: String {
        guard let url = scene.materialURL else {
            return "未选择素材"
        }
        if let kind = scene.materialKind {
            return "\(kind.label) · \(url.path)"
        }
        return url.path
    }
}

private enum AppColors {
    static let background = Color(red: 0.047, green: 0.050, blue: 0.058)
    static let topBar = Color(red: 0.070, green: 0.075, blue: 0.086)
    static let bottomBar = Color(red: 0.060, green: 0.064, blue: 0.074).opacity(0.98)
    static let surface = Color(red: 0.084, green: 0.091, blue: 0.106)
    static let input = Color(red: 0.052, green: 0.057, blue: 0.069)
    static let border = Color.white.opacity(0.10)
    static let primaryText = Color(red: 0.93, green: 0.95, blue: 0.94)
    static let secondaryText = Color(red: 0.62, green: 0.66, blue: 0.68)
    static let accent = Color(red: 0.20, green: 0.84, blue: 0.65)
    static let success = Color(red: 0.39, green: 0.86, blue: 0.54)
    static let warning = Color(red: 0.94, green: 0.70, blue: 0.30)
}

private struct PrimaryActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(AppColors.background)
            .padding(.horizontal, 18)
            .frame(height: 42)
            .background(configuration.isPressed ? AppColors.accent.opacity(0.78) : AppColors.accent)
            .cornerRadius(8)
    }
}

private struct SecondaryActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(configuration.isPressed ? AppColors.primaryText : AppColors.accent)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(configuration.isPressed ? AppColors.input.opacity(0.8) : AppColors.input)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(AppColors.border, lineWidth: 1)
            )
            .cornerRadius(8)
    }
}

private struct CompactToolbarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(AppColors.primaryText)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(configuration.isPressed ? AppColors.input.opacity(0.75) : AppColors.input)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(AppColors.border, lineWidth: 1)
            )
            .cornerRadius(8)
    }
}

private struct IconOnlyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(AppColors.secondaryText)
            .frame(width: 34, height: 34)
            .background(configuration.isPressed ? AppColors.input.opacity(0.75) : AppColors.input)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(AppColors.border, lineWidth: 1)
            )
            .cornerRadius(8)
    }
}

private enum WorkflowError: LocalizedError {
    case validation(String)
    case process(String)

    var errorDescription: String? {
        switch self {
        case .validation(let message), .process(let message):
            return message
        }
    }
}

private extension View {
    @ViewBuilder
    func scrollContentBackgroundIfAvailable() -> some View {
        if #available(macOS 13.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
