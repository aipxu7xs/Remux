import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import Vision

// MARK: - 主题（照抄原版秒转：近黑底 + 青绿主色）

extension Color {
    static let appMint = Color(red: 0.306, green: 0.804, blue: 0.706)
    static let cardBg = Color(uiColor: .secondarySystemBackground)
}

extension ShapeStyle where Self == Color {
    static var appMint: Color { Color(red: 0.306, green: 0.804, blue: 0.706) }
}

private enum CardStyle { case compact, wide, tiny }

private struct Feature: Identifiable {
    let id: String
    let name: String
    let sub: String
    let icon: String
    let kicker: String
    let title: String
    let desc: String
    let tags: [String]
    let style: CardStyle
}

private enum HomeRoute: Hashable {
    case feature(String)
    case recent
    case settings
    case paywall
}

private let downloadFeatures: [Feature] = [
    Feature(id: "linkdl", name: "链接下载", sub: "粘贴就解析", icon: "link.badge.plus",
            kicker: "抖音 · 快手 · 小红书 · B站 · X · TikTok",
            title: "复制个链接\n直接拿走原片",
            desc: "分享链接粘进来，自动认出平台、扒出无水印直链，下载完直接进相册。",
            tags: ["自动识别平台", "无水印", "全程本机"], style: .wide)
]

private let movieFeatures: [Feature] = [
    Feature(id: "audio", name: "提取音频", sub: "直接提取 MP3", icon: "music.note",
            kicker: "MP3 · M4A · WAV · FLAC · ALAC", title: "提取音频\n格式随便转",
            desc: "视频里的声音一键存成 MP3，五种音频格式互转，无损也行。",
            tags: ["提取音频", "五种格式互转", "无损"], style: .compact),
    Feature(id: "gif", name: "转 GIF", sub: "抽取一段做表情包", icon: "square.on.square",
            kicker: "视频 → GIF", title: "截一段\n做成 GIF",
            desc: "表情包自己做：挑一段、选大小和帧率，发出去就会动。最长 10 秒。",
            tags: ["最长 10 秒", "四档大小"], style: .compact),
    Feature(id: "livephoto", name: "转实况照片", sub: "撷取一刻存进照片 App", icon: "circle.double",
            kicker: "视频 → 实况照片", title: "视频变成\n实况照片",
            desc: "挑一刻当封面，前后各一秒半，存进相册，按住就会动。",
            tags: ["存进相册", "按住会动"], style: .compact)
]

private let audioFeatures: [Feature] = [
    Feature(id: "audiofmt", name: "音频格式", sub: "MP3 · M4A · WAV 互转", icon: "headphones",
            kicker: "MP3 · M4A · WAV · FLAC · ALAC", title: "音频格式\n随便转",
            desc: "MP3、M4A、WAV、FLAC、ALAC 五种格式互转，无损格式照样无损。",
            tags: ["五种互转", "无损"], style: .wide),
    Feature(id: "ringtone", name: "做铃声", sub: "截 30 秒，一点设好", icon: "bell.wave",
            kicker: "视频 → 铃声", title: "挑一段\n做铃声",
            desc: "从视频或歌里截一段，30 秒以内，自动挑好最响的那段。",
            tags: ["最长 30 秒", "自动挑最响"], style: .wide)
]

private let fileFeatures: [Feature] = [
    Feature(id: "ocr", name: "辨识文字", sub: "表格也认得", icon: "text.viewfinder",
            kicker: "照片 → 文字", title: "照片里的字\n变成真文字",
            desc: "认出来的字能存成文本、表格或可搜索的 PDF，全程在本机，不用联网。",
            tags: ["离线识别", "可搜索 PDF", "表格"], style: .tiny),
    Feature(id: "jpeg", name: "转 JPEG", sub: "传给谁都能开", icon: "photo",
            kicker: "HEIC → JPEG", title: "iPhone 照片\n发给谁都能开",
            desc: "iPhone 拍的 HEIC 转成通用 JPEG，画质不变，发给谁都能打开。",
            tags: ["通用格式", "画质不变"], style: .tiny),
    Feature(id: "pdf", name: "合成 PDF", sub: "多张合成一份", icon: "doc.on.doc",
            kicker: "照片 → PDF", title: "多张照片\n合成一份 PDF",
            desc: "版式照原件，多张照片合成一份，A4 打印原大。",
            tags: ["多张合成", "A4 版式"], style: .tiny),
    Feature(id: "unzip", name: "解压缩", sub: "打得开 RAR", icon: "square.stack.3d.up",
            kicker: "ZIP · RAR · 7z", title: "压缩包\n打得开",
            desc: "ZIP、RAR、7z 都打得开，带密码的也能试着解。",
            tags: ["RAR / 7z", "支持密码"], style: .tiny)
]

