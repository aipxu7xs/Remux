import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 按钮样式兼容层（iOS 26 Liquid Glass / 低版本系统边框）

private struct NativeButtonStyle: ViewModifier {
    let prominent: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if prominent {
                content.buttonStyle(.glassProminent)
            } else {
                content.buttonStyle(.glass)
            }
        } else {
            if prominent {
                content.buttonStyle(.borderedProminent)
            } else {
                content.buttonStyle(.bordered)
            }
        }
    }
}

private extension View {
    func nativeButton(_ prominent: Bool = false) -> some View {
        modifier(NativeButtonStyle(prominent: prominent))
    }
}

// ============================================================
// 主界面：NavigationStack + List + Section（系统原生结构）
// ============================================================

struct ContentView: View {
    @StateObject private var store = ConversionStore()
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var path = NavigationPath()
    @State private var noticeText: String?
    @State private var searchText = ""

    var body: some View {
        NavigationStack(path: $path) {
            List {
                sourceSection

                if store.jobs.isEmpty {
                    emptySection
                } else {
                    if !filteredActiveJobs.isEmpty {
                        Section("进行中") {
                            ForEach(filteredActiveJobs) { job in
                                NavigationLink(value: job.id) {
                                    JobRow(job: job, store: store)
                                }
                            }
                        }
                    }
                    if !filteredFinishedJobs.isEmpty {
                        Section("已完成") {
                            ForEach(filteredFinishedJobs) { job in
                                NavigationLink(value: job.id) {
                                    JobRow(job: job, store: store)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Remux")
            .navigationDestination(for: UUID.self) { jobID in
                if let job = store.jobs.first(where: { $0.id == jobID }) {
                    JobDetailView(job: job, store: store)
                }
            }
            .searchable(text: $searchText, prompt: "搜索任务")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("从文件 App 选", systemImage: "folder")
                        }
                    } label: {
                        Label("添加", systemImage: "plus")
                    }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: allowedVideoTypes,
                allowsMultipleSelection: true,
                onCompletion: handleFileImporterResult
            )
            .onChange(of: pickerItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                let items = newItems
                pickerItems = []
                Task { await stagePickerItems(items) }
            }
            .alert("提示", isPresented: Binding(
                get: { noticeText != nil },
                set: { if !$0 { noticeText = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(noticeText ?? "")
            }
        }
    }

    // MARK: 选片入口 — 系统 Button + PhotosPicker

    private var sourceSection: some View {
        Section {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .videos) {
                Label("从相册选视频", systemImage: "photo.on.rectangle")
            }
            .nativeButton(true)

            Button {
                showFileImporter = true
            } label: {
                Label("从文件 App 选", systemImage: "folder")
            }
            .nativeButton()
        } header: {
            Text("添加视频")
        } footer: {
            Text("MOV / MKV / AVI / WebM 转 MP4。全程在设备本地完成，视频不会上传。")
        }
    }

    // MARK: 空状态 — ContentUnavailableView

    private var emptySection: some View {
        Section {
            ContentUnavailableView {
                Label("还没有任务", systemImage: "film")
            } description: {
                Text("从上方选一个视频，剩下的交给 Remux")
            }
        }
    }

    // MARK: 过滤

    private var filteredActiveJobs: [ConversionJob] {
        let active = store.jobs.filter {
            $0.state == .importing || $0.state == .pending || $0.state == .running
        }
        guard !searchText.isEmpty else { return active }
        return active.filter { $0.fileName.localizedCaseInsensitiveContains(searchText) }
    }

    private var filteredFinishedJobs: [ConversionJob] {
        let finished = store.jobs.filter {
            $0.state == .done || $0.state == .failed || $0.state == .cancelled
        }
        guard !searchText.isEmpty else { return finished }
        return finished.filter { $0.fileName.localizedCaseInsensitiveContains(searchText) }
    }

    private var allowedVideoTypes: [UTType] {
        var types: [UTType] = [.movie, .video]
        for ext in ["mkv", "avi", "webm", "m4v", "mov", "mp4"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        return types
    }

    // MARK: - 选片后的处理（已修复的导入逻辑，原样保留）

    /// 相册选片：先建占位任务（界面立即有反馈），逐个导入。
    /// 每个 item 用自定义 ImportedVideo，在 Transferable 的 importing 闭包里立刻落盘，
    /// 避免系统临时 URL 在闭包返回后失效。任何失败都写回任务，绝不再静默吞掉。
    private func stagePickerItems(_ items: [PhotosPickerItem]) async {
        for item in items {
            let jobID = store.addImportingJob(fileName: "正在读取视频…")
            do {
                guard let imported = try await item.loadTransferable(type: ImportedVideo.self) else {
                    throw ImportError.emptyResult
                }
                await store.completeImport(jobID: jobID, url: imported.url)
            } catch {
                await store.failImport(jobID: jobID, message: "导入失败：\(error.localizedDescription)")
            }
        }
    }

    private func handleFileImporterResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            for url in urls {
                let jobID = store.addImportingJob(fileName: url.lastPathComponent)
                do {
                    let staged = try stageOneFile(url)
                    store.completeImport(jobID: jobID, url: staged)
                } catch {
                    store.failImport(jobID: jobID, message: "导入失败：\(error.localizedDescription)")
                }
            }
        case .failure(let error):
            noticeText = error.localizedDescription
        }
    }

    /// 文件 App 的 security-scoped URL：复制期间持有访问权，复制到自有目录后再释放。
    private func stageOneFile(_ url: URL) throws -> URL {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        let inbox = FileManager.default.temporaryDirectory
            .appendingPathComponent("Remux/Inbox", isDirectory: true)
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        guard !url.lastPathComponent.isEmpty else { throw ImportError.emptyResult }

        var destination = inbox.appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: destination.path) {
            let base = url.deletingPathExtension().lastPathComponent
            destination = inbox.appendingPathComponent("\(base)-\(UUID().uuidString.prefix(8))")
            if !url.pathExtension.isEmpty {
                destination = destination.appendingPathExtension(url.pathExtension)
            }
        }
        try FileManager.default.copyItem(at: url, to: destination)
        return destination
    }
}

// MARK: - 相册视频导入类型

/// 自定义 Transferable：系统给视频的临时 URL 生命周期很短，必须在 importing 闭包里
/// 立刻复制到 Remux 自有目录。返回的地址稳定，后续 probe / 转换都能用。
private struct ImportedVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            let inbox = FileManager.default.temporaryDirectory
                .appendingPathComponent("Remux/Inbox", isDirectory: true)
            try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
            let name = received.file.lastPathComponent.isEmpty
                ? "video-\(UUID().uuidString.prefix(8)).mov"
                : received.file.lastPathComponent
            let destination = inbox.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: received.file, to: destination)
            return ImportedVideo(url: destination)
        }
    }
}

