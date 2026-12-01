import SwiftUI
import Photos

// ============================================================
// 链接下载页：粘贴 → 解析 → 选画质 → 下载 → 存相册/分享
// ============================================================

@MainActor
final class LinkDownloadModel: ObservableObject {

    enum Phase {
        case idle, parsing, ready, downloading, done, failed
    }

    @Published var input: String = ""
    @Published var phase: Phase = .idle
    @Published var parsed: ParsedMedia?
    @Published var selected: MediaCandidate?
    @Published var progress: Double = 0
    @Published var statusText: String = ""
    @Published var errorText: String?
    @Published var downloadedURL: URL?
    @Published var clipboardURL: URL?
    @Published var savedToPhotos = false

    private let downloader = LinkFileDownloader()
    private var task: Task<Void, Never>?

    // MARK: 剪贴板

    func refreshClipboard() {
        clipboardURL = LinkExtractor.fromClipboard()
        if input.isEmpty, let u = clipboardURL { input = u.absoluteString }
    }

    func useClipboard() {
        if let s = UIPasteboard.general.string, let u = LinkExtractor.url(from: s) {
            input = u.absoluteString
        } else if let u = UIPasteboard.general.url {
            input = u.absoluteString
        }
        clipboardURL = LinkExtractor.url(from: input)
    }

    // MARK: 解析

    func parse() {
        guard let url = LinkExtractor.url(from: input) else {
            errorText = LinkError.invalidURL.errorDescription
            phase = .failed
            return
        }
        task?.cancel()
        phase = .parsing
        errorText = nil
        parsed = nil
        selected = nil
        downloadedURL = nil
        savedToPhotos = false
        progress = 0
        statusText = "正在打开链接…"

        task = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await LinkResolverRegistry.resolve(url)
                guard !Task.isCancelled else { return }
                self.parsed = result
                self.selected = result.candidates.first
                self.phase = .ready
                self.statusText = ""
            } catch {
                guard !Task.isCancelled else { return }
                self.errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.phase = .failed
                self.statusText = ""
            }
        }
    }

    // MARK: 下载

    func download() {
        guard let media = parsed, let candidate = selected else { return }
        phase = .downloading
        progress = 0
        errorText = nil
        savedToPhotos = false
        statusText = "正在下载…"

        let dest = LinkDownloadModel.outputURL(for: media, candidate: candidate)

        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let file = try await self.downloader.download(candidate, to: dest) { p in
                    Task { @MainActor in self.progress = p }
                }
                guard !Task.isCancelled else { return }
                self.downloadedURL = file
                self.progress = 1
                self.phase = .done
                self.statusText = "下载好了"
            } catch {
                guard !Task.isCancelled else { return }
                self.errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.phase = .failed
                self.statusText = ""
            }
        }
    }

    func cancel() {
        task?.cancel()
        downloader.cancel()
        phase = parsed == nil ? .idle : .ready
        progress = 0
        statusText = ""
    }

    func reset() {
        task?.cancel()
        downloader.cancel()
        parsed = nil
        selected = nil
        downloadedURL = nil
        errorText = nil
        progress = 0
        phase = .idle
        statusText = ""
        savedToPhotos = false
    }

    // MARK: 存相册

    func saveToPhotos() {
        guard let url = downloadedURL else { return }
        let isImage = ["jpg", "jpeg", "png", "heic", "webp", "gif"].contains(url.pathExtension.lowercased())
        let kind = selected?.kind ?? .video

        Task { [weak self] in
            guard let self else { return }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                self.errorText = "没拿到相册写入权限，去「设置 → 秒转 → 照片」打开"
                return
            }
            do {
                try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                    PHPhotoLibrary.shared().performChanges({
                        if isImage || kind == .image {
                            if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                                PHAssetChangeRequest.creationRequestForAsset(from: img)
                            }
                        } else {
                            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                        }
                    }, completionHandler: { ok, err in
                        if let err = err { cont.resume(throwing: err) }
                        else if ok { cont.resume() }
                        else { cont.resume(throwing: LinkError.resolveFailed("相册写入被拒")) }
                    })
                }
                self.savedToPhotos = true
            } catch {
                self.errorText = error.localizedDescription
            }
        }
    }

    // MARK: 落盘路径

    static func outputURL(for media: ParsedMedia, candidate: MediaCandidate) -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        let ext = candidate.url.pathExtension.isEmpty ? defaultExt(for: candidate.kind)
                                                    : candidate.url.pathExtension.lowercased()
        var name = media.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\n", with: " ")
        if name.isEmpty { name = "download" }
        if name.count > 50 { name = String(name.prefix(50)) }
        let stamp = Int(Date().timeIntervalSince1970)
        return dir.appendingPathComponent("\(name)-\(stamp).\(ext)")
    }

    private static func defaultExt(for kind: MediaKind) -> String {
        switch kind {
        case .video: return "mp4"
        case .audio: return "m4a"
        case .image: return "jpg"
        case .file: return "bin"
        }
    }
}