private func allFeatures() -> [Feature] { downloadFeatures + movieFeatures + audioFeatures + fileFeatures }
private func feature(by id: String) -> Feature? { allFeatures().first { $0.id == id } }

// ============================================================
// 首页：原版网格卡片布局
// ============================================================

struct ContentView: View {
    @StateObject private var store = ConversionStore()
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    capabilityLine
                    downloadSection
                    movieSection
                    audioSection
                    fileSection
                    footerLine
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .navigationTitle("秒转")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 16) {
                        NavigationLink(value: HomeRoute.recent) {
                            Label("最近", systemImage: "clock")
                        }
                        NavigationLink(value: HomeRoute.settings) {
                            Image(systemName: "gearshape")
                        }
                    }
                }
            }
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .feature(let id):
                    if let f = feature(by: id) { FeatureView(feature: f) }
                case .recent:
                    RecentView(store: store)
                case .settings:
                    SettingsView()
                case .paywall:
                    PaywallView()
                }
            }
            .navigationDestination(for: UUID.self) { jobID in
                if let job = store.jobs.first(where: { $0.id == jobID }) {
                    JobFlowView(job: job, store: store)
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
        }
        .preferredColorScheme(.dark)
        .tint(.appMint)
    }

    private var capabilityLine: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill").foregroundStyle(.appMint)
            Text("发挥 iPhone 强大效能 · 全程本机完成")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.top, 2)
    }

    private var downloadSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("下载")
            LazyVGrid(columns: columns(2, spacing: 10), spacing: 10) {
                ForEach(downloadFeatures) { f in FeatureCard(feature: f, action: { open(f) }) }
            }
        }
    }

    private var movieSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("影片")
            heroCard
            LazyVGrid(columns: columns(3, spacing: 10), spacing: 10) {
                ForEach(movieFeatures) { f in FeatureCard(feature: f, action: { open(f) }) }
            }
        }
    }

    private var audioSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("音讯")
            LazyVGrid(columns: columns(2, spacing: 10), spacing: 10) {
                ForEach(audioFeatures) { f in FeatureCard(feature: f, action: { open(f) }) }
            }
        }
    }

    private var fileSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("档案")
            LazyVGrid(columns: columns(4, spacing: 8), spacing: 8) {
                ForEach(fileFeatures) { f in FeatureCard(feature: f, action: { open(f) }) }
            }
        }
    }

    private var footerLine: some View {
        HStack {
            Text("还有 10 个功能能免费用一次")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            NavigationLink(value: HomeRoute.paywall) {
                Text("看看怎么付 ›").font(.caption).foregroundStyle(.appMint)
            }
        }
        .padding(.top, 6)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text("让影片\n哪里都能播")
                    .font(.system(size: 30, weight: .bold)).lineSpacing(2)
                Spacer()
                NavigationLink(value: HomeRoute.paywall) {
                    Text("免费 · 无限制")
                        .font(.caption2).foregroundStyle(.appMint)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .overlay(Capsule().stroke(Color.appMint.opacity(0.6), lineWidth: 1))
                }
            }
            Text("MOV MP4 MKV AVI FLV TS WEBM → MP4")
                .font(.caption2).foregroundStyle(.secondary)

            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .videos) {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.fill")
                    Text("选一个影片").fontWeight(.semibold)
                    Spacer()
                    Image(systemName: "arrow.right")
                }
                .foregroundStyle(.appMint)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color.appMint.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)

            Button {
                showFileImporter = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder")
                    Text("从「文件」选")
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                .foregroundStyle(.secondary).font(.subheadline)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Color.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func columns(_ count: Int, spacing: CGFloat) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: spacing), count: count)
    }

    private func open(_ feature: Feature) { path.append(HomeRoute.feature(feature.id)) }

    private var allowedVideoTypes: [UTType] {
        var types: [UTType] = [.movie, .video]
        for ext in ["mkv", "avi", "webm", "m4v", "mov", "mp4", "wmv", "flv", "ts"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) { types.append(type) }
        }
        return types
    }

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
        guard case .success(let urls) = result else { return }
        for url in urls {
            let jobID = store.addImportingJob(fileName: url.lastPathComponent)
            path.append(jobID)
            do {
                store.completeImport(jobID: jobID, url: try stageOneFile(url))
            } catch {
                store.failImport(jobID: jobID, message: "导入失败：\(error.localizedDescription)")
            }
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
            if !url.pathExtension.isEmpty { destination = destination.appendingPathExtension(url.pathExtension) }
        }
        try FileManager.default.copyItem(at: url, to: destination)
        return destination
    }
}

