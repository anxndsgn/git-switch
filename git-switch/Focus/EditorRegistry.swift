import Combine
import Foundation

struct EditorEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var bundleID: String
    var displayName: String
    var isBuiltIn: Bool = false
}

@MainActor
final class EditorRegistry: ObservableObject {
    @Published var editors: [EditorEntry] = []

    private let key = "dev.xinan.git-switch.editors"

    static let builtIns: [EditorEntry] = [
        EditorEntry(bundleID: "com.microsoft.VSCode", displayName: "Visual Studio Code", isBuiltIn: true),
        EditorEntry(bundleID: "com.todesktop.230313mzl4w4u92", displayName: "Cursor", isBuiltIn: true),
    ]

    init() {
        load()
    }

    func isSupported(bundleID: String?) -> Bool {
        guard let id = bundleID else { return false }
        return editors.contains { $0.bundleID == id }
    }

    func displayName(for bundleID: String?) -> String? {
        guard let id = bundleID else { return nil }
        return editors.first { $0.bundleID == id }?.displayName
    }

    func add(bundleID: String, displayName: String) {
        guard !editors.contains(where: { $0.bundleID == bundleID }) else { return }
        editors.append(EditorEntry(bundleID: bundleID, displayName: displayName, isBuiltIn: false))
        save()
    }

    func remove(id: UUID) {
        editors.removeAll { $0.id == id }
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([EditorEntry].self, from: data) else {
            editors = Self.builtIns
            return
        }
        // Merge built-ins on top so they always exist
        var merged = Self.builtIns
        for custom in decoded where !Self.builtIns.contains(where: { $0.bundleID == custom.bundleID }) {
            merged.append(custom)
        }
        editors = merged
    }

    private func save() {
        let custom = editors.filter { !$0.isBuiltIn }
        if let data = try? JSONEncoder().encode(custom) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
