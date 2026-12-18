import Foundation
import TawnyCore
import TawnyGit

/// Adding, finding and removing repositories: from the popover (results in the footer) and from
/// Settings → Repositories (results shown in the pane).
public extension PopoverModel {
    func addRepository() {
        Task {
            if let message = await addRepositoryFromPicker() {
                showFooter(message.text, isSuccess: message.isSuccess)
            }
        }
    }

    /// Asks for a folder and adds its repository. `nil` if the picker was cancelled.
    func addRepositoryFromPicker() async -> FooterMessage? {
        guard let store, let url = await host?.chooseFolder(
            title: String(localized: "Add Repository"),
            prompt: String(localized: "Add"),
            message: String(localized: "Choose a folder inside a Git repository.")
        ) else { return nil }
        let countBefore = store.items.count
        do throws(GitError) {
            let repository = try await store.add(url)
            return store.items.count > countBefore
                ? FooterMessage(text: String(localized: "Added \(String(describing: repository.displayName))."), isSuccess: true)
                : FooterMessage(text: String(localized: "\(String(describing: repository.displayName)) is already in Tawny."), isSuccess: true)
        } catch {
            return FooterMessage(
                text: error.kind == .notARepository
                    ? String(localized: "\(String(describing: url.lastPathComponent)) isn’t in a Git repository. Choose the repository’s folder, or one inside it.")
                    : ErrorCopy(error, action: nil).message,
                isSuccess: false
            )
        }
    }

    func scanFolder() {
        Task {
            if let message = await scanFolderFromPicker() {
                showFooter(message.text, isSuccess: message.isSuccess)
            }
        }
    }

    /// Asks for a folder and adds every repository in it. `nil` if the picker was cancelled.
    func scanFolderFromPicker() async -> FooterMessage? {
        guard let store, let url = await host?.chooseFolder(
            title: String(localized: "Scan Folder"),
            prompt: String(localized: "Scan"),
            message: String(localized: "Tawny adds every Git repository it finds in this folder.")
        ) else { return nil }
        let outcome = await store.addRepositories(in: url)
        return FooterMessage(text: Self.scanSummary(outcome, folder: url.lastPathComponent), isSuccess: !outcome.added.isEmpty)
    }

    internal nonisolated static func scanSummary(_ outcome: RepositoryStore.ScanOutcome, folder: String) -> String {
        if !outcome.added.isEmpty {
            let count = OverviewPresentation.countLabel(outcome.added.count, "repository", plural: "repositories")
            return String(localized: "Added \(String(describing: count)) from \(String(describing: folder)).")
        }
        if outcome.alreadyAdded > 0 {
            return String(localized: "Every repository in \(String(describing: folder)) is already in Tawny.")
        }
        return String(localized: "No Git repositories found in \(String(describing: folder)).")
    }

    func locate(_ id: UUID) {
        Task {
            guard let store, let item = item(id), let url = await host?.chooseFolder(
                title: String(localized: "Locate \(String(describing: item.repository.displayName))"),
                prompt: String(localized: "Choose"),
                message: String(localized: "Choose the folder where \(String(describing: item.repository.displayName)) is now.")
            ) else { return }
            do throws(GitError) {
                try await store.relocate(id, to: url)
                showFooter(String(localized: "Found \(String(describing: item.repository.displayName))."), isSuccess: true)
            } catch {
                showFooter(
                    error.kind == .notARepository ? String(localized: "That folder isn’t in a Git repository.") : ErrorCopy(error, action: nil)
                        .message,
                    isSuccess: false
                )
            }
        }
    }

    func remove(_ id: UUID) {
        Task {
            if let message = await confirmAndRemove(id) {
                showFooter(message.text, isSuccess: message.isSuccess)
            }
        }
    }

    /// Asks first, then removes the repository from Tawny. Nothing on disk changes.
    /// `nil` if cancelled.
    func confirmAndRemove(_ id: UUID) async -> FooterMessage? {
        guard let store, let item = item(id),
              await host?.confirmRemove(name: item.repository.displayName) == true else { return nil }
        if expandedID == id {
            expandedID = nil
        }
        failures[id] = nil
        drafts[id] = nil
        histories[id] = nil
        branchesByRepo[id] = nil
        switchErrors[id] = nil
        store.remove(id)
        return FooterMessage(text: String(localized: "Removed \(String(describing: item.repository.displayName)) from Tawny."), isSuccess: true)
    }
}
