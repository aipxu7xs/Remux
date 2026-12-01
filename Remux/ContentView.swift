import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var store = ConversionStore()
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var expandedJobID: UUID?
    @State private var noticeText: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerView
                sourceButtonsView
                if store.jobs.isEmpty {
                    emptyHintView
                } else {
                    jobListView
                }
                footerView
            }
            .padding()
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

    // MARK: - 顶部

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Remux")
                .font(.largeTitle.bold())
            Text("把视频转成 iPhone 自带播放器能打开的格式。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }

    // MARK: - 选片入口

    private var sourceButtonsView: some View {
        VStack(spacing: 12) {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .videos) {
                Label("从相册选视频", systemImage: "photo.on.rectangle")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accentColor)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            Button {
                showFileImporter = true
            } label: {
                Label("从文件 App 选", systemImage: "folder")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .foregroundStyle(.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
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

    // MARK: - 任务列表

    private var emptyHintView: some View {
        Text("还没有任务。挑一个视频，剩下的交给 Remux。")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var jobListView: some View {
        VStack(spacing: 12) {
            ForEach(store.jobs) { job in
                JobRowView(
                    job: job,
                    store: store,
                    isExpanded: expandedJobID == job.id,
                    onToggleExpand: {
                        withAnimation {
                            expandedJobID = (expandedJobID == job.id) ? nil : job.id
                        }
                    }
                )
            }
        }
    }

    private var footerView: some View {
        Text("转换全程在手机本地进行，不会上传你的视频。")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }

    // MARK: - 选片后的处理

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

// MARK: - 任务行

private struct JobRowView: View {
    let job: ConversionJob
    @ObservedObject var store: ConversionStore
    let isExpanded: Bool
    let onToggleExpand: () -> Void

    @State private var alertText: String?

    /// 列表里的 live 副本：store 更新后这里跟着变
    private var liveJob: ConversionJob {
        store.jobs.first(where: { $0.id == job.id }) ?? job
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            summaryView
            if liveJob.state == .running {
                ProgressView(value: liveJob.progress) {
                    Text("转换中 \(Int(liveJob.progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if liveJob.state == .failed, let message = liveJob.errorMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if isExpanded {
                Divider()
                detailView
                actionButtonsView
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .alert("提示", isPresented: Binding(
            get: { alertText != nil },
            set: { if !$0 { alertText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertText ?? "")
        }
    }

    private var summaryView: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(liveJob.fileName)
                    .font(.headline)
                    .lineLimit(1)
                Text(infoLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    modeBadge
                    Text(liveJob.state.label)
                        .font(.caption2)
                        .foregroundStyle(stateColor)
                }
            }
            Spacer()
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .foregroundStyle(.secondary)
                .font(.caption)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleExpand)
    }

    private var infoLine: String {
        guard let info = liveJob.mediaInfo else { return "正在识别…" }
        return "\(info.resolutionText) · \(info.durationText) · \(info.sizeText)"
    }

    private var modeBadge: some View {
        Text(liveJob.mode.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(modeBadgeColor.opacity(0.15))
            .foregroundStyle(modeBadgeColor)
            .clipShape(Capsule())
    }

    private var modeBadgeColor: Color {
        switch liveJob.mode {
        case .remux: return .green
        case .audioOnly: return .orange
        case .fullReencode: return .blue
        }
    }

    private var stateColor: Color {
        switch liveJob.state {
        case .pending: return .secondary
        case .running: return .accentColor
        case .done: return .green
        case .failed: return .red
        case .cancelled: return .secondary
        }
    }

    // MARK: - 展开详情

    private var detailView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let info = liveJob.mediaInfo {
                mediaInfoLines(info)
                if info.audioStreams.count > 1 {
                    audioPicker(info)
                }
                if !info.subtitleStreams.isEmpty {
                    Label("本片带字幕轨，转换后字幕不会保留", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } else {
                Text("还没识别出媒体信息")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func mediaInfoLines(_ info: MediaInfo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("格式：\(info.formatName.isEmpty ? "未知" : info.formatName)")
            if let video = info.videoStreams.first {
                Text("画面：\(video.codec) \(video.width)×\(video.height)")
            }
            ForEach(info.audioStreams) { audio in
                Text("声音：\(audio.displayName)")
            }
            if !info.subtitleStreams.isEmpty {
                Text("字幕：\(info.subtitleStreams.count) 条")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func audioPicker(_ info: MediaInfo) -> some View {
        Picker("音轨", selection: Binding(
            get: { liveJob.audioTrackIndex },
            set: { store.updateAudioTrack(job: liveJob, audioTrackIndex: $0) }
        )) {
            ForEach(info.audioStreams) { stream in
                Text(stream.displayName).tag(Optional(stream.index))
            }
        }
        .pickerStyle(.menu)
        .font(.caption)
        .disabled(liveJob.state == .running || liveJob.state == .done)
    }

    // MARK: - 操作按钮

    private var actionButtonsView: some View {
        HStack(spacing: 10) {
            switch liveJob.state {
            case .pending, .failed, .cancelled:
                Button("开始转换") {
                    store.start(job: liveJob)
                }
                .buttonStyle(.borderedProminent)
            case .running:
                Button("取消", role: .destructive) {
                    store.cancel(job: liveJob)
                }
                .buttonStyle(.bordered)
            case .done:
                Button("存入相册") {
                    Task { await saveToPhotos() }
                }
                .buttonStyle(.borderedProminent)
                if let url = store.shareURL(job: liveJob) {
                    ShareLink(item: url) {
                        Text("分享")
                    }
                    .buttonStyle(.bordered)
                }
            }
            Spacer()
            Button("删除", role: .destructive) {
                store.remove(job: liveJob)
            }
            .buttonStyle(.bordered)
        }
        .font(.subheadline)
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
