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
// 首页：像原版一样，一个大入口「选一个视频」+ 最近导入的文件
// ============================================================

struct ContentView: View {
    @StateObject private var store = ConversionStore()
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var path = NavigationPath()
    @State private var noticeText: String?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                sourceSection
                recentSection
            }
            .navigationTitle("秒转")
            .navigationDestination(for: UUID.self) { jobID in
                if let job = store.jobs.first(where: { $0.id == jobID }) {
                    JobFlowView(job: job, store: store)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("从文件选", systemImage: "folder")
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

    // MARK: 主入口
    private var sourceSection: some View {
        Section {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .videos) {
                HStack(spacing: 14) {
                    Image(systemName: "video.badge.plus")
                        .font(.system(size: 26, weight: .medium))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("选一个视频")
                            .font(.headline)
                        Text("MKV / AVI 转 MP4，几秒就好")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.tertiary)
                        .font(.caption)
                }
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)

            Button {
                showFileImporter = true
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "folder")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("从「文件」选")
                            .font(.headline)
                        Text("也支持 MOV / WebM / M4V")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.tertiary)
                        .font(.caption)
                }
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
        } header: {
            Text("从这里开始")
        } footer: {
            Text("全程在这台 iPhone 上完成，视频不上传。画面和声音原样保留，画质不变。")
        }
    }

    // MARK: 最近导入
    private var recentSection: some View {
        Section {
            if store.jobs.isEmpty {
                ContentUnavailableView {
                    Label("还没有视频", systemImage: "film.stack")
                } description: {
                    Text("点上面「选一个视频」，剩下的交给秒转")
                }
            } else {
                ForEach(store.jobs) { job in
                    NavigationLink(value: job.id) {
                        RecentJobRow(job: job, store: store)
                    }
                }
            }
        } header: {
            Text("最近导入的文件")
        }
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

    // MARK: - 选片后的处理（导入逻辑沿用已修好的版本，选片后立刻进详情）

    private func stagePickerItems(_ items: [PhotosPickerItem]) async {
        for item in items {
            let jobID = store.addImportingJob(fileName: "正在读取视频…")
            await MainActor.run { path.append(jobID) }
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
                path.append(jobID)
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

private struct ImportedVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            let inbox = FileManager.default.temporaryDirectory
                .appendingPathComponent("Remux/Inbox", isDirectory: true)
            try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let safeName = "import-\(UUID().uuidString).\(ext)"
            let destination = inbox.appendingPathComponent(safeName)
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
// 最近文件列表行
// ============================================================

private struct RecentJobRow: View {
    let job: ConversionJob
    @ObservedObject var store: ConversionStore

    private var liveJob: ConversionJob {
        store.jobs.first(where: { $0.id == job.id }) ?? job
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(liveJob.fileName)
                    .font(.body)
                    .lineLimit(1)
                Spacer()
                if liveJob.state == .done {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }
            HStack(spacing: 8) {
                Text(liveJob.state.label)
                if let info = liveJob.mediaInfo {
                    Text("·")
                    Text(info.durationText)
                    Text("·")
                    Text(info.resolutionText)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(.vertical, 2)
    }
}

// ============================================================
// 任务向导页：按状态渲染成 识别 → 开始之前 → 转换 → 完成/失败
// ============================================================

private struct JobFlowView: View {
    let job: ConversionJob
    @ObservedObject var store: ConversionStore

    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false
    @State private var noticeText: String?

    private var liveJob: ConversionJob {
        store.jobs.first(where: { $0.id == job.id }) ?? job
    }

    var body: some View {
        content
            .navigationTitle("任务详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("重新识别", systemImage: "arrow.triangle.2.circlepath") {
                            store.reprobe(job: liveJob)
                        }
                        Button("删除任务", systemImage: "trash", role: .destructive) {
                            showDeleteConfirm = true
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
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

    @ViewBuilder
    private var content: some View {
        switch liveJob.state {
        case .importing:
            preparingView
        case .pending:
            if liveJob.mediaInfo == nil {
                recognizingView
            } else {
                readyView
            }
        case .running:
            runningView
        case .done:
            doneView
        case .failed:
            failedView
        case .cancelled:
            cancelledView
        }
    }

    // ① 正在准备文件
    private var preparingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text("正在准备文件")
                .font(.headline)
            Text("正在读取「\(liveJob.fileName)」")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    // ② 正在识别
    private var recognizingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text("正在识别")
                .font(.headline)
            Text("正在这台 iPhone 上看格式，识别全程在本机完成")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    // ③ 开始之前：识别结果 + 转换方式 + 开始按钮
    private var readyView: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "film")
                        .font(.title2)
                        .foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(liveJob.fileName)
                            .font(.headline)
                            .lineLimit(2)
                        if let info = liveJob.mediaInfo {
                            Text("\(info.resolutionText) · \(info.durationText) · \(info.sizeText)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("这个文件")
            }

            Section {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: liveJob.mode == .remux ? "bolt.fill" : "gearshape.2.fill")
                        .font(.title2)
                        .foregroundStyle(liveJob.mode == .remux ? .green : .orange)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(modeHeadline)
                            .font(.headline)
                        Text(modeDetail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("开始之前")
            } footer: {
                Text("画面和声音都原样保留，画质和原文件完全一样。")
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
                    if info.audioStreams.count > 1 {
                        Picker("用哪条声音", selection: Binding(
                            get: { liveJob.audioTrackIndex },
                            set: { store.updateAudioTrack(job: liveJob, audioTrackIndex: $0) }
                        )) {
                            ForEach(info.audioStreams) { stream in
                                Text(stream.displayName).tag(Optional(stream.index))
                            }
                        }
                    }
                    if !info.subtitleStreams.isEmpty {
                        LabeledContent("字幕", value: "\(info.subtitleStreams.count) 条 · 不保留")
                    }
                }
            }

            Section {
                Button {
                    store.start(job: liveJob)
                } label: {
                    Label("开始", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .nativeButton(true)
            } footer: {
                Text("可以切到别的 App，转换会继续")
            }
        }
    }

    // ④ 转换中
    private var runningView: some View {
        VStack(spacing: 20) {
            Image(systemName: liveJob.mode == .remux ? "bolt.fill" : "gearshape.2.fill")
                .font(.system(size: 52))
                .foregroundStyle(liveJob.mode == .remux ? .green : .orange)

            Text(liveJob.mode == .remux ? "正在换壳" : "正在逐帧转换视频")
                .font(.title3)
                .fontWeight(.semibold)

            ProgressView(value: liveJob.progress)
                .progressViewStyle(.linear)

            Text("可以切到别的 App，转换会继续")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Spacer()

            Button("取消转换", role: .destructive) {
                store.cancel(job: liveJob)
            }
            .nativeButton()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // ⑤ 完成
    private var doneView: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)

            Text("转好了")
                .font(.title2)
                .fontWeight(.semibold)

            Text("文件已经存好，可以随时取用")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let url = store.shareURL(job: liveJob) {
                ShareLink(item: url) {
                    Label("分享这个文件", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .nativeButton(true)
            }

            Button {
                Task { await saveToPhotos() }
            } label: {
                Label("存到相册", systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .nativeButton()

            Spacer()

            Button("再转一个") { dismiss() }
                .nativeButton()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // ⑥ 失败：给明确引导，而不是干巴巴一句错误
    private var failedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 52))
                .foregroundStyle(.orange)

            Text("读不出这个文件的格式信息")
                .font(.title3)
                .fontWeight(.semibold)

            Text(failureGuidance)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let message = liveJob.errorMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            if liveJob.sourceURL != nil {
                Button {
                    store.reprobe(job: liveJob)
                } label: {
                    Label("重新识别", systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity)
                }
                .nativeButton(true)
            }

            Button("回首页重新选文件") { dismiss() }
                .nativeButton()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var cancelledView: some View {
        VStack(spacing: 18) {
            Image(systemName: "stop.circle")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("已取消")
                .font(.title3)
                .fontWeight(.semibold)
            Spacer()
            Button("回首页") { dismiss() }
                .nativeButton()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 文案

    private var modeHeadline: String {
        switch liveJob.mode {
        case .remux: return "几秒就好 · 画质不变"
        case .audioOnly: return "声音换通用格式 · 画质不变"
        case .fullReencode: return "要逐帧转换，多等一会儿"
        }
    }

    private var modeDetail: String {
        switch liveJob.mode {
        case .remux: return "只换容器，画面和声音原样搬过去，一帧都没动"
        case .audioOnly: return "画面原样复制，只把声音转成通用格式"
        case .fullReencode: return "画面本身 iPhone 放不了，要一帧一帧转换，画质不变"
        }
    }

    private var failureGuidance: String {
        "多半不是文件坏了，是 iPhone 不认这种格式：MKV、AVI、FLV、WEBM 自带的播放器放不了。点「重新识别」再试一次，或回首页换个视频。"
    }

    private func saveToPhotos() async {
        do {
            try await store.saveToPhotos(job: liveJob)
            noticeText = "已存到相册"
        } catch {
            noticeText = error.localizedDescription
        }
    }
}