// MARK: - 分区标题
private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.title3).fontWeight(.semibold)
            Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 0.5)
        }
    }
}

// MARK: - 功能卡片（三种尺寸）
private struct FeatureCard: View {
    let feature: Feature
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            cardContent
                .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
                .padding(padding)
                .background(Color.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var cardContent: some View {
        switch feature.style {
        case .compact:
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: feature.icon).font(.system(size: 22)).foregroundStyle(.appMint)
                Spacer(minLength: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(feature.name).font(.subheadline).fontWeight(.semibold)
                    Text(feature.sub).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        case .wide:
            HStack(spacing: 12) {
                Image(systemName: feature.icon).font(.system(size: 22)).foregroundStyle(.appMint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(feature.name).font(.subheadline).fontWeight(.semibold)
                    Text(feature.sub).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
            }
        case .tiny:
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: feature.icon).font(.system(size: 20)).foregroundStyle(.appMint)
                Spacer(minLength: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(feature.name).font(.caption).fontWeight(.semibold)
                    Text(feature.sub).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
    }

    private var minHeight: CGFloat {
        switch feature.style { case .compact: return 130; case .wide: return 76; case .tiny: return 108 }
    }
    private var padding: CGFloat {
        switch feature.style { case .tiny: return 10; default: return 12 }
    }
}

// MARK: - 相册导入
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
            let destination = inbox.appendingPathComponent("import-\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: received.file, to: destination)
            return ImportedVideo(url: destination)
        }
    }
}

private enum ImportError: LocalizedError {
    case emptyResult
    var errorDescription: String? {
        switch self { case .emptyResult: return "系统没有返回视频文件，请确认已允许访问选中的照片" }
    }
}

// ============================================================
// 功能页：按功能类型展示真实控件 + 执行
// ============================================================

private struct FeatureView: View {
    let feature: Feature

    var body: some View {
        switch feature.id {
        case "linkdl": AnyView(LinkDownloadView())
        case "audio", "audiofmt": AnyView(AudioFeatureView(feature: feature))
        case "gif": AnyView(GifFeatureView(feature: feature))
        case "ringtone": AnyView(RingtoneFeatureView(feature: feature))
        case "jpeg": AnyView(ImageConvertView(feature: feature, mode: .jpeg))
        case "pdf": AnyView(ImageConvertView(feature: feature, mode: .pdf))
        case "ocr": AnyView(OCRFeatureView(feature: feature))
        case "livephoto": AnyView(LivePhotoFeatureView(feature: feature))
        case "unzip": AnyView(UnzipFeatureView(feature: feature))
        default: AnyView(GenericFeatureView(feature: feature))
        }
    }
}

// MARK: - 通用功能页骨架（大标题 + 标签 + 说明 + 选文件 + 开始）

private struct FeaturePageShell<Content: View>: View {
    let feature: Feature
    @ViewBuilder var controls: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(feature.kicker).font(.caption).foregroundStyle(.appMint)
                Text(feature.title).font(.system(size: 32, weight: .bold)).lineSpacing(3)
                HStack(spacing: 8) { ForEach(feature.tags, id: \.self) { TagPill($0) } }
                Text(feature.desc).font(.body).foregroundStyle(.secondary)
                Divider()
                controls
            }
            .padding(22)
        }
        .navigationTitle(feature.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct TagPill: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.caption2)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Color.appMint.opacity(0.18)).foregroundStyle(.appMint)
            .clipShape(Capsule())
    }
}

// MARK: - 音频提取 / 格式互转

