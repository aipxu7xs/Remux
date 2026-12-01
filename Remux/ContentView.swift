import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var store = ConversionStore()
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var path = NavigationPath()
    @State private var noticeText: String?

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                GlassBackgroundView()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        headerView
                        sourceButtonsView
                        if store.jobs.isEmpty {
                            emptyHintView
                        } else {
                            jobListView
                        }
                        footerView
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
            }
            .navigationDestination(for: UUID.self) { jobID in
                if let job = store.jobs.first(where: { $0.id == jobID }) {
                    JobDetailView(job: job, store: store)
                }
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

    // MARK: - 顶部

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Remux")
                .font(.largeTitle.bold())
            Text("把视频变成 iPhone 能播的格式")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 选片入口

    private var sourceButtonsView: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.blue.opacity(0.9))
                    Image(systemName: "film")
                        .font(.title3)
                        .foregroundStyle(.white)
                }
                .frame(width: 38, height: 38)
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.45), lineWidth: 1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("本地转换，不上传")
                        .font(.subheadline.weight(.semibold))
                    Text("MOV / MKV / AVI 通用")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.75), lineWidth: 1)
            }

            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .videos) {
                HStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle")
                    Text("从相册选视频")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(14)
                .background(Color.blue.opacity(0.88), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.5), lineWidth: 1)
                }
            }

            Button {
                showFileImporter = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "folder")
                        .foregroundStyle(.blue)
                    Text("从文件 App 选")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
                }
            }
        }
        .onChange(of: pickerItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            let items = newItems
            pickerItems = []
            Task { await stagePickerItems(items) }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: allowedVideoTypes,
            allowsMultipleSelection: true,
            onCompletion: handleFileImporterResult
        )
    }

    /// fileImporter 接受的视频类型：系统通用类型再加 mkv / avi / webm 这类扩展名类型
    private var allowedVideoTypes: [UTType] {
        var types: [UTType] = [.movie, .video]
        for ext in ["mkv", "avi", "webm", "m4v", "mov", "mp4"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        return types
    }

    // MARK: - 空状态

    private var emptyHintView: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                Image(systemName: "film")
                    .font(.system(size: 26))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 60, height: 60)
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
            }
            Text("还没有任务")
                .font(.subheadline.weight(.semibold))
            Text("选一个视频开始转换")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }

    // MARK: - 任务列表

    private var activeJobs: [ConversionJob] {
        store.jobs.filter { $0.state == .pending || $0.state == .running }
    }

    private var finishedJobs: [ConversionJob] {
        store.jobs.filter { $0.state == .done || $0.state == .failed || $0.state == .cancelled }
    }

    private var jobListView: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !activeJobs.isEmpty {
                sectionTitle("进行中")
                ForEach(activeJobs) { job in
                    JobRowView(job: job, store: store) {
                        path.append(job.id)
                    }
                }
            }
            if !finishedJobs.isEmpty {
                sectionTitle("已完成")
                ForEach(finishedJobs) { job in
                    JobRowView(job: job, store: store) {
                        path.append(job.id)
                    }
                }
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    // MARK: - 页脚

    private var footerView: some View {
        HStack(spacing: 5) {
            Image(systemName: "lock.fill")
                .font(.caption2)
            Text("视频全程留在你的设备")
                .font(.caption)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    // MARK: - 选片后的处理（逻辑未改）

    /// 相册选来的视频先取到临时文件，再复制到 Remux 自己的暂存目录，保证之后 probe 和转换时文件还在
    private func stagePickerItems(_ items: [PhotosPickerItem]) async {
        var urls: [URL] = []
        for item in items {
            if let url = try? await item.loadTransferable(type: URL.self) {
                urls.append(url)
            }
        }
        store.addFiles(stageIntoTempDirectory(urls))
    }

    private func handleFileImporterResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var staged: [URL] = []
            for url in urls {
                // 文件 App 给的是 security-scoped URL，复制期间必须持有访问权
                let didAccess = url.startAccessingSecurityScopedResource()
                defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
                staged += stageIntoTempDirectory([url])
            }
            store.addFiles(staged)
        case .failure(let error):
            noticeText = error.localizedDescription
        }
    }

    /// 把一批文件复制到临时目录下的 Remux/Inbox，保留原文件名，同名时加后缀区分
    private func stageIntoTempDirectory(_ urls: [URL]) -> [URL] {
        let inbox = FileManager.default.temporaryDirectory
            .appendingPathComponent("Remux/Inbox", isDirectory: true)
        try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        var staged: [URL] = []
        for url in urls {
            guard !url.lastPathComponent.isEmpty else { continue }
            var destination = inbox.appendingPathComponent(url.lastPathComponent)
            if FileManager.default.fileExists(atPath: destination.path) {
                let base = url.deletingPathExtension().lastPathComponent
                let suffix = String(UUID().uuidString.prefix(8))
                destination = inbox.appendingPathComponent("\(base)-\(suffix)")
                if !url.pathExtension.isEmpty {
                    destination = destination.appendingPathExtension(url.pathExtension)
                }
            }
            if (try? FileManager.default.copyItem(at: url, to: destination)) != nil {
                staged.append(destination)
            }
        }
        return staged
    }
}

