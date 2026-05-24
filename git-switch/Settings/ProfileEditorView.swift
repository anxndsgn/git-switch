import SwiftUI

struct ProfileEditorView: View {
    @State var identity: Identity
    let isNew: Bool
    let onDone: (Identity?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isNew ? "Add Profile" : "Edit Profile")
                .font(.headline)

            Form {
                TextField("Label", text: $identity.label)
                    .textFieldStyle(.roundedBorder)
                TextField("Name", text: $identity.name)
                    .textFieldStyle(.roundedBorder)
                TextField("Email", text: $identity.email)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    onDone(nil)
                }
                .keyboardShortcut(.cancelAction)
                Button("Save") {
                    onDone(identity)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(identity.label.isEmpty || identity.name.isEmpty || identity.email.isEmpty)
            }
        }
        .padding()
        .frame(minWidth: 360)
    }
}
