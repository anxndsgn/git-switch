import Combine
import Foundation

@MainActor
final class IdentityStore: ObservableObject {
    @Published var profiles: [Identity] = []

    private let key = "dev.xinan.git-switch.profiles"

    init() {
        load()
    }

    func add(_ identity: Identity) {
        profiles.append(identity)
        save()
    }

    func update(_ identity: Identity) {
        if let idx = profiles.firstIndex(where: { $0.id == identity.id }) {
            profiles[idx] = identity
            save()
        }
    }

    func remove(id: UUID) {
        profiles.removeAll { $0.id == id }
        save()
    }

    func move(fromOffsets indices: IndexSet, toOffset offset: Int) {
        let moved = indices.sorted().map { profiles[$0] }
        for index in indices.sorted(by: >) {
            profiles.remove(at: index)
        }
        let adjustedOffset = offset - indices.filter { $0 < offset }.count
        profiles.insert(contentsOf: moved, at: adjustedOffset)
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([Identity].self, from: data) else {
            return
        }
        profiles = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
