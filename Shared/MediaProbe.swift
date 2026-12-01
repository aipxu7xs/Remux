import Foundation
import ffmpegkit

/// 用 FFprobe 读取视频文件信息的工具
public enum MediaProbe {

    /// 图形字幕编码：这类字幕是图片不是文字，v1 不处理，只用来提示用户
    private static let bitmapSubtitleCodecs: Set<String> = [
        "pgs", "dvdsub", "hdmv_pgs_subtitle", "dvb_subtitle", "xsub"
    ]

    /// 读取一个视频文件的信息。拿不到信息或没有视频流时 throw。
    public static func probe(url: URL) throws -> MediaInfo {
        let session = FFprobeKit.getMediaInformation(url.path)
        guard let information = session.getMediaInformation() else {
            throw ConversionError.unreadableFile
        }

        var videoStreams: [VideoStream] = []
        var audioStreams: [AudioStream] = []
        var subtitleStreams: [SubtitleStream] = []

        for stream in information.getStreams() {
            guard let type = stream.getType(), let codec = stream.getCodec() else { continue }
            let index = stream.getIndex()?.intValue ?? 0
            switch type {
            case "video":
                videoStreams.append(VideoStream(
                    index: index,
                    codec: codec,
                    width: stream.getWidth()?.intValue ?? 0,
                    height: stream.getHeight()?.intValue ?? 0
                ))
            case "audio":
                let language = stream.getTags()?["language"] as? String
                let channels = (stream.getProperty("channels") as? NSNumber)?.intValue
                audioStreams.append(AudioStream(
                    index: index,
                    codec: codec,
                    language: language,
                    channels: channels
                ))
            case "subtitle":
                let language = stream.getTags()?["language"] as? String
                let isBitmap = bitmapSubtitleCodecs.contains(codec.lowercased())
                subtitleStreams.append(SubtitleStream(
                    index: index,
                    codec: codec,
                    language: language,
                    isBitmap: isBitmap
                ))
            default:
                break
            }
        }

        guard !videoStreams.isEmpty else { throw ConversionError.noVideoStream }

        let duration = Double(information.getDuration() ?? "") ?? 0
        let size = fileSize(of: url) ?? Int64(information.getSize() ?? "") ?? 0

        return MediaInfo(
            fileName: url.lastPathComponent,
            duration: duration,
            size: size,
            formatName: information.getFormat() ?? "",
            videoStreams: videoStreams,
            audioStreams: audioStreams,
            subtitleStreams: subtitleStreams
        )
    }

    private static func fileSize(of url: URL) -> Int64? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    /// 能直接装进 MP4 的视频编码
    public static func isCompatibleVideoCodec(_ codec: String) -> Bool {
        ["h264", "hevc", "h265"].contains(codec.lowercased())
    }

    /// 能直接装进 MP4 的音频编码
    public static func isCompatibleAudioCodec(_ codec: String) -> Bool {
        codec.lowercased() == "aac"
    }
}