// MARK: - 玻璃背景

private struct GlassBackgroundView: View {
    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
            Circle()
                .fill(Color.blue.opacity(0.13))
                .frame(width: 240, height: 240)
                .offset(x: -130, y: -240)
                .blur(radius: 12)
            Circle()
                .fill(Color.purple.opacity(0.10))
                .frame(width: 200, height: 200)
                .offset(x: 150, y: -140)
                .blur(radius: 12)
            Circle()
                .fill(Color.green.opacity(0.08))
                .frame(width: 200, height: 200)
                .offset(x: -140, y: 300)
                .blur(radius: 12)
        }
        .ignoresSafeArea()
    }
}

// MARK: - 任务行（玻璃卡片）

private struct JobRowView: View {
    let job: ConversionJob
    @ObservedObject var store: ConversionStore
    let onOpen: () -> Void

    @State private var alertText: String?

    private var liveJob: ConversionJob {
        store.jobs.first(where: { $0.id == job.id }) ?? job
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(liveJob.fileName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                StatusBadge(state: liveJob.state)
            }
            Text(infoLine)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                ModeBadge(mode: liveJob.mode)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            if liveJob.state == .running {
                ProgressView(value: liveJob.progress)
                    .tint(.blue)
                HStack {
                    Text("\(Int(liveJob.progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("取消") { store.cancel(job: liveJob) }
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            if liveJob.state == .done {
                HStack(spacing: 8) {
                    Button {
                        Task { await saveToPhotos() }
                    } label: {
                        Text("存入相册")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(Color.blue.opacity(0.9), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .foregroundStyle(.white)
                    }
                    if let url = store.shareURL(job: liveJob) {
                        ShareLink(item: url) {
                            Text("分享")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .foregroundStyle(.blue)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.8), lineWidth: 1)
                                }
                        }
                    }
                }
            }
            if liveJob.state == .failed, let message = liveJob.errorMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.8), lineWidth: 1)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .alert("提示", isPresented: Binding(
            get: { alertText != nil },
            set: { if !$0 { alertText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertText ?? "")
        }
    }

    private var infoLine: String {
        guard let info = liveJob.mediaInfo else { return "正在识别…" }
        return "\(info.resolutionText) · \(info.durationText) · \(info.sizeText)"
    }

    private func saveToPhotos() async {
        do {
            try await store.saveToPhotos(job: liveJob)
            alertText = "已存入相册"
        } catch {
            alertText = error.localizedDescription
        }
    }
}

// MARK: - 任务详情

private struct JobDetailView: View {
    let job: ConversionJob
    @ObservedObject var store: ConversionStore

    @Environment(\.dismiss) private var dismiss
    @State private var alertText: String?

    private var liveJob: ConversionJob {
        store.jobs.first(where: { $0.id == job.id }) ?? job
    }

