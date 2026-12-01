import SwiftUI

@main
struct RemuxApp: App {

    init() {
        Self.cleanupOldTemporaryFiles()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }

    /// 启动时清理临时目录里 7 天前的文件
    private static func cleanupOldTemporaryFiles() {
        let fileManager = FileManager.default
        let remuxDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("Remux", isDirectory: true)
        guard let enumerator = fileManager.enumerator(
            at: remuxDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        let cutoff = Date().addingTimeInterval(-7 * 24 * 60 * 60)
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey]),
                  values.isDirectory != true,
                  let modified = values.contentModificationDate,
                  modified < cutoff else { continue }
            try? fileManager.removeItem(at: url)
        }
    }
}