private struct AudioFeatureView: View {
    let feature: Feature
    @State private var format: AudioFormat = .m4a
    @State private var pickedURLs: [URL] = []
    @State private var showImporter = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var progress: Double?
    @State private var resultURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        FeaturePageShell(feature: feature) {
            VStack(alignment: .leading, spacing: 14) {
                Text("转成什么").font(.headline)
                ForEach(AudioFormat.allCases, id: \.self) { f in
                    Button {
                        format = f
                    } label: {
                        HStack {
                            Image(systemName: format == f ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(format == f ? .appMint : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.label)
                                if f == .mp3 {
                                    Text("多数设备都能放").font(.caption2).foregroundStyle(.secondary)
                                } else if f == .alac {
                                    Text("无损，苹果设备都能直接放").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 4)
                }

                Divider()
                FilePickRow(title: "从「文件」选音频/视频", urls: $pickedURLs, showImporter: $showImporter)
                PhotosPickRow(items: $pickerItems, urls: $pickedURLs)

                if let progress {
                    ProgressView(value: progress).tint(.appMint)
                }
                if let errorMessage {
                    Text(errorMessage).font(.caption).foregroundStyle(.orange)
                }
                if let resultURL {
                    ResultBar(url: resultURL)
                }

                StartButton(disabled: pickedURLs.isEmpty || progress != nil) {
                    await run()
                }
            }
        }
        .alert("提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(errorMessage ?? "") }
    }

    @MainActor
    private func run() async {
        guard let source = pickedURLs.first else { return }
        errorMessage = nil
        resultURL = nil
        progress = 0
        do {
            let output = try await FeatureEngine.shared.convertAudio(source: source, format: format) { v in
                Task { @MainActor in progress = v }
            }
            resultURL = output
        } catch {
            errorMessage = error.localizedDescription
        }
        progress = nil
    }
}

// MARK: - GIF

private struct GifFeatureView: View {
    let feature: Feature
    @State private var pickedURLs: [URL] = []
    @State private var showImporter = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var size: GifSize = .medium
    @State private var fps: GifFPS = .standard
    @State private var start: Double = 0
    @State private var duration: Double = 3
    @State private var progress: Double?
    @State private var resultURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        FeaturePageShell(feature: feature) {
            VStack(alignment: .leading, spacing: 14) {
                FilePickRow(title: "从「文件」选视频", urls: $pickedURLs, showImporter: $showImporter)
                PhotosPickRow(items: $pickerItems, urls: $pickedURLs)

                Text("尺寸").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 8) {
                    ForEach(GifSize.allCases, id: \.self) { s in
                        ChoiceChip(text: s.label, selected: size == s) { size = s }
                    }
                }
                Text("帧率").font(.headline).padding(.top, 4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                    ForEach(GifFPS.allCases, id: \.self) { f in
                        ChoiceChip(text: f.label, selected: fps == f) { fps = f }
                    }
                }
                Text("截取").font(.headline).padding(.top, 4)
                HStack {
                    Text("起点").font(.caption)
                    Slider(value: $start, in: 0...60, step: 0.5).tint(.appMint)
                    Text("\(Int(start)) 秒").font(.caption).monospacedDigit()
                }
                HStack {
                    Text("时长").font(.caption)
                    Slider(value: $duration, in: 1...10, step: 0.5).tint(.appMint)
                    Text("\(Int(duration)) 秒").font(.caption).monospacedDigit()
                }

                if let progress { ProgressView(value: progress).tint(.appMint) }
                if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(.orange) }
                if let resultURL { ResultBar(url: resultURL) }
                StartButton(disabled: pickedURLs.isEmpty || progress != nil) { await run() }
            }
        }
    }

    @MainActor
    private func run() async {
        guard let source = pickedURLs.first else { return }
        errorMessage = nil; resultURL = nil; progress = 0
        do {
            let output = try await FeatureEngine.shared.makeGIF(
                source: source, start: start, duration: duration, size: size, fps: fps
            ) { v in Task { @MainActor in progress = v } }
            resultURL = output
        } catch { errorMessage = error.localizedDescription }
        progress = nil
    }
}

// MARK: - 铃声

