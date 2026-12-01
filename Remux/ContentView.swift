import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 主题（照抄原版秒转：近黑底 + 青绿主色）

private extension Color {
    static let appMint = Color(red: 0.306, green: 0.804, blue: 0.706)
}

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
// 功能定义（名称/文案全部取自原版 Formify 官方描述与本地化字符串）
// ============================================================

private struct Feature: Identifiable {
    let id: String
    let name: String
    let icon: String
    let kicker: String
    let title: String
    let desc: String
    let tags: [String]
}

private struct FeatureID: Hashable {
    let id: String
    init(_ id: String) { self.id = id }
}

private let videoFeatures: [Feature] = [
    Feature(id: "audio", name: "提取音频", icon: "waveform",
            kicker: "MP3 · M4A · WAV · FLAC · ALAC",
            title: "提取音频\n格式随便转",
            desc: "视频里的声音一键存成 MP3，五种音频格式互转，无损也行。",
            tags: ["提取音频", "五种格式互转", "无损"]),
    Feature(id: "gif", name: "视频转 GIF", icon: "photo",
            kicker: "视频 → GIF",
            title: "截一段\n做成 GIF",
            desc: "表情包自己做：挑一段、选大小和帧率，发出去就会动。最长 10 秒。",
            tags: ["最长 10 秒", "四档大小"]),
    Feature(id: "livephoto", name: "视频转实况照片", icon: "photo.circle",
            kicker: "视频 → 实况照片",
            title: "视频变成\n实况照片",
            desc: "挑一刻当封面，前后各一秒半，存进相册，按住就会动。",
            tags: ["存进相册", "按住会动"]),
    Feature(id: "ringtone", name: "做成铃声", icon: "bell",
            kicker: "视频 → 铃声",
            title: "挑一段\n做铃声",
            desc: "从视频或歌里截一段，30 秒以内，自动挑好最响的那段。",
            tags: ["最长 30 秒", "自动挑最响"])
]

private let photoFeatures: [Feature] = [
    Feature(id: "pdf", name: "照片转 PDF", icon: "doc.on.doc",
            kicker: "照片 → PDF",
            title: "多张照片\n合成一份 PDF",
            desc: "版式照原件，字重新打；多张照片合成一份，A4 打印原大。",
            tags: ["多张合成", "A4 版式"]),
    Feature(id: "ocr", name: "识别文字", icon: "text.viewfinder",
            kicker: "照片 → 文字",
            title: "照片里的字\n变成真文字",
            desc: "认出来的字能存成文本、表格或可搜索的 PDF，全程在本机，不用联网。",
            tags: ["离线识别", "可搜索 PDF", "表格"]),
    Feature(id: "jpeg", name: "HEIC 转 JPEG", icon: "camera",
            kicker: "HEIC → JPEG",
            title: "iPhone 照片\n发给谁都能开",
            desc: "iPhone 拍的 HEIC 转成通用 JPEG，画质不变，发给谁都能打开。",
            tags: ["通用格式", "画质不变"]),
    Feature(id: "idphoto", name: "裁证件照", icon: "crop",
            kicker: "照片 → 证件",
            title: "自己框一下\n裁出证件",
            desc: "拖四个角自己框，正反面拼一页，A4 打印原大。",
            tags: ["自己框", "正反面拼页"])
]

private let fileFeatures: [Feature] = [
    Feature(id: "unzip", name: "解压缩", icon: "archivebox",
            kicker: "ZIP · RAR · 7z",
            title: "压缩包\n打得开",
            desc: "ZIP、RAR、7z 都打得开，带密码的也能试着解。",
            tags: ["RAR / 7z", "支持密码"]),
    Feature(id: "wifi", name: "和电脑互传", icon: "wifi",
            kicker: "Wi‑Fi 直传",
            title: "同一个 Wi‑Fi\n互传文件",
            desc: "点开始，这台 iPhone 在 Wi‑Fi 里开个小网页，电脑用浏览器打开就能互传，不经过服务器。",
            tags: ["不联网", "不经过服务器"])
]

private func feature(by id: String) -> Feature? {
    (videoFeatures + photoFeatures + fileFeatures).first { $0.id == id }
}