// ============================================================
// 页面
// ============================================================

struct LinkDownloadView: View {
    @StateObject private var model = LinkDownloadModel()
    @FocusState private var inputFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                inputCard
                if let hint = model.clipboardURL, model.parsed == nil {
                    clipboardHint(hint)
                }
                switch model.phase {
                case .idle:
                    platformStrip
                case .parsing:
                    parsingCard
                case .ready, .downloading, .done:
                    if let media = model.parsed { resultCard(media) }
                case .failed:
                    errorCard
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .navigationTitle("链接下载")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .task { model.refreshClipboard() }
    }

    // MARK: 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("复制 → 粘贴 → 下载")
                .font(.caption).foregroundStyle(.appMint)
            Text("一条龙\n搞定")
                .font(.system(size: 32, weight: .bold))
                .lineSpacing(3)
            Text("抖音、快手、小红书、B 站复制分享链接，粘进来就开始解析，直接拿无水印原片。全程在本机处理。")
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 输入

    private var inputCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "link").foregroundStyle(.appMint)
                TextField("贴一个分享链接", text: $model.input, axis: .vertical)
                    .lineLimit(1...3)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .focused($inputFocused)
                    .font(.callout)
                if !model.input.isEmpty {
                    Button {
                        model.input = ""
                        model.reset()
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(Color.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            HStack(spacing: 10) {
                Button {
                    model.useClipboard()
                } label: {
                    Label("从剪贴板", systemImage: "doc.on.clipboard")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.primary)

                Button {
                    inputFocused = false
                    model.parse()
                } label: {
                    Text(model.phase == .parsing ? "解析中…" : "开始解析")
                        .font(.subheadline).fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(model.input.isEmpty ? Color.gray.opacity(0.25) : Color.appMint)
                        .foregroundStyle(model.input.isEmpty ? Color.secondary : Color.black)
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(.plain)
                .disabled(model.input.isEmpty || model.phase == .parsing)
            }
        }
    }

    private func clipboardHint(_ url: URL) -> some View {
        Button {
            model.useClipboard()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(.appMint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("剪贴板里有个链接").font(.footnote).fontWeight(.medium)
                    Text(url.host ?? url.absoluteString)
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text("填进来").font(.caption).foregroundStyle(.appMint)
            }
            .padding(12)
            .background(Color.appMint.opacity(0.10))
            .overlay(
                RoundedRectangle(cornerRadius: 12).stroke(Color.appMint.opacity(0.25), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private var platformStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("支持哪些").font(.footnote).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 8)], spacing: 8) {
                ForEach(supportedPlatforms, id: \.rawValue) { p in
                    HStack(spacing: 5) {
                        Image(systemName: p.symbol).font(.caption2)
                        Text(p.displayName).font(.caption2)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
            }
            Text("没列出来的网页也会试着从页面里挖视频地址。")
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(.top, 4)
    }

    private var supportedPlatforms: [MediaPlatform] {
        [.douyin, .kuaishou, .xiaohongshu, .bilibili, .tiktok, .twitter, .instagram, .web]
    }

    // MARK: 解析中

    private var parsingCard: some View {
        HStack(spacing: 12) {
            ProgressView().tint(.appMint)
            Text(model.statusText.isEmpty ? "正在解析…" : model.statusText)
                .font(.callout).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(16)
        .background(Color.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: 结果

    private func resultCard(_ media: ParsedMedia) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                coverView(media.cover)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: media.platform.symbol).font(.caption2)
                        Text(media.platform.displayName).font(.caption2).fontWeight(.semibold)
                    }
                    .foregroundStyle(.appMint)
                    Text(media.title)
                        .font(.callout).fontWeight(.semibold)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if let author = media.author, !author.isEmpty {
                        Text(author).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            if media.candidates.count > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("选个画质").font(.caption).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 8) {
                        ForEach(media.candidates) { c in
                            qualityChip(c)
                        }
                    }
                }
            }

            if let note = media.note {
                Text(note).font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let err = model.errorText {
                Text(err).font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            actionArea(media)
        }
        .padding(16)
        .background(Color.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func coverView(_ url: URL?) -> some View {
        Group {
            if let url = url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFill()
                    default:
                        ZStack {
                            Color.black.opacity(0.25)
                            Image(systemName: "film").foregroundStyle(.tertiary)
                        }
                    }
                }
            } else {
                ZStack {
                    Color.black.opacity(0.25)
                    Image(systemName: "film").foregroundStyle(.tertiary)
                }
            }
        }
        .frame(width: 76, height: 76)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func qualityChip(_ c: MediaCandidate) -> some View {
        let on = model.selected?.id == c.id
        return Button {
            model.selected = c
        } label: {
            VStack(spacing: 2) {
                Text(c.quality).font(.caption2).fontWeight(.semibold)
                if c.watermarkFree {
                    Text("无水印").font(.system(size: 9)).foregroundStyle(on ? Color.black.opacity(0.6) : Color.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(on ? Color.appMint : Color.black.opacity(0.22))
            .foregroundStyle(on ? Color.black : Color.primary)
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func actionArea(_ media: ParsedMedia) -> some View {
        switch model.phase {
        case .downloading:
            VStack(spacing: 10) {
                ProgressView(value: model.progress)
                    .tint(.appMint)
                HStack {
                    Text("\(Int(model.progress * 100))%")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("取消") { model.cancel() }
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        case .done:
            VStack(spacing: 10) {
                if let url = model.downloadedURL {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.appMint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(url.lastPathComponent)
                                .font(.caption).lineLimit(1)
                            Text(fileSizeText(url))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
                HStack(spacing: 10) {
                    Button {
                        model.saveToPhotos()
                    } label: {
                        Label(model.savedToPhotos ? "已存相册" : "存到相册",
                              systemImage: model.savedToPhotos ? "checkmark" : "square.and.arrow.down")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Color.appMint)
                            .foregroundStyle(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.savedToPhotos)

                    if let url = model.downloadedURL {
                        ShareLink(item: url) {
                            Label("分享", systemImage: "square.and.arrow.up")
                                .font(.subheadline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color.black.opacity(0.22))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button("再下一个") { model.reset() }
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        default:
            Button {
                model.download()
            } label: {
                Text(model.selected == nil ? "先选个画质" : "开始下载")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(model.selected == nil ? Color.gray.opacity(0.25) : Color.appMint)
                    .foregroundStyle(model.selected == nil ? Color.secondary : Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(model.selected == nil)
        }
    }

    private func fileSizeText(_ url: URL) -> String {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        guard let n = attrs?[.size] as? Int64, n > 0 else { return "大小未知" }
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: n)
    }

    // MARK: 失败

    private var errorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text("没解析出来").font(.callout).fontWeight(.semibold)
            }
            Text(model.errorText ?? "换个链接试试")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    model.parse()
                } label: {
                    Text("再试一次")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)

                Button {
                    model.useClipboard()
                    model.parse()
                } label: {
                    Text("换剪贴板里的")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.appMint.opacity(0.16))
                        .foregroundStyle(.appMint)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(Color.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