private enum ImportError: LocalizedError {
    case emptyResult

    var errorDescription: String? {
        switch self {
        case .emptyResult:
            return "系统没有返回视频文件，请确认已允许访问选中的照片"
        }
    }
}

// ============================================================
// 任务行：List 原生行 + swipeActions
// ============================================================

private struct JobRow: View {
    let job: ConversionJob
    @ObservedObject var store: ConversionStore

    private var liveJob: ConversionJob {
        store.jobs.first(where: { $0.id == job.id }) ?? job
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(liveJob.fileName)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Text(liveJob.state.label)
                    .font(.caption)
                    .foregroundStyle(stateColor)
            }
            Text(infoLine)
                .font(.caption)
                .foregroundStyle(.secondary)
            if liveJob.state == .importing || liveJob.state == .running {
                ProgressView(value: liveJob.progress)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                store.remove(job: liveJob)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private var infoLine: String {
        switch liveJob.state {
        case .importing: return "正在导入到 Remux"
        case .failed: return liveJob.errorMessage ?? "导入失败"
        default: break
        }
        guard let info = liveJob.mediaInfo else { return "正在识别…" }
        return "\(liveJob.mode.label) · \(info.resolutionText) · \(info.durationText) · \(info.sizeText)"
    }

    private var stateColor: Color {
        switch liveJob.state {
        case .importing: return .blue
        case .pending, .cancelled: return .secondary
        case .running: return .blue
        case .done: return .green
        case .failed: return .red
        }
    }
}

// ============================================================
// 详情页：Form + Section + LabeledContent
// ============================================================

private struct JobDetailView: View {
    let job: ConversionJob
    @ObservedObject var store: ConversionStore

    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false
    @State private var noticeText: String?