    var body: some View {
        ZStack {
            GlassBackgroundView()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    detailCard
                    if liveJob.state == .running {
                        runningCard
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle("任务详情")
        .navigationBarTitleDisplayMode(.inline)
        .alert("提示", isPresented: Binding(
            get: { alertText != nil },
            set: { if !$0 { alertText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertText ?? "")
        }
    }

    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(liveJob.fileName)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            Text(infoLine)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 7) {
                ModeBadge(mode: liveJob.mode)
                StatusBadge(state: liveJob.state)
            }

            Divider()

            if let info = liveJob.mediaInfo {
                VStack(alignment: .leading, spacing: 7) {
                    infoRow("格式", info.formatName.isEmpty ? "未知" : info.formatName)
                    if let video = info.videoStreams.first {
                        infoRow("画面", "\(video.codec) · \(video.width)×\(video.height)")
                    }
                    ForEach(info.audioStreams) { audio in
                        infoRow("声音", audio.displayName)
                    }
                    if !info.subtitleStreams.isEmpty {
                        infoRow("字幕", "\(info.subtitleStreams.count) 条 · 不保留", warning: true)
                    }
                }
            } else {
                Text("还没识别出媒体信息")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let info = liveJob.mediaInfo, info.audioStreams.count > 1 {
                Divider()
                Text("音轨")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("音轨", selection: Binding(
                    get: { liveJob.audioTrackIndex },
                    set: { store.updateAudioTrack(job: liveJob, audioTrackIndex: $0) }
                )) {
                    ForEach(info.audioStreams) { stream in
                        Text(stream.displayName).tag(Optional(stream.index))
                    }
                }
                .pickerStyle(.menu)
                .disabled(liveJob.state == .running || liveJob.state == .done)
            }

            Divider()

            HStack(spacing: 8) {
                switch liveJob.state {
                case .pending, .failed, .cancelled:
                    Button("开始转换") { store.start(job: liveJob) }
                        .buttonStyle(.borderedProminent)
                case .running:
                    Button("取消", role: .destructive) { store.cancel(job: liveJob) }
                        .buttonStyle(.bordered)
                case .done:
                    Button { Task { await saveToPhotos() } } label: {
                        Text("存入相册")
                    }
                    .buttonStyle(.borderedProminent)
                    if let url = store.shareURL(job: liveJob) {
                        ShareLink(item: url) { Text("分享") }
                            .buttonStyle(.bordered)
                    }
                }
                Spacer()
                Button("删除", role: .destructive) {
                    store.remove(job: liveJob)
                    dismiss()
                }
                .buttonStyle(.bordered)
            }
            .font(.subheadline)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.85), lineWidth: 1)
        }
    }

    private var runningCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("转换中 \(Int(liveJob.progress * 100))%")
                .font(.caption)
                .foregroundStyle(.secondary)
            ProgressView(value: liveJob.progress)
                .tint(.blue)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.8), lineWidth: 1)
        }
    }

    private var infoLine: String {
        guard let info = liveJob.mediaInfo else { return "正在识别…" }
        return "\(info.resolutionText) · \(info.durationText) · \(info.sizeText)"
    }

    private func infoRow(_ label: String, _ value: String, warning: Bool = false) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .foregroundStyle(warning ? .orange : .primary)
        }
        .font(.caption)
    }

    private func saveToPhotos() async {
        do {
            try await store.saveToPhotos(job: liveJob)
            alertText = "已存入相册"
        } catch {
            alertText = error.localizedDescription
        }
    }
}

// MARK: - 状态徽章

private struct StatusBadge: View {
    let state: JobState

    var body: some View {
        Text(state.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: Capsule())
            .foregroundStyle(color)
    }

    private var color: Color {
        switch state {
        case .pending: return .secondary
        case .running: return .blue
        case .done: return .green
        case .failed: return .red
        case .cancelled: return .secondary
        }
    }
}

private struct ModeBadge: View {
    let mode: ConversionMode

    var body: some View {
        Text(mode.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.green.opacity(0.14), in: Capsule())
            .foregroundStyle(Color(red: 0.06, green: 0.43, blue: 0.34))
    }
}
