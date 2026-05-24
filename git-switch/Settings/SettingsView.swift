import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: IdentityStore
    @EnvironmentObject var registry: EditorRegistry

    var body: some View {
        TabView {
            ProfileSettingsTab()
                .tabItem {
                    Label("Profiles", systemImage: "person.fill")
                }

            EditorSettingsTab()
                .tabItem {
                    Label("Editors", systemImage: "doc.text.magnifyingglass")
                }
        }
        .padding()
        .frame(minWidth: 480, minHeight: 340)
    }
}

// MARK: - Profiles Tab

struct ProfileSettingsTab: View {
    @EnvironmentObject var store: IdentityStore
    @State private var editing: Identity? = nil
    @State private var isNewProfile = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            List {
                ForEach(store.profiles) { profile in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.label).font(.headline)
                            Text("\(profile.name)  <\(profile.email)>")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Edit") {
                            editing = profile
                            isNewProfile = false
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { indexSet in
                    for index in indexSet {
                        store.remove(id: store.profiles[index].id)
                    }
                }
                .onMove { store.move(fromOffsets: $0, toOffset: $1) }
            }

            HStack {
                Button("Add Profile…") {
                    isNewProfile = true
                    editing = Identity(label: "", name: "", email: "")
                }
                Spacer()
            }
            .padding()
        }
        .sheet(item: $editing) { profile in
            ProfileEditorView(identity: profile, isNew: isNewProfile) { result in
                if let result = result {
                    if store.profiles.contains(where: { $0.id == result.id }) {
                        store.update(result)
                    } else {
                        store.add(result)
                    }
                }
                editing = nil
            }
            .frame(minWidth: 360, minHeight: 200)
        }
    }
}

// MARK: - Editors Tab

struct EditorSettingsTab: View {
    @EnvironmentObject var registry: EditorRegistry
    @State private var isAdding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            List {
                ForEach(registry.editors) { editor in
                    HStack {
                        Text(editor.displayName)
                        Spacer()
                        if editor.isBuiltIn {
                            Text("Built-in")
                                .font(.caption)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.15))
                                .clipShape(Capsule())
                        }
                    }
                }
                .onDelete { indexSet in
                    for index in indexSet {
                        let editor = registry.editors[index]
                        if !editor.isBuiltIn {
                            registry.remove(id: editor.id)
                        }
                    }
                }
            }

            HStack {
                Button("Add from running app…") {
                    isAdding = true
                }
                Spacer()
            }
            .padding()
        }
        .sheet(isPresented: $isAdding) {
            AddRunningAppSheet { bundleID, displayName in
                registry.add(bundleID: bundleID, displayName: displayName)
                isAdding = false
            }
            .frame(minWidth: 360, minHeight: 280)
        }
    }
}

// MARK: - Add Running App Sheet

struct AddRunningAppSheet: View {
    let onAdd: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var apps: [NSRunningApplication] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Editor from Running App")
                .font(.headline)

            List(apps.filter { $0.bundleIdentifier != nil }, id: \.processIdentifier) { app in
                Button {
                    onAdd(app.bundleIdentifier!, app.localizedName ?? app.bundleIdentifier!)
                } label: {
                    HStack {
                        if let icon = app.icon {
                            Image(nsImage: icon)
                                .resizable()
                                .frame(width: 20, height: 20)
                        }
                        Text(app.localizedName ?? app.bundleIdentifier!)
                        Spacer()
                        Text(app.bundleIdentifier!)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding()
        .onAppear {
            apps = NSWorkspace.shared.runningApplications
                .filter { !$0.isTerminated && $0.bundleIdentifier != nil }
                .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
        }
    }
}
