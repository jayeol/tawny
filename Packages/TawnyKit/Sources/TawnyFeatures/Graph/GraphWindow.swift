import AppKit
import SwiftUI
import TawnyCore

/// Factory for a repository's standalone full graph window (Phase 19).
@MainActor
public enum GraphWindow {
    public static let defaultSize = NSSize(width: 1120, height: 680)
    public static let minSize = NSSize(width: 860, height: 520)

    public static func make(model: GraphModel, store: RepositoryStore, settings: AppSettings? = nil) -> NSWindow {
        let controller = NSHostingController(rootView: GraphWindowView(model: model, store: store, settings: settings))
        let window = NSWindow(contentViewController: controller)
        window.title = String(localized: "\(String(describing: model.repositoryName)) — Graph")
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.minSize = minSize
        window.isReleasedWhenClosed = false
        window.identifier = NSUserInterfaceItemIdentifier("graph-window-\(model.repositoryID.uuidString)")
        window.setContentSize(defaultSize)
        window.center()
        // Remembers size and position per repository.
        window.setFrameAutosaveName("TawnyGraphWindow-\(model.repositoryID.uuidString)")
        return window
    }
}
