<picture>
  <source media="(prefers-color-scheme: dark)" srcset="screenshots/banner-dark.png">
  <img src="screenshots/banner-light.png" alt="Tawny for Git: all your Git repositories, in the menu bar. An owl sits on a branch that grows out of a commit graph.">
</picture>

# Tawny for Git

Tawny is a small macOS menu bar app that watches your local Git repositories. See what changed across all of them at a glance, then commit, pull or push in a click or two, without opening a terminal or an IDE.

**[Download Tawny](https://github.com/YuLiangGoh/tawny/releases/latest)** · macOS 15 or later · free and open source · [how to install](#install)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/side-panel-dark.png">
    <img src="screenshots/side-panel-light.png" width="740" alt="Tawny with track-api expanded and src/routes/user.ts selected: beside the popover, a panel shows the file's diff, with line numbers, removed lines in red and added lines in green.">
  </picture>
</p>

## What it does

- **One list for every repository**, with problems first, then work in progress, then the rest.
- **Commit, push and pull** from the menu bar, choosing the files that go in.
- **See the diff first**, beside the list or [side by side](#diffs).
- **[History and a full graph](#history-and-graph)** of branches and merges, with what you haven't pushed or pulled marked.
- **[Branches, merges and stashes](#branches-merges-and-stashes)**: switch, create, merge and resolve conflicts, stash and pop.
- **[Suggested commit messages](#suggested-commit-messages)** in your repository's style. Optional.
- **[Pull request status](#pull-request-status)** from GitHub and GitLab. Optional.
- **[SSH set up for you](#git-over-ssh)**, step by step.
- **Stays current by itself**: it refreshes when files change and fetches in the background, and can [notify you](#notifications-and-groups) about new commits.

Tawny runs your own `git`, so your SSH keys, credential helpers, hooks and `pull.rebase` settings work as they do in Terminal.

### The owl

The owl in the menu bar shows the most urgent state across all your repositories, and can show the number of changed files beside it.

<p align="center">
  <img src="screenshots/owl.gif" width="640" alt="The owl's five states: asleep with two z's when everything is clean, awake with uncommitted changes, a wing raised with commits to push, leaning towards a filled commit with commits to pull, and puffed up beside a red commit when a repository needs attention.">
</p>

It also acts out what you do: it flies off with a push, lands with a pull and pecks a commit into place. With Reduce Motion on, it holds still.

## Requirements

- macOS 15 or later, on Apple silicon or Intel.
- Git. Tawny looks in Homebrew's folders first, then uses the Xcode Command Line Tools (`xcode-select --install`). You can choose another `git` in Settings → Git & Refresh.

## Install

With [Homebrew](https://brew.sh):

```sh
brew install --cask yulianggoh/tap/tawny
```

Or from the disk image:

1. Download `Tawny.dmg` from [Releases](https://github.com/YuLiangGoh/tawny/releases/latest) and open it.
2. Drag **Tawny** to **Applications**.
3. Open Tawny from your Applications folder. The first time, macOS asks whether to open an app downloaded from the internet: choose **Open**.

The owl appears in the menu bar, which is where Tawny lives rather than in the Dock. You can now eject the disk image and delete the download.

Tawny is signed with an Apple Developer ID and notarized, which means Apple has checked it for malicious software.

You can also [build Tawny from source](#development).

## Getting started

Click the owl in the menu bar, or press **⌥⌘G** from any app. Then choose **Add Repository…** for one repository, or **Scan Folder…** to add every repository in a folder such as `~/code`. You can change the list later in Settings → Repositories.

To open Tawny every time you log in, turn on **Open Tawny when you log in** in Settings → General.

### Keyboard

| Keys | What it does |
|---|---|
| ⌥⌘G | Show or hide Tawny, from any app (change it in Settings → General) |
| ⌘F | Search repositories by name or branch |
| ⌘B | Open or close the branch switcher |
| ⌥-click or ⌥↩ on a branch | Merge it into the current branch |
| ⇧⌘G | Open the full graph window for the expanded repository |
| ↑ ↓ | Move between repositories, their files and their commits |
| Return or Space | Expand or collapse a repository; on a file or commit, show or hide its details |
| ⌥⌘M | Suggest a commit message for the selected files |
| ⌘↩ | Commit, from the commit message |
| ⇧⌘↩ | Commit and push |
| ⌘R | Refresh every repository |
| ⌘, | Settings |
| Esc | Go back one step, then close |

Right-click the owl for Settings…, Check for Updates… and Quit Tawny.

## More about the features

### Diffs

Click a file, or press Space on it, to open its diff beside the popover. ↑ and ↓ move from file to file, and ⇧⌘D switches to side by side.

### History and graph

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/commit-detail-dark.png">
    <img src="screenshots/commit-detail-light.png" width="740" alt="Tawny with docs-site's History open and a commit selected: beside the popover, a panel shows the commit's message, its author and committer, and the two files it changed.">
  </picture>
</p>

Click a commit to see its message, author and files. You can copy its hash, open it on GitHub, GitLab or Bitbucket, or revert it with a new commit. ⇧⌘G opens the repository's complete history in its own window, where you can filter by branch and tag and search.

### Branches, merges and stashes

Click the branch in an expanded repository, or press ⌘B, to switch or create branches. Right-click a branch there to merge it into the current one; nothing is pushed.

If a merge stops on conflicts, Tawny lists those files first and offers Keep Ours, Keep Theirs, Mark Resolved and Abort Merge…. For anything finer, use your own editor: Tawny has no merge editor.

Stash changes from the More menu, and pop, apply or drop them from Changes.

### Suggested commit messages

Press ⌥⌘M in the commit field for a message in your repository's style. It's off until you choose Apple's on-device model (macOS 26 with Apple Intelligence) or Claude with your own API key in Settings → Commit Messages. It never commits by itself. [Privacy](#privacy) says what is sent.

### Pull request status

See the current branch's pull or merge request, with its checks and reviews. Turn it on for github.com, gitlab.com, GitHub Enterprise or your own GitLab in Settings → Accounts. Tawny uses your `gh` or `glab` sign-in, or a read-only token you paste.

The **MR** tab lists open GitLab merge requests across all branches of your tracked projects, newest activity first.
Enable each GitLab host in Settings → Accounts. Search by project, title, number, author or branch.
Click a card to open it in GitLab. Multiple local checkouts of one project count once. The tab hides the total
if any project fails to load. Refresh (⌘R) in this tab queries GitLab without fetching Git changes.

### Git over SSH

Settings → Accounts checks whether SSH works for each site and walks you through what's missing: the host key, a key of your own, and switching repositories from HTTPS. It backs up `~/.ssh/config` before changing it.

### Notifications and groups

Tawny fetches every 15 minutes unless you change it, and can tell you when there are commits to pull (off by default). Pin repositories or put them in groups when the list gets long.

## Updates

Tawny checks [Releases](https://github.com/YuLiangGoh/tawny/releases) once a day and tells you when there's a new version, in Settings → General and in the owl's menu. To update, quit Tawny, download the new version, drag it to Applications and choose **Replace**. If you installed it with Homebrew, run `brew upgrade --cask tawny` instead. You can turn the check off in Settings → General.

## Privacy

Everything Tawny does happens on your Mac, unless you choose Claude for Suggest Message (below). It has no account, no analytics and no telemetry.

Tawny connects to the network in these ways:

- **Git**, to your own remotes: background fetches (change or turn them off in Settings → Git & Refresh) and the pulls and pushes you ask for.
- **The update check**: once a day, it asks GitHub for the latest release of Tawny. Turn it off in Settings → General.
- **Pull request status**, only if you turn it on for a site in Settings → Accounts: it asks that site about your repositories' current branches. It only reads, except when you choose Add Key, which uploads your SSH public key to your account there.
- **Suggest Message with Claude**, only if you choose Claude in Settings → Commit Messages and add your own API key: each time you press Suggest Message, Tawny sends Anthropic the diff of the files selected for the commit, their paths and line counts, the branch name and the last 10 commit subjects. Nothing is sent before that. Files that look like secrets (`.env` files, keys, certificates, encrypted files, or anything marked `tawny-private` in `.gitattributes`) are never sent, not even their names; binary and generated files go as line counts only. With Apple's on-device model, nothing leaves your Mac.

Your repository list and settings are stored in `~/Library/Application Support/Tawny/` and Tawny's preferences. Tawny never sees or stores your Git credentials: Git and your credential helper handle them. The only secrets Tawny keeps are a pull request token you choose to paste in Settings → Accounts and an Anthropic API key you choose to add in Settings → Commit Messages, both in your Keychain. SSH setup only changes `~/.ssh` when you click it: a new key, a block added to the end of `~/.ssh/config` (after a backup), or host keys added to `known_hosts`. A key's passphrase goes to the macOS Keychain through `ssh-add`, as Terminal would store it.

## Development

To run Tawny from source you need Xcode 16 or later, and a few tools from Homebrew. No Apple Developer account is needed.

```sh
brew install xcodegen swiftlint swiftformat
git clone https://github.com/YuLiangGoh/tawny.git
cd tawny
make run      # build Tawny and open it
```

Other useful commands:

```sh
make demo     # open Tawny with made-up repositories, so yours aren't touched
make test     # unit tests (real git, temporary repositories)
make uitest   # UI tests that drive the real app
make lint     # check style, as CI does
make format   # fix formatting
```

`Tawny.xcodeproj` is generated from `project.yml` and isn't committed. Run `make project` after changing `project.yml` or adding files.

Pull requests are welcome: branch from `develop` and open them against `develop`.

## Licence

MIT. See [LICENSE](LICENSE).

Tawny is an independent project. It isn't affiliated with or endorsed by the Git project.

### Opt in to an HTTP-only GitLab server (local builds)

HTTPS is the default. HTTP exposes your token and repository data to anyone on the network path.
Prefer TLS. If required, use a read-only token on a trusted network. Before signing your local build,
add both entries to the app's Info.plist (replace the example host in both places).

```sh
plutil -insert TawnyHTTPGitLabHost -string git.example.org "$APP/Contents/Info.plist"
plutil -insert NSAppTransportSecurity -json '{"NSExceptionDomains":{"git.example.org":{"NSExceptionAllowsInsecureHTTPLoads":true}}}' "$APP/Contents/Info.plist"
```

Only GitLab account checks and merge request reads for this exact host use HTTP.
Redirects are blocked. SSH key uploads still require HTTPS. Do not commit private hostnames or tokens.

### Simplified Chinese

Tawny follows the macOS app language. Select Simplified Chinese or English in
System Settings → General → Language & Region → Applications, then relaunch Tawny.
The Simplified Chinese translations are in `Tawny/zh-Hans.lproj/Localizable.strings`.
Git terminology follows SourceGit's Simplified Chinese locale, including 拉取 (fetch),
拉回 (pull), 推送 (push), 贮藏 (stash) and 变基 (rebase).
