import Foundation

struct MenuState {
    let globalIdentity: GitIdentity
    let profiles: [Identity]
    let frontEditorName: String?
    let workspaceURL: URL?
    let localIdentity: GitIdentity?
    let axTrusted: Bool
    let confidence: ResolutionConfidence?
}
