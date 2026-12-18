import AppKit
import SwiftUI
import TawnyCore
import TawnyDesign
import TawnyGit

/// Settings → Git & Refresh (spec 9.4): auto-fetch, refreshing on file changes, and which `git`.
struct GitRefreshPane: View {
    let model: PopoverModel
    @Bindable var settings: AppSettings
    @State private var pathText = ""
    @State private var gitStatus: GitStatusLine?

    var body: some View {
        Form {
            Section {
                Picker(String(localized: "Fetch automatically"), selection: $settings.autoFetchInterval) {
                    ForEach(AutoFetchInterval.allCases, id: \.self) { interval in
                        Text(Self.title(interval)).tag(interval)
                    }
                }
                .accessibilityIdentifier("auto-fetch-picker")
                LabeledContent(String(localized: "Last fetch")) {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(lastFetchText(now: context.date))
                    }
                }
            } header: {
                Text(String(localized: "Fetching"))
            } footer: {
                Text(String(localized: "settings.GitRefreshPane.help", defaultValue: """
                Fetching downloads new commits from your remotes so Tawny can show what’s incoming. \
                It never changes your files or branches: Pull does that.
                """))
                .foregroundStyle(TawnyColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Toggle(String(localized: "Refresh when files change"), isOn: $settings.refreshesOnFileChange)
                    .accessibilityIdentifier("file-watching-toggle")
            } header: {
                Text(String(localized: "Status"))
            } footer: {
                Text(
                    settings.refreshesOnFileChange
                        ? String(localized: "Tawny updates a repository a moment after you save a file or run Git in Terminal.")
                        : String(localized: "Tawny updates repositories when you press Refresh, after an action, and on each fetch.")
                )
                .foregroundStyle(TawnyColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                LabeledContent(String(localized: "Path to git")) {
                    HStack(spacing: TawnySpace.s6) {
                        TextField(String(localized: "Path to git"), text: $pathText, prompt: Text(String(localized: "Automatic")))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .frame(minWidth: 180)
                            .onSubmit(applyPath)
                            .accessibilityIdentifier("git-path-field")
                        Button(String(localized: "Choose…"), action: choosePath)
                    }
                }
                // Holds its line while Git is checked, so the window doesn't jump when the result arrives.
                Group {
                    if let gitStatus {
                        Label(
                            gitStatus.text,
                            systemImage: gitStatus.isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle"
                        )
                        .foregroundStyle(gitStatus.isProblem ? TawnyColor.warning : TawnyColor.textSecondary)
                    } else {
                        Label(String(localized: "Looking for Git…"), systemImage: "ellipsis.circle")
                            .foregroundStyle(TawnyColor.textSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("git-status")
                if settings.gitPath != nil {
                    Button(String(localized: "Find Git Automatically")) {
                        pathText = ""
                        applyPath()
                    }
                }
            } header: {
                Text("Git")
            } footer: {
                Text(String(localized: "Leave empty and Tawny looks in Homebrew’s folders, then uses the Xcode Command Line Tools."))
                    .foregroundStyle(TawnyColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .onAppear { pathText = settings.gitPath ?? "" }
        .task(id: settings.gitPath) { gitStatus = await GitStatusLine.check(settings.gitPath) }
    }

    static func title(_ interval: AutoFetchInterval) -> String {
        interval == .off ? String(localized: "Off") : String(localized: "Every \(String(describing: interval.rawValue)) minutes")
    }

    private func lastFetchText(now: Date) -> String {
        let latest = model.items.compactMap(\.snapshot.lastFetched).max()
        return OverviewPresentation.updatedText(latest, now: now) ?? String(localized: "Not yet")
    }

    private func applyPath() {
        let trimmed = pathText.trimmingCharacters(in: .whitespaces)
        let path = trimmed.isEmpty ? nil : (trimmed as NSString).expandingTildeInPath
        if settings.gitPath != path {
            settings.gitPath = path
        }
    }

    private func choosePath() {
        let picker = NSOpenPanel()
        picker.title = String(localized: "Choose Git")
        picker.prompt = String(localized: "Choose")
        picker.message = String(localized: "Choose the git program Tawny should use.")
        picker.canChooseFiles = true
        picker.canChooseDirectories = false
        picker.showsHiddenFiles = true
        picker.treatsFilePackagesAsDirectories = true
        picker.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin")
        guard picker.runModal() == .OK, let url = picker.url else { return }
        pathText = url.path
        applyPath()
    }
}

/// Which `git` Tawny is using, in words.
struct GitStatusLine: Equatable {
    var text: String
    var isProblem: Bool

    static func check(
        _ preferredPath: String?,
        isUsable: @Sendable (String) -> Bool = GitLocator.isUsableExecutable
    ) async -> GitStatusLine {
        let located = GitLocator.locate(preferredPath: preferredPath, isUsable: isUsable)
        if let preferredPath, !isUsable(preferredPath) {
            let fallback = located.map { String(localized: "Using \(String(describing: $0.path)) instead.") } ?? String(localized: "Tawny can’t find another one.")
            return GitStatusLine(text: String(localized: "There’s no git Tawny can run at \(String(describing: preferredPath)). \(String(describing: fallback))"), isProblem: true)
        }
        guard let located else {
            return GitStatusLine(
                text: String(localized: "Tawny can’t find Git. Install the Xcode Command Line Tools, or choose a git above."),
                isProblem: true
            )
        }
        let result = try? await GitRunner(executableURL: located).run(["--version"], timeout: .seconds(5))
        let version = result?.succeeded == true ? result?.output.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        return GitStatusLine(text: String(localized: "Using \(String(describing: located.path))") + (version.map { " (\($0))" } ?? ""), isProblem: false)
    }
}