private struct RingtoneFeatureView: View {
    let feature: Feature
    @State private var pickedURLs: [URL] = []
    @State private var showImporter = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var start: Double = 0
    @State private var duration: Double = 20
    @State private var progress: Double?
    @State private var resultURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        FeaturePageShell(feature: feature) {
            VStack(alignment: .leading, spacing: 14) {
                FilePickRow(title: "从「文件」选视频或音频", urls: $pickedURLs, showImporter: $showImporter)
                PhotosPickRow(items: $pickerItems, urls: $pickedURLs)
                Text("截取").font(.headline)
                HStack {
                    Text("起点").font(.caption)
                    Slider(value: $start, in: 0...120, step: 1).tint(.appMint)
                    Text("\(Int(start)) 秒").font(.caption).monospacedDigit()
                }
                HStack {
                    Text("时长").font(.caption)
                    Slider(value: $duration, in: 5...30, step: 1).tint(.appMint)
                    Text("\(Int(duration)) 秒").font(.caption).monospacedDigit()
                }
                Text("首尾自动渐入渐出，来电时不会一下子很响，结尾也不会戛然而止。")
                    .font(.caption).foregroundStyle(.secondary)
                if let progress { ProgressView(value: progress).tint(.appMint) }
                if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(.orange) }
                if let resultURL { ResultBar(url: resultURL) }
                StartButton(disabled: pickedURLs.isEmpty || progress != nil) { await run() }
            }
        }
    }

    @MainActor
    private func run() async {
        guard let source = pickedURLs.first else { return }
        errorMessage = nil; resultURL = nil; progress = 0
        do {
            let output = try await FeatureEngine.shared.makeRingtone(
                source: source, start: start, duration: duration
            ) { v in Task { @MainActor in progress = v } }
            resultURL = output
        } catch { errorMessage = error.localizedDescription }
        progress = nil
    }
}

// MARK: - 照片转 JPEG / 合成 PDF

private enum ImageMode { case jpeg, pdf }

private struct ImageConvertView: View {
    let feature: Feature
    let mode: ImageMode
    @State private var images: [UIImage] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var resultURLs: [URL] = []
    @State private var errorMessage: String?
    @State private var busy = false

    var body: some View {
        FeaturePageShell(feature: feature) {
            VStack(alignment: .leading, spacing: 14) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
                    HStack {
                        Image(systemName: "photo.on.rectangle").foregroundStyle(.appMint)
                        Text("从相册选照片（已选 \(images.count) 张）")
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
                if !images.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(images.indices, id: \.self) { i in
                                Image(uiImage: images[i]).resizable().scaledToFill()
                                    .frame(width: 56, height: 56).clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }
                if busy { ProgressView().tint(.appMint) }
                if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(.orange) }
                ForEach(resultURLs, id: \.self) { ResultBar(url: $0) }
                StartButton(disabled: images.isEmpty || busy) { await run() }
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            pickerItems = []
            Task {
                var loaded: [UIImage] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) { loaded.append(image) }
                }
                await MainActor.run { images.append(contentsOf: loaded) }
            }
        }
    }

    @MainActor
    private func run() async {
        busy = true; errorMessage = nil; resultURLs = []
        do {
            switch mode {
            case .jpeg: resultURLs = try await FeatureEngine.shared.convertToJPEG(images: images)
            case .pdf: resultURLs = [try await FeatureEngine.shared.makePDF(from: images)]
            }
        } catch { errorMessage = error.localizedDescription }
        busy = false
    }
}

// MARK: - OCR

private struct OCRFeatureView: View {
    let feature: Feature
    @State private var images: [UIImage] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var recognized = ""
    @State private var busy = false

    var body: some View {
        FeaturePageShell(feature: feature) {
            VStack(alignment: .leading, spacing: 14) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
                    HStack {
                        Image(systemName: "photo.on.rectangle").foregroundStyle(.appMint)
                        Text("从相册选照片（已选 \(images.count) 张）")
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
                Text("不用联网，没信号也能认。认完可以直接复制文字。")
                    .font(.caption).foregroundStyle(.secondary)
                if busy { ProgressView().tint(.appMint) }
                if !recognized.isEmpty {
                    ScrollView {
                        Text(recognized).font(.body).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 260)
                    .padding(12)
                    .background(Color.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    Button {
                        UIPasteboard.general.string = recognized
                    } label: {
                        Label("复制全部文字", systemImage: "doc.on.doc").frame(maxWidth: .infinity)
                    }
                    .nativeButton()
                }
                StartButton(disabled: images.isEmpty || busy) { await run() }
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            pickerItems = []
            Task {
                var loaded: [UIImage] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) { loaded.append(image) }
                }
                await MainActor.run { images.append(contentsOf: loaded) }
            }
        }
    }

    @MainActor
    private func run() async {
        busy = true
        recognized = (try? await OCRService.shared.recognize(images: images)) ?? ""
        busy = false
    }
}

// MARK: - 实况照片（框架，等待系统 API 落地）

private struct LivePhotoFeatureView: View {
    let feature: Feature
    @State private var pickedURLs: [URL] = []
    @State private var showImporter = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var moment: Double = 0
    @State private var working = false
    @State private var message = ""
    @State private var isError = false