// ============================================================
// 首页：原版功能矩阵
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
                heroSection
                featureSection("视频 · 让视频哪儿都能播", features: videoFeatures)
                featureSection("照片 · 图片也能处理", features: photoFeatures)
                featureSection("文件 · 更多工具", features: fileFeatures)
                recentSection
            }
            .navigationTitle("秒转")
            .navigationDestination(for: UUID.self) { jobID in
                if let job = store.jobs.first(where: { $0.id == jobID }) {
                    JobFlowView(job: job, store: store)
                }
            }
            .navigationDestination(for: FeatureID.self) { route in
                if let f = feature(by: route.id) {
                    FeatureView(feature: f)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: FeatureID("wifi")) {
                        Label("互传", systemImage: "wifi")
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
        .preferredColorScheme(.dark)
        .tint(.appMint)
    }

    // MARK: 主入口「选一个视频」——唯一真实可用的转换入口
    private var heroSection: some View {
        Section {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .videos) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("MKV · AVI · WMV · FLV · WEBM → MP4")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("打不开的视频\n几秒变 MP4")
                        .font(.system(size: 30, weight: .bold))
                        .lineSpacing(2)
                    HStack(spacing: 8) {
                        TagPill("几秒就好")
                        TagPill("画质不变")
                        TagPill("全程本地")
                    }
                    HStack {
                        Text("选一个视频")
                            .fontWeight(.semibold)
                        Spacer()
                        Image(systemName: "arrow.right")
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.appMint)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)

            Button {
                showFileImporter = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "folder")
                        .foregroundStyle(Color.appMint)
                    Text("从「文件」选视频")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
        } header: {
            Text("从这里开始")
        } footer: {
            Text("全程在这台 iPhone 上完成，视频不上传。画面和声音原样保留，画质不变。")
        }
    }

    private func featureSection(_ title: String, features: [Feature]) -> some View {
        Section(title) {
            ForEach(features) { f in
                NavigationLink(value: FeatureID(f.id)) {
                    HStack(spacing: 14) {
                        Image(systemName: f.icon)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Color.appMint)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(f.name)
                                .font(.body)
                            Text(f.kicker)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
    }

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
        for ext in ["mkv", "avi", "webm", "m4v", "mov", "mp4", "wmv", "flv", "ts"] {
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

// MARK: - 胶囊标签（原版标签样式）

private struct TagPill: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.appMint.opacity(0.18))
            .foregroundStyle(Color.appMint)
            .clipShape(Capsule())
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
                        .foregroundStyle(Color.appMint)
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
// 功能页框架：每个入口都有原版风格的界面（转换能力后续接入）
// ============================================================

private struct FeatureView: View {
    let feature: Feature

    @State private var pickedText: String?
    @State private var showNotice = false
    @State private var showFileImporter = false
    @State private var pickerItems: [PhotosPickerItem] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(feature.kicker)
                    .font(.caption)
                    .foregroundStyle(Color.appMint)

                Text(feature.title)
                    .font(.system(size: 34, weight: .bold))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    ForEach(feature.tags, id: \.self) { TagPill($0) }
                }

                Text(feature.desc)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    Text("选文件").font(.headline)
                    PhotosPicker(selection: $pickerItems, maxSelectionCount: 10) {
                        HStack(spacing: 12) {
                            Image(systemName: "photo.on.rectangle")
                                .foregroundStyle(Color.appMint)
                            Text("从相册选")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)

                    Button {
                        showFileImporter = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "folder")
                                .foregroundStyle(Color.appMint)
                            Text("从「文件」选")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)

                    if let pickedText {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.appMint)
                            Text(pickedText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle(feature.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Button {
                    showNotice = true
                } label: {
                    Text("开始")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.appMint)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)

                Text("这个功能的转换正在接入中；视频转 MP4 已经可以正常使用。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, 10)
            .background(.bar)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                pickedText = "已选 \(urls.count) 个文件"
            }
        }
        .onChange(of: pickerItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            pickedText = "已选 \(newItems.count) 项"
            pickerItems = []
        }
        .alert("提示", isPresented: $showNotice) {
            Button("好", role: .cancel) {}
        } message: {
            Text("「\(feature.name)」的转换正在接入中。视频转 MP4 现在就能用，回首页点「选一个视频」即可。")
        }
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

    private var readyView: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "film")
                        .font(.title2)
                        .foregroundStyle(Color.appMint)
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
                        .foregroundStyle(liveJob.mode == .remux ? Color.appMint : .orange)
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

    private var runningView: some View {
        VStack(spacing: 20) {
            Image(systemName: liveJob.mode == .remux ? "bolt.fill" : "gearshape.2.fill")
                .font(.system(size: 52))
                .foregroundStyle(liveJob.mode == .remux ? Color.appMint : .orange)
            Text(liveJob.mode == .remux ? "正在换壳" : "正在逐帧转换视频")
                .font(.title3)
                .fontWeight(.semibold)
            ProgressView(value: liveJob.progress)
                .progressViewStyle(.linear)
                .tint(Color.appMint)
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

    private var doneView: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(Color.appMint)
            Text("转好了")
                .font(.title2)
                .fontWeight(.semibold)
            Text("文件已经存好，可以随时取用")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let url = store.shareURL(job: liveJob) {
                ShareLink(item: url) {
                    Text("分享这个文件")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.appMint)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
            Button {
                Task { await saveToPhotos() }
            } label: {
                Text("存到相册")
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
