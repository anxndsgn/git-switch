import AppKit

@MainActor
final class MenuBuilder {
    weak var delegate: MenuBuilderDelegate?

    func populate(menu: NSMenu, state: MenuState) {
        menu.removeAllItems()

        // MARK: Global Identity
        menu.addItem(sectionItem("Global Identity"))
        menu.addItem(infoItem("Name:", value: state.globalIdentity.name ?? "(unset)"))
        menu.addItem(infoItem("Email:", value: state.globalIdentity.email ?? "(unset)"))

        let switchGlobal = NSMenuItem(title: "Switch Global To", action: nil, keyEquivalent: "")
        let globalSubmenu = NSMenu()
        for profile in state.profiles {
            let item = NSMenuItem(title: "\(profile.label)  (\(profile.email))", action: #selector(MenuBuilderDelegate.switchGlobalIdentity(_:)), keyEquivalent: "")
            item.representedObject = profile
            item.target = delegate
            globalSubmenu.addItem(item)
        }
        if state.profiles.isEmpty {
            let none = NSMenuItem(title: "No profiles", action: nil, keyEquivalent: "")
            none.isEnabled = false
            globalSubmenu.addItem(none)
        }
        switchGlobal.submenu = globalSubmenu
        menu.addItem(switchGlobal)

        menu.addItem(.separator())

        // MARK: Local Identity
        menu.addItem(sectionItem("Local Identity"))

        if !state.axTrusted {
            let item = NSMenuItem(title: "Enable Accessibility…", action: #selector(MenuBuilderDelegate.openAccessibilitySettings(_:)), keyEquivalent: "")
            item.target = delegate
            menu.addItem(item)
        } else if state.frontEditorName == nil {
            let item = NSMenuItem(title: "No supported editor focused", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        } else if state.workspaceURL == nil, let editorName = state.frontEditorName {
            let item = NSMenuItem(title: "Workspace not detectable for \(editorName)", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            let pick = NSMenuItem(title: "Pick Repository…", action: #selector(MenuBuilderDelegate.pickRepoManually(_:)), keyEquivalent: "")
            pick.target = delegate
            menu.addItem(pick)
        } else if let repo = state.workspaceURL {
            let isGit = GitDirWalker.walkUpFindingGit(from: repo) != nil
            if !isGit {
                let item = NSMenuItem(title: "\(repo.lastPathComponent): not a git repo", action: nil, keyEquivalent: "")
                item.isEnabled = false
                menu.addItem(item)
            } else {
                let displayRepo = repo.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
                var repoTitle = "Repo: \(displayRepo)"
                if state.confidence == .heuristic {
                    repoTitle += "  (detected)"
                }
                let repoItem = NSMenuItem(title: repoTitle, action: nil, keyEquivalent: "")
                repoItem.isEnabled = false
                menu.addItem(repoItem)

                let local = state.localIdentity
                let name = local?.name ?? "(inherits global)"
                let email = local?.email ?? "(inherits global)"
                let nameItem = NSMenuItem(title: "Name: \(name)", action: nil, keyEquivalent: "")
                nameItem.isEnabled = false
                if local?.name == nil { nameItem.attributedTitle = italic(nameItem.title) }
                menu.addItem(nameItem)

                let emailItem = NSMenuItem(title: "Email: \(email)", action: nil, keyEquivalent: "")
                emailItem.isEnabled = false
                if local?.email == nil { emailItem.attributedTitle = italic(emailItem.title) }
                menu.addItem(emailItem)

                let switchLocal = NSMenuItem(title: "Switch Local To", action: nil, keyEquivalent: "")
                let localSubmenu = NSMenu()
                for profile in state.profiles {
                    let item = NSMenuItem(title: "\(profile.label)  (\(profile.email))", action: #selector(MenuBuilderDelegate.switchLocalIdentity(_:)), keyEquivalent: "")
                    item.representedObject = profile
                    item.target = delegate
                    localSubmenu.addItem(item)
                }
                if state.profiles.isEmpty {
                    let none = NSMenuItem(title: "No profiles", action: nil, keyEquivalent: "")
                    none.isEnabled = false
                    localSubmenu.addItem(none)
                }
                let unset = NSMenuItem(title: "Unset Local", action: #selector(MenuBuilderDelegate.unsetLocalIdentity(_:)), keyEquivalent: "")
                unset.target = delegate
                localSubmenu.addItem(.separator())
                localSubmenu.addItem(unset)
                switchLocal.submenu = localSubmenu
                menu.addItem(switchLocal)

                if state.confidence == .heuristic || state.confidence == .manual {
                    let override = NSMenuItem(title: "Override Workspace…", action: #selector(MenuBuilderDelegate.pickRepoManually(_:)), keyEquivalent: "")
                    override.target = delegate
                    menu.addItem(override)
                }
            }
        }

        menu.addItem(.separator())

        // MARK: Settings / Quit
        let settings = NSMenuItem(title: "Settings…", action: #selector(MenuBuilderDelegate.openSettings(_:)), keyEquivalent: ",")
        settings.target = delegate
        settings.keyEquivalentModifierMask = .command
        menu.addItem(settings)

        let quit = NSMenuItem(title: "Quit Git Switch", action: #selector(MenuBuilderDelegate.quit(_:)), keyEquivalent: "q")
        quit.target = delegate
        quit.keyEquivalentModifierMask = .command
        menu.addItem(quit)
    }

    private func sectionItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        let font = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
        item.attributedTitle = NSAttributedString(string: title, attributes: [.font: font])
        return item
    }

    private func infoItem(_ label: String, value: String) -> NSMenuItem {
        let item = NSMenuItem(title: "\(label)  \(value)", action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func italic(_ string: String) -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let italic = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        return NSAttributedString(string: string, attributes: [.font: italic])
    }
}

@objc
protocol MenuBuilderDelegate: AnyObject {
    func switchGlobalIdentity(_ sender: NSMenuItem)
    func switchLocalIdentity(_ sender: NSMenuItem)
    func unsetLocalIdentity(_ sender: NSMenuItem)
    func pickRepoManually(_ sender: NSMenuItem)
    func openAccessibilitySettings(_ sender: NSMenuItem)
    func openSettings(_ sender: NSMenuItem)
    func quit(_ sender: NSMenuItem)
}
