import Foundation

enum GitDirWalker {
    static func walkUpFindingGit(from url: URL) -> URL? {
        var current = url.resolvingSymlinksInPath()
        let fs = FileManager.default
        while current.path != "/" {
            let gitPath = current.appendingPathComponent(".git")
            if fs.fileExists(atPath: gitPath.path) {
                return current
            }
            current = current.deletingLastPathComponent()
        }
        return nil
    }
}
