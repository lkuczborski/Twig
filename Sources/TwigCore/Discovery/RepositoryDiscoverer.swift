import Foundation

public struct RepositoryRootStatus: Identifiable, Sendable, Equatable {
    public var id: String { root.path }
    public let root: URL
    public let commonGitDirectory: URL?
    public let isAvailable: Bool
    public let worktreeCount: Int
    public let message: String?
    /// Valid registered checkout paths that are temporarily missing. Watch their
    /// nearest existing ancestors so restoring a drive/folder triggers discovery.
    public let unavailableWorktreeFolders: [URL]
}

public struct RepositoryDiscoveryResult: Sendable {
    public let worktrees: [Worktree]
    public let warnings: [String]
    public let status: RepositoryRootStatus
}

/// Follows Git's registered checkout pointers; never runs Git or repository code.
public struct RepositoryDiscoverer: Sendable {
    public init() {}

    public func discover(at selectedRoot: URL) -> RepositoryDiscoveryResult {
        let root = selectedRoot.standardizedFileURL.resolvingSymlinksInPath()
        let inspector = WorktreeDiscoverer()
        var found: [String: Worktree] = [:]
        var warnings: [String] = []
        var unavailableWorktreeFolders: [URL] = []
        do {
            guard isDirectory(root) else { throw RepositoryError.invalid("Folder unavailable. Reconnect its drive or choose another repository.") }
            let common: URL
            let selected: Worktree?
            let selectedMetadataDirectory: Bool
            if FileManager.default.fileExists(atPath: root.appendingPathComponent(".git").path) {
                let checkout = try inspector.inspect(root)
                guard let directory = checkout.commonGitDirectory else { throw RepositoryError.invalid("Git metadata is unavailable.") }
                common = directory.standardizedFileURL.resolvingSymlinksInPath()
                selected = checkout
                selectedMetadataDirectory = false
            } else if isDirectory(root.appendingPathComponent("objects")), isDirectory(root.appendingPathComponent("refs")) {
                // A bare repository has no main checkout, but can own linked worktrees.
                let head = try readPointer(root.appendingPathComponent("HEAD"))
                guard head.hasPrefix("ref: refs/") || ([40, 64].contains(head.utf8.count) && head.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) })) else {
                    throw RepositoryError.invalid("The repository HEAD is invalid.")
                }
                common = root
                selected = nil
                selectedMetadataDirectory = true
            } else {
                throw RepositoryError.invalid("Choose a Git checkout or a bare repository.")
            }

            // A directory named `.git` can itself be a bare repository. Consult
            // Git's explicit setting before inventing a checkout at its parent.
            let isBare = try bareSetting(in: common) ?? selectedMetadataDirectory
            if let selected, !isBare || selected.gitDirectory?.standardizedFileURL.resolvingSymlinksInPath() != common {
                found[selected.id] = selected
            }

            let repositoryName = common.lastPathComponent == ".git"
                ? common.deletingLastPathComponent().lastPathComponent
                : (common.lastPathComponent.hasSuffix(".git") ? String(common.lastPathComponent.dropLast(4)) : root.lastPathComponent)

            if common.lastPathComponent == ".git", !isBare {
                let mainFolder = common.deletingLastPathComponent()
                do {
                    let main = try inspector.inspect(mainFolder)
                    if main.gitDirectory?.standardizedFileURL.resolvingSymlinksInPath() == common {
                        found[main.id] = main
                    }
                } catch {
                    warnings.append("Could not read the main checkout for ‘\(repositoryName)’: \(error.localizedDescription)")
                }
            }

            let registrations = common.appendingPathComponent("worktrees", isDirectory: true)
            if FileManager.default.fileExists(atPath: registrations.path), !isDirectory(registrations) {
                throw RepositoryError.invalid("Git's worktree registry is unavailable.")
            }
            let registry = try registeredWorktrees(commonGitDirectory: common)
            for worktree in registry.worktrees { found[worktree.id] = worktree }
            unavailableWorktreeFolders += registry.unavailableFolders
            warnings += registry.failures.map { "Skipped ‘\($0.name)’ in ‘\(repositoryName)’: \($0.message)" }
            let worktrees = found.values.map {
                $0.with(repositoryName: repositoryName, source: .repository)
            }.sorted { $0.lastActivity == $1.lastActivity ? $0.id < $1.id : $0.lastActivity > $1.lastActivity }
            return RepositoryDiscoveryResult(worktrees: worktrees, warnings: warnings,
                status: RepositoryRootStatus(root: root, commonGitDirectory: common, isAvailable: true,
                                             worktreeCount: worktrees.count, message: nil,
                                             unavailableWorktreeFolders: unavailableWorktreeFolders))
        } catch {
            let message = error.localizedDescription
            return RepositoryDiscoveryResult(worktrees: [], warnings: ["‘\(root.lastPathComponent)’: \(message)"],
                status: RepositoryRootStatus(root: root, commonGitDirectory: nil, isAvailable: false,
                                             worktreeCount: 0, message: message, unavailableWorktreeFolders: []))
        }
    }

    struct Registry: Sendable {
        var worktrees: [Worktree] = []
        var unavailableFolders: [URL] = []
        var failures: [(name: String, message: String)] = []
    }

    /// Linked worktrees registered in shared Git metadata. Each registration must
    /// point back to the same repository; checkouts are inspected concurrently.
    func registeredWorktrees(commonGitDirectory: URL) throws -> Registry {
        let common = commonGitDirectory.standardizedFileURL.resolvingSymlinksInPath()
        let registrations = common.appendingPathComponent("worktrees", isDirectory: true)
        guard isDirectory(registrations) else { return Registry() }
        let entries = try FileManager.default.contentsOfDirectory(at: registrations, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            .filter(isDirectory)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !Task.isCancelled else { return Registry() }
        enum Outcome: Sendable { case found(Worktree), unavailable(URL, String), failed(String) }
        let outcomes = Parallel.map(entries) { admin -> Outcome in
            let discoverer = RepositoryDiscoverer()
            do {
                let pointer = try discoverer.readPointer(admin.appendingPathComponent("gitdir"))
                let dotGit = discoverer.resolve(pointer, relativeTo: admin).resolvingSymlinksInPath()
                guard dotGit.lastPathComponent == ".git" else { throw RepositoryError.invalid("The checkout pointer is invalid.") }
                let commonPointer = try discoverer.readPointer(admin.appendingPathComponent("commondir"))
                guard discoverer.resolve(commonPointer, relativeTo: admin).resolvingSymlinksInPath() == common else {
                    throw RepositoryError.invalid("The registration belongs to a different repository.")
                }
                let folder = dotGit.deletingLastPathComponent()
                guard discoverer.isDirectory(folder), FileManager.default.fileExists(atPath: dotGit.path) else {
                    return .unavailable(folder, "The checkout folder is unavailable.")
                }
                let worktree = try WorktreeDiscoverer().inspect(folder)
                guard worktree.gitDirectory?.standardizedFileURL.resolvingSymlinksInPath() == admin.standardizedFileURL.resolvingSymlinksInPath(),
                      worktree.commonGitDirectory?.standardizedFileURL.resolvingSymlinksInPath() == common else {
                    throw RepositoryError.invalid("The registration belongs to a different checkout.")
                }
                return .found(worktree)
            } catch {
                return .failed(error.localizedDescription)
            }
        }
        var registry = Registry()
        for (admin, outcome) in zip(entries, outcomes) {
            switch outcome {
            case .found(let worktree): registry.worktrees.append(worktree)
            case .unavailable(let folder, let message):
                registry.unavailableFolders.append(folder)
                registry.failures.append((admin.lastPathComponent, message))
            case .failed(let message): registry.failures.append((admin.lastPathComponent, message))
            }
        }
        return registry
    }

    fileprivate func isDirectory(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false }
        return values.isDirectory == true && values.isSymbolicLink != true
    }

    fileprivate func readPointer(_ url: URL) throws -> String {
        let value = try readMetadata(url).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains("\n"), !value.contains("\r"), !value.contains("\0") else {
            throw RepositoryError.invalid("The Git metadata pointer is invalid.")
        }
        return value
    }

    private func readMetadata(_ url: URL, maximumBytes: Int = 16_384) throws -> String {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true, (values.fileSize ?? maximumBytes + 1) <= maximumBytes else {
            throw RepositoryError.invalid("Git metadata is not a small regular file.")
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: maximumBytes + 1) ?? Data()
        guard data.count <= maximumBytes, let text = String(data: data, encoding: .utf8) else {
            throw RepositoryError.invalid("Git metadata is too large or not UTF-8.")
        }
        return text
    }

    /// Reads only the local core.bare value; config includes and commands are not evaluated.
    private func bareSetting(in common: URL) throws -> Bool? {
        let config = common.appendingPathComponent("config")
        guard FileManager.default.fileExists(atPath: config.path) else { return nil }
        let text = try readMetadata(config, maximumBytes: 65_536)
        var inCore = false
        var result: Bool?
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.split(maxSplits: 1, omittingEmptySubsequences: false, whereSeparator: { $0 == "#" || $0 == ";" }).first.map(String.init)?
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
            guard !line.isEmpty else { continue }
            if line.hasPrefix("[") { inCore = line == "[core]"; continue }
            guard inCore else { continue }
            let pair = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.first?.trimmingCharacters(in: .whitespaces) == "bare" else { continue }
            if pair.count == 1 { result = true; continue }
            switch pair[1].trimmingCharacters(in: CharacterSet(charactersIn: " \t\"")) {
            case "true", "yes", "on", "1": result = true
            case "false", "no", "off", "0", "": result = false
            default: throw RepositoryError.invalid("The core.bare setting is invalid.")
            }
        }
        return result
    }

    fileprivate func resolve(_ path: String, relativeTo folder: URL) -> URL {
        (path.hasPrefix("/") ? URL(fileURLWithPath: path) : folder.appendingPathComponent(path)).standardizedFileURL
    }
}

private enum RepositoryError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { switch self { case .invalid(let reason): reason } }
}
