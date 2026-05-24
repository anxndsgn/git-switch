import Foundation

struct Identity: Codable, Identifiable, Hashable {
    var id = UUID()
    var label: String
    var name: String
    var email: String
}

struct GitIdentity: Hashable {
    let name: String?
    let email: String?

    var isSet: Bool { name != nil || email != nil }
}
