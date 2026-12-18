import AppKit
import TawnyCore

/// The menu on a right-click (or Control-click) of the owl: Settings…, Check for Updates… and
/// Quit Tawny, with Download Tawny x.y.z… at the top when an update has been found.
@MainActor
final class OwlMenu: NSObject {
    private let updates: UpdateChecker
    private let onOpenSettings: () -> Void

    init(updates: UpdateChecker, onOpenSettings: @escaping () -> Void) {
        self.updates = updates
        self.onOpenSettings = onOpenSettings
    }

    func show(below button: NSStatusBarButton) {
        let menu = NSMenu()
        if let release = updates.availableUpdate {
            let version = AppVersion(release.version)?.description ?? release.version
            menu.addItem(item(String(localized: "Download Tawny \(String(describing: version))…"), #selector(downloadUpdate)))
            menu.addItem(.separator())
        }
        menu.addItem(item(String(localized: "Settings…"), #selector(openSettings), key: ","))
        menu.addItem(item(String(localized: "Check for Updates…"), #selector(checkForUpdates)))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Quit Tawny"), #selector(quit), key: "q"))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func openSettings() {
        onOpenSettings()
    }

    /// Opens Settings → General, where the result shows, and checks.
    @objc private func checkForUpdates() {
        onOpenSettings()
        Task { await updates.check() }
    }

    @objc private func downloadUpdate() {
        if let release = updates.availableUpdate {
            NSWorkspace.shared.open(release.url)
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