    private var liveJob: ConversionJob {
        store.jobs.first(where: { $0.id == job.id }) ?? job
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("状态", value: liveJob.state.label)
                LabeledContent("模式", value: liveJob.mode.label)
                if let info = liveJob.mediaInfo {
                    LabeledContent("时长", value: info.durationText)
                    LabeledContent("大小", value: info.sizeText)
                }
            } header: {
                Text("文件")
            }

            if let info = liveJob.mediaInfo {
                Section("媒体信息") {
                    LabeledContent("格式", value: info.formatName.isEmpty ? "未知" : info.formatName)
                    if let video = info.videoStreams.first {
                        LabeledContent("画面", value: "\(video.codec) · \(video.width)×\(video.height)")
                    }
                    ForEach(info.audioStreams) { audio in
                        LabeledContent("声音", value: audio.displayName)
                    }
                    if !info.subtitleStreams.isEmpty {
                        LabeledContent("字幕", value: "\(info.subtitleStreams.count) 条 · 转换后不保留")
                    }
                }

                if info.audioStreams.count > 1 {
                    Section("音轨") {
                        Picker("选择音轨", selection: Binding(
                            get: { liveJob.audioTrackIndex },
                            set: { store.updateAudioTrack(job: liveJob, audioTrackIndex: $0) }
                        )) {
                            ForEach(info.audioStreams) { stream in
                                Text(stream.displayName).tag(Optional(stream.index))
                            }
                        }
                        .disabled(liveJob.state == .running || liveJob.state == .done)
                    }
                }
            }

            if liveJob.state == .failed, let message = liveJob.errorMessage {
                Section("错误") {
                    Text(message)
                        .foregroundStyle(.red)
                }
            }

            Section {
                switch liveJob.state {
                case .importing:
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text("正在导入…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                case .pending, .failed, .cancelled:
                    Button("开始转换") { store.start(job: liveJob) }
                        .nativeButton(true)
                case .running:
                    ProgressView(value: liveJob.progress)
                    Button("取消", role: .destructive) { store.cancel(job: liveJob) }
                case .done:
                    Button {
                        Task { await saveToPhotos() }
                    } label: {
                        Label("存入相册", systemImage: "square.and.arrow.down")
                    }
                    .nativeButton(true)
                    if let url = store.shareURL(job: liveJob) {
                        ShareLink(item: url) {
                            Label("分享", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }

            Section {
                Button("删除任务", role: .destructive) {
                    showDeleteConfirm = true
                }
            }
        }
        .navigationTitle("任务详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("删除任务", role: .destructive) {
                        showDeleteConfirm = true
                    }
                } label: {
                    Label("更多", systemImage: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog("删除这个任务？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                store.remove(job: liveJob)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
        .alert("提示", isPresented: Binding(
            get: { noticeText != nil },
            set: { if !$0 { noticeText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(noticeText ?? "")
        }
    }

    private func saveToPhotos() async {
        do {
            try await store.saveToPhotos(job: liveJob)
            noticeText = "已存入相册"
        } catch {
            noticeText = error.localizedDescription
        }
    }
}