    var body: some View {
        FeaturePageShell(feature: feature) {
            VStack(alignment: .leading, spacing: 14) {
                FilePickRow(title: "从「文件」选视频", urls: $pickedURLs, showImporter: $showImporter)
                PhotosPickRow(items: $pickerItems, urls: $pickedURLs)
                Text("挑一刻").font(.headline)
                HStack {
                    Text("这一刻").font(.caption)
                    Slider(value: $moment, in: 0...60, step: 0.5).tint(.appMint)
                    Text("\(Int(moment)) 秒").font(.caption).monospacedDigit()
                }
                Text("这一刻前后各一秒半，凑成实况照片的三秒，做好就存进相册。")
                    .font(.caption).foregroundStyle(.secondary)
                StartButton(disabled: pickedURLs.isEmpty || working) {
                    guard let src = pickedURLs.first else { return }
                    working = true
                    isError = false
                    message = "正在抽帧、裁片段…"
                    do {
                        let result = try await LivePhotoEngine.make(from: src, moment: moment)
                        message = "存进相册了，覆盖 \(String(format: "%.1f", result.covered)) 秒。打开「照片」按住这张就会动。"
                    } catch {
                        isError = true
                        message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    }
                    working = false
                }
                if working {
                    HStack(spacing: 8) {
                        ProgressView().tint(.appMint)
                        Text("处理中，别退出").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !message.isEmpty {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(isError ? Color.orange : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - 解压缩（框架）

private struct UnzipFeatureView: View {
    let feature: Feature
    @State private var pickedURLs: [URL] = []
    @State private var showImporter = false
    @State private var working = false
    @State private var message = ""
    @State private var isError = false
    @State private var result: ArchiveResult?

    var body: some View {
        FeaturePageShell(feature: feature) {
            VStack(alignment: .leading, spacing: 14) {
                FilePickRow(title: "从「文件」选压缩包", urls: $pickedURLs, showImporter: $showImporter)
                Text("ZIP 都能解，文件名带中文也不乱码。RAR / 7z 是另外的算法，暂时解不开。")
                    .font(.caption).foregroundStyle(.secondary)
                StartButton(disabled: pickedURLs.isEmpty || working) {
                    guard let src = pickedURLs.first else { return }
                    working = true
                    isError = false
                    result = nil
                    message = "正在解压…"
                    do {
                        let r = try await Task.detached(priority: .userInitiated) {
                            try ArchiveEngine.extract(zip: src)
                        }.value
                        result = r
                        let mb = Double(r.totalBytes) / 1_048_576.0
                        message = "解出 \(r.fileCount) 个文件，共 \(String(format: "%.1f", mb)) MB"
                    } catch {
                        isError = true
                        message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    }
                    working = false
                }
                if working {
                    HStack(spacing: 8) {
                        ProgressView().tint(.appMint)
                        Text("解压中，大包会慢一点").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !message.isEmpty {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(isError ? Color.orange : Color.secondary)
                }
                if let r = result {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("解出来的东西").font(.headline)
                        Text("在「文件」App → 我的 iPhone → 秒转 → Unzipped/\(r.directory.lastPathComponent)")
                            .font(.caption2).foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(r.entries.prefix(8), id: \.self) { url in
                            HStack(spacing: 8) {
                                Image(systemName: "doc").font(.caption2).foregroundStyle(.appMint)
                                Text(url.lastPathComponent)
                                    .font(.caption).lineLimit(1)
                                Spacer()
                            }
                        }
                        if r.entries.count > 8 {
                            Text("还有 \(r.entries.count - 8) 个…")
                                .font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .padding(12)
                    .background(Color.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }
}

private struct GenericFeatureView: View {
    let feature: Feature
    var body: some View {
        FeaturePageShell(feature: feature) {
            Text("这个功能的转换正在接入中；视频转 MP4 已经可以正常使用。")
                .font(.caption).foregroundStyle(.tertiary)
        }
    }
}

// MARK: - 通用控件

private struct FilePickRow: View {
    let title: String
    @Binding var urls: [URL]
    @Binding var showImporter: Bool

    var body: some View {
        Button { showImporter = true } label: {
            HStack {
                Image(systemName: "folder").foregroundStyle(.appMint)
                Text(title)
                Spacer()
                if !urls.isEmpty { Text("\(urls.count)").foregroundStyle(.secondary) }
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .font(.subheadline)
        }
        .buttonStyle(.plain)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let picked) = result { urls = picked }
        }
    }
}

private struct PhotosPickRow: View {
    @Binding var items: [PhotosPickerItem]
    @Binding var urls: [URL]

    var body: some View {
        PhotosPicker(selection: $items, maxSelectionCount: 20, matching: .videos) {
            HStack {
                Image(systemName: "photo.on.rectangle").foregroundStyle(.appMint)
                Text("从相册选")
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .font(.subheadline)
        }
        .buttonStyle(.plain)
        .onChange(of: items) { _, newItems in
            guard !newItems.isEmpty else { return }
            items = []
            Task {
                var loaded: [URL] = []
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        let dir = FileManager.default.temporaryDirectory
                            .appendingPathComponent("Remux/FeatureInbox", isDirectory: true)
                        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        let f = dir.appendingPathComponent("pick-\(UUID().uuidString).mov")
                        try? data.write(to: f)
                        loaded.append(f)
                    }
                }
                await MainActor.run { urls.append(contentsOf: loaded) }
            }
        }
    }
}

private struct ChoiceChip: View {
    let text: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.subheadline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(selected ? Color.appMint.opacity(0.2) : Color.cardBg)
                .foregroundStyle(selected ? .appMint : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .stroke(selected ? Color.appMint : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

extension View {
    /// 原生按钮外观：iOS 26 用 Liquid Glass，低版本回退到 bordered
    @ViewBuilder
    func nativeButton(_ prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent).tint(.appMint)
            } else {
                self.buttonStyle(.glass).tint(.appMint)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent).tint(.appMint)
            } else {
                self.buttonStyle(.bordered).tint(.appMint)
            }
        }
    }
}

private struct StartButton: View {
    let disabled: Bool
    let action: () async -> Void
    var body: some View {
        Button {
            Task { await action() }
        } label: {
            Text("开始").fontWeight(.semibold).frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(disabled ? Color.gray.opacity(0.3) : Color.appMint)
                .foregroundStyle(disabled ? Color.secondary : Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .padding(.top, 6)
    }
}

private struct ResultBar: View {
    let url: URL
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.appMint)
                Text("处理完成").font(.subheadline)
                Spacer()
            }
            ShareLink(item: url) {
                Label("分享这个文件", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .nativeButton()
        }
        .padding(12)
        .background(Color.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - 最近 / 设置 / 付费说明

private struct RecentView: View {
    @ObservedObject var store: ConversionStore
    var body: some View {
        Group {
            if store.jobs.isEmpty {
                ContentUnavailableView(
                    "还没有视频",
                    systemImage: "film.stack",
                    description: Text("回首页点「选一个影片」，剩下的交给秒转")
                )
            } else {
                List {
                    ForEach(store.jobs) { job in
                        HStack {
                            Image(systemName: "film").foregroundStyle(.appMint)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(job.fileName).font(.subheadline).lineLimit(1)
                                Text(job.state.label).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let url = job.outputURL {
                                ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("最近")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SettingsView: View {
    @State private var notify = true
    var body: some View {
        Form {
            Section {
                LabeledContent("永久买断") {
                    Text("看价格").foregroundStyle(.appMint)
                }
                LabeledContent("剩余次数", value: "0 次")
                LabeledContent("买次数") {
                    Text("看价格").foregroundStyle(.appMint)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("恢复购买")
                    Text("找回永久买断和买过的次数。换手机、删掉 App、重装之后点一下。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("预设") {
                LabeledContent("转完之后", value: "存到「照片」App")
                LabeledContent("影片转成", value: "MP4")
                Toggle("转完通知我", isOn: $notify).tint(.appMint)
            }
            Section("其他") {
                Text("储存空间")
                Text("说明")
                Text("去 App Store 评分")
                Text("内建范例")
                Text("隐私权政策")
                Text("关于与开源授权")
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PaywallView: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "bolt.fill").font(.system(size: 56)).foregroundStyle(.appMint)
            Text("每个功能都能免费用一次").font(.title3).fontWeight(.semibold)
            Text("不限文件数、不降画质、不加水印。这个构建不含内购，所有功能都可以直接使用。")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
        }
        .padding(24)
        .navigationTitle("看看怎么付")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - OCR 服务（Vision 离线识别）

private final class OCRService {
    static let shared = OCRService()
    private init() {}

    func recognize(images: [UIImage]) async throws -> String {
        var all: [String] = []
        for image in images {
            guard let cg = image.cgImage else { continue }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])
            try handler.perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.filter { !$0.isEmpty }
            all.append(contentsOf: lines)
        }
        guard !all.isEmpty else { throw FeatureError.noTextFound }
        return all.joined(separator: "\n")
    }
}

// ============================================================
// 视频任务向导页：识别 → 开始之前 → 转换 → 完成/失败
// ============================================================

private struct JobFlowView: View {
    let job: ConversionJob
    @ObservedObject var store: ConversionStore
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false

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
    }

    @ViewBuilder
    private var content: some View {
        switch liveJob.state {
        case .importing:
            StatusView(icon: "arrow.down.doc", title: "正在准备文件",
                       sub: "正在读取「\(liveJob.fileName)」", progress: true)
        case .pending:
            if liveJob.mediaInfo == nil {
                StatusView(icon: "waveform.path.ecg", title: "正在识别",
                           sub: "正在这台 iPhone 上看格式，识别全程在本机完成", progress: true)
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
            StatusView(icon: "stop.circle", title: "已取消", sub: "回首页重新选一个视频", progress: false)
        }
    }

    private var readyView: some View {
        List {
            Section("这个文件") {
                HStack(spacing: 12) {
                    Image(systemName: "film").font(.title2).foregroundStyle(.appMint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(liveJob.fileName).font(.headline).lineLimit(2)
                        if let info = liveJob.mediaInfo {
                            Text("\(info.resolutionText) · \(info.durationText) · \(info.sizeText)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: liveJob.mode == .remux ? "bolt.fill" : "gearshape.2.fill")
                        .font(.title2)
                        .foregroundStyle(liveJob.mode == .remux ? Color.appMint : Color.orange)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(modeHeadline).font(.headline)
                        Text(modeDetail).font(.subheadline).foregroundStyle(.secondary)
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
                    if !info.subtitleStreams.isEmpty {
                        LabeledContent("字幕", value: "\(info.subtitleStreams.count) 条 · 不保留")
                    }
                }
            }
            Section {
                Button {
                    store.start(job: liveJob)
                } label: {
                    Text("开始").fontWeight(.semibold).frame(maxWidth: .infinity)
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
                .font(.system(size: 52)).foregroundStyle(.appMint)
            Text(liveJob.mode == .remux ? "正在换壳" : "正在逐帧转换视频")
                .font(.title3).fontWeight(.semibold)
            ProgressView(value: liveJob.progress).tint(.appMint)
            Text("可以切到别的 App，转换会继续")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            Button("取消转换", role: .destructive) { store.cancel(job: liveJob) }
                .nativeButton()
        }
        .padding(24)
    }

    private var doneView: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundStyle(.appMint)
            Text("转好了").font(.title2).fontWeight(.semibold)
            Text("文件已经存好，可以随时取用")
                .font(.subheadline).foregroundStyle(.secondary)
            if let url = store.shareURL(job: liveJob) {
                ShareLink(item: url) {
                    Text("分享这个文件").fontWeight(.semibold).frame(maxWidth: .infinity)
                        .padding(.vertical, 14).background(Color.appMint).foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                Button {
                    Task { try? await store.saveToPhotos(job: liveJob) }
                } label: {
                    Text("存到相册").frame(maxWidth: .infinity)
                }
                .nativeButton()
            }
            Spacer()
            Button("再转一个") { dismiss() }.nativeButton()
        }
        .padding(24)
    }

    private var failedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 52)).foregroundStyle(.orange)
            Text("读不出这个文件的格式信息").font(.title3).fontWeight(.semibold)
            Text("多半不是文件坏了，是 iPhone 不认这种格式：MKV、AVI、FLV、WEBM 自带的播放器放不了。点「重新识别」再试一次。")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let msg = liveJob.errorMessage {
                Text(msg).font(.caption).foregroundStyle(.tertiary).multilineTextAlignment(.center)
            }
            Spacer()
            if liveJob.sourceURL != nil {
                Button {
                    store.reprobe(job: liveJob)
                } label: {
                    Label("重新识别", systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity)
                }
                .nativeButton(true)
            }
            Button("回首页重新选文件") { dismiss() }.nativeButton()
        }
        .padding(24)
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
}

private struct StatusView: View {
    let icon: String
    let title: String
    let sub: String
    let progress: Bool
    var body: some View {
        VStack(spacing: 14) {
            if progress {
                ProgressView().controlSize(.large)
            } else {
                Image(systemName: icon).font(.system(size: 52)).foregroundStyle(.secondary)
            }
            Text(title).font(.headline)
            Text(sub).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
