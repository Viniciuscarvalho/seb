import CryptoKit
import Foundation

public enum SebVersion {
    public static let current = "0.1.0"
}

public enum SebError: Error, CustomStringConvertible {
    case unknownCommand(String)
    case invalidArguments(String)
    case fileReadFailed(String)

    public var description: String {
        switch self {
        case .unknownCommand(let command):
            return "Unknown command: \(command)"
        case .invalidArguments(let message):
            return message
        case .fileReadFailed(let path):
            return "Could not read \(path)"
        }
    }
}

public enum StackOverlay: String, Codable, CaseIterable, Comparable, Sendable {
    case swiftIOS = "swift-ios"
    case nodeTypescript = "node-typescript"
    case python
    case go

    public static func < (lhs: StackOverlay, rhs: StackOverlay) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct InitOptions: Sendable {
    public var path: URL
    public var dryRun: Bool
    public var assumeYes: Bool

    public init(path: URL, dryRun: Bool = false, assumeYes: Bool = false) {
        self.path = path
        self.dryRun = dryRun
        self.assumeYes = assumeYes
    }
}

public struct DoctorReport: Sendable {
    public let root: URL
    public let overlays: [StackOverlay]
    public let hasEngineeringDirectory: Bool
    public let hasLockFile: Bool
    public let adapterStatuses: [String]

    public var rendered: String {
        var lines = [
            "seb doctor",
            "Project root: \(root.path)",
            "Detected overlays: \(overlays.map(\.rawValue).joined(separator: ", ").nilIfEmpty ?? "none")",
            ".engineering: \(hasEngineeringDirectory ? "present" : "missing")",
            "seb.lock.json: \(hasLockFile ? "present" : "missing")"
        ]
        lines.append(contentsOf: adapterStatuses)
        return lines.joined(separator: "\n")
    }
}

public struct InitReport: Sendable {
    public let root: URL
    public let dryRun: Bool
    public let overlays: [StackOverlay]
    public let actions: [String]
    public let driftedPaths: [String]
    public let backups: [String]

    public var rendered: String {
        var lines: [String] = [
            dryRun ? "seb init dry run" : "seb init complete",
            "Project root: \(root.path)",
            "Detected overlays: \(overlays.map(\.rawValue).joined(separator: ", ").nilIfEmpty ?? "none")"
        ]
        if actions.isEmpty {
            lines.append("No changes needed.")
        } else {
            lines.append(contentsOf: actions.map { "- \($0)" })
        }
        if !driftedPaths.isEmpty {
            lines.append("Drift detected:")
            lines.append(contentsOf: driftedPaths.map { "- \($0)" })
        }
        if !backups.isEmpty {
            lines.append("Backups:")
            lines.append(contentsOf: backups.map { "- \($0)" })
        }
        return lines.joined(separator: "\n")
    }
}

public enum ProjectRootDetector {
    public static func detect(startingAt start: URL, fileManager: FileManager = .default) -> URL {
        let normalized = start.standardizedFileURL
        let startIsDirectory = fileManager.directoryExists(at: normalized)
        let startingDirectory = startIsDirectory ? normalized : normalized.deletingLastPathComponent()

        if let gitRoot = firstAncestor(from: startingDirectory, matching: { directory in
            fileManager.directoryExists(at: directory.appendingPathComponent(".git"))
        }) {
            return gitRoot
        }

        if let manifestRoot = firstAncestor(from: startingDirectory, matching: { directory in
            hasRootManifest(in: directory, fileManager: fileManager)
        }) {
            return manifestRoot
        }

        return startingDirectory
    }

    private static func firstAncestor(from start: URL, matching predicate: (URL) -> Bool) -> URL? {
        var current = start
        while true {
            if current.path == "/" {
                return nil
            }
            if predicate(current) {
                return current
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                return nil
            }
            current = parent
        }
    }

    private static func hasRootManifest(in directory: URL, fileManager: FileManager) -> Bool {
        let fileManifests = [
            "Package.swift",
            "package.json",
            "tsconfig.json",
            "pyproject.toml",
            "requirements.txt",
            "uv.lock",
            "go.mod"
        ]
        if fileManifests.contains(where: { fileManager.fileExists(at: directory.appendingPathComponent($0)) }) {
            return true
        }
        return fileManager.childNames(in: directory).contains { name in
            name.hasSuffix(".xcodeproj") || name.hasSuffix(".xcworkspace")
        }
    }
}

public enum StackDetector {
    public static func detect(in root: URL, fileManager: FileManager = .default) -> [StackOverlay] {
        var overlays = Set<StackOverlay>()
        let children = fileManager.childNames(in: root)

        if fileManager.fileExists(at: root.appendingPathComponent("Package.swift"))
            || children.contains(where: { $0.hasSuffix(".xcodeproj") || $0.hasSuffix(".xcworkspace") }) {
            overlays.insert(.swiftIOS)
        }

        let nodeFiles = [
            "package.json",
            "tsconfig.json",
            "package-lock.json",
            "yarn.lock",
            "pnpm-lock.yaml",
            "bun.lockb",
            "bun.lock"
        ]
        if nodeFiles.contains(where: { fileManager.fileExists(at: root.appendingPathComponent($0)) }) {
            overlays.insert(.nodeTypescript)
        }

        let pythonFiles = ["pyproject.toml", "requirements.txt", "uv.lock"]
        if pythonFiles.contains(where: { fileManager.fileExists(at: root.appendingPathComponent($0)) }) {
            overlays.insert(.python)
        }

        if fileManager.fileExists(at: root.appendingPathComponent("go.mod")) {
            overlays.insert(.go)
        }

        return overlays.sorted()
    }
}

public struct MarkerMergeResult: Sendable {
    public let content: String
    public let hadExistingMarker: Bool
    public let driftDetected: Bool
}

public enum MarkerMerge {
    public static let begin = "<!-- seb:begin runtime-adapter v1 -->"
    public static let end = "<!-- seb:end runtime-adapter -->"

    public static func managedBlock(body: String) -> String {
        "\(begin)\n\(body.trimmingCharacters(in: .whitespacesAndNewlines))\n\(end)"
    }

    public static func merge(existing: String?, managedBlock: String) -> MarkerMergeResult {
        guard let existing else {
            return MarkerMergeResult(content: managedBlock + "\n", hadExistingMarker: false, driftDetected: false)
        }

        guard
            let beginRange = existing.range(of: begin),
            let endRange = existing.range(of: end, range: beginRange.upperBound..<existing.endIndex)
        else {
            let separator = existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : "\n\n"
            return MarkerMergeResult(
                content: existing.trimmingTrailingWhitespaceAndNewlines + separator + managedBlock + "\n",
                hadExistingMarker: false,
                driftDetected: false
            )
        }

        let fullMarkerRange = beginRange.lowerBound..<endRange.upperBound
        let previousBlock = String(existing[fullMarkerRange])
        let drift = previousBlock != managedBlock
        var updated = existing
        updated.replaceSubrange(fullMarkerRange, with: managedBlock)
        if !updated.hasSuffix("\n") {
            updated += "\n"
        }
        return MarkerMergeResult(content: updated, hadExistingMarker: true, driftDetected: drift)
    }
}

public final class SebInstaller {
    private let fileManager: FileManager
    private let now: @Sendable () -> Date

    public init(fileManager: FileManager = .default, now: @escaping @Sendable () -> Date = Date.init) {
        self.fileManager = fileManager
        self.now = now
    }

    public func initProject(options: InitOptions) throws -> InitReport {
        let root = ProjectRootDetector.detect(startingAt: options.path, fileManager: fileManager)
        let overlays = StackDetector.detect(in: root, fileManager: fileManager)
        let scaffolding = Scaffolding.makeFiles(overlays: overlays)
        var actions: [String] = []
        var driftedPaths: [String] = []
        var backups: [String] = []
        var installedFiles: [InstalledFile] = []

        for file in scaffolding {
            let absoluteURL = root.appendingPathComponent(file.relativePath)
            if fileManager.fileExists(at: absoluteURL) {
                let existing = try readStringIfExists(at: absoluteURL)
                if existing == file.content {
                    actions.append("unchanged \(file.relativePath)")
                } else {
                    actions.append("preserved edited \(file.relativePath)")
                    driftedPaths.append(file.relativePath)
                }
            } else if options.dryRun {
                actions.append("would create \(file.relativePath)")
            } else {
                try write(file.content, to: absoluteURL)
                actions.append("created \(file.relativePath)")
            }

            if let data = try? Data(contentsOf: absoluteURL) {
                installedFiles.append(InstalledFile(path: file.relativePath, checksum: Checksum.sha256(data)))
            } else {
                installedFiles.append(InstalledFile(path: file.relativePath, checksum: Checksum.sha256(Data(file.content.utf8))))
            }
        }

        let generatedSections = try updateAdapters(
            root: root,
            overlays: overlays,
            dryRun: options.dryRun,
            actions: &actions,
            driftedPaths: &driftedPaths,
            backups: &backups
        )

        let lock = LockFile(
            version: SebVersion.current,
            installedAt: ISO8601DateFormatter().string(from: now()),
            selectedOverlays: overlays.map(\.rawValue),
            installedFiles: installedFiles.sorted { $0.path < $1.path },
            generatedSections: generatedSections.sorted { $0.path < $1.path }
        )

        let lockURL = root.appendingPathComponent(".engineering/seb.lock.json")
        if options.dryRun {
            actions.append("would write .engineering/seb.lock.json")
        } else {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let data = try encoder.encode(lock)
            try write(data, to: lockURL)
            actions.append("wrote .engineering/seb.lock.json")
        }

        return InitReport(
            root: root,
            dryRun: options.dryRun,
            overlays: overlays,
            actions: actions,
            driftedPaths: driftedPaths,
            backups: backups
        )
    }

    public func doctor(path: URL) -> DoctorReport {
        let root = ProjectRootDetector.detect(startingAt: path, fileManager: fileManager)
        let overlays = StackDetector.detect(in: root, fileManager: fileManager)
        let engineeringURL = root.appendingPathComponent(".engineering")
        let lockURL = root.appendingPathComponent(".engineering/seb.lock.json")
        let adapterStatuses = ["AGENTS.md", "CLAUDE.md"].map { fileName in
            let url = root.appendingPathComponent(fileName)
            guard let content = try? String(contentsOf: url, encoding: .utf8) else {
                return "\(fileName): missing"
            }
            let hasBegin = content.contains(MarkerMerge.begin)
            let hasEnd = content.contains(MarkerMerge.end)
            return "\(fileName): \(hasBegin && hasEnd ? "managed adapter present" : "managed adapter missing")"
        }

        return DoctorReport(
            root: root,
            overlays: overlays,
            hasEngineeringDirectory: fileManager.directoryExists(at: engineeringURL),
            hasLockFile: fileManager.fileExists(at: lockURL),
            adapterStatuses: adapterStatuses
        )
    }

    private func updateAdapters(
        root: URL,
        overlays: [StackOverlay],
        dryRun: Bool,
        actions: inout [String],
        driftedPaths: inout [String],
        backups: inout [String]
    ) throws -> [GeneratedSection] {
        var sections: [GeneratedSection] = []
        for adapter in RuntimeAdapter.allCases {
            let body = adapter.body(overlays: overlays)
            let managedBlock = MarkerMerge.managedBlock(body: body)
            let relativePath = adapter.fileName
            let url = root.appendingPathComponent(relativePath)
            let existing = try readStringIfExists(at: url)
            let merge = MarkerMerge.merge(existing: existing, managedBlock: managedBlock)

            if merge.driftDetected {
                driftedPaths.append(relativePath)
            }

            if existing == merge.content {
                actions.append("unchanged \(relativePath)")
            } else if dryRun {
                actions.append(fileManager.fileExists(at: url) ? "would update \(relativePath)" : "would create \(relativePath)")
            } else {
                let existedBeforeWrite = fileManager.fileExists(at: url)
                if existedBeforeWrite {
                    let backupRelativePath = try backup(fileURL: url, root: root)
                    backups.append(backupRelativePath)
                    actions.append("backed up \(relativePath)")
                }
                try write(merge.content, to: url)
                actions.append(existedBeforeWrite ? "updated \(relativePath)" : "created \(relativePath)")
            }

            sections.append(
                GeneratedSection(
                    path: relativePath,
                    marker: "runtime-adapter v1",
                    checksum: Checksum.sha256(Data(managedBlock.utf8))
                )
            )
        }
        return sections
    }

    private func backup(fileURL: URL, root: URL) throws -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let timestamp = formatter.string(from: now())
        let backupURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent("\(fileURL.lastPathComponent).seb-backup-\(timestamp)")
        try fileManager.copyItem(at: fileURL, to: backupURL)
        return backupURL.path(relativeTo: root)
    }

    private func readStringIfExists(at url: URL) throws -> String? {
        guard fileManager.fileExists(at: url) else {
            return nil
        }
        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw SebError.fileReadFailed(url.path)
        }
    }

    private func write(_ string: String, to url: URL) throws {
        try write(Data(string.utf8), to: url)
    }

    private func write(_ data: Data, to url: URL) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic])
    }
}

public struct SebCLI {
    private let installer: SebInstaller
    private let fileManager: FileManager

    public init(installer: SebInstaller = SebInstaller(), fileManager: FileManager = .default) {
        self.installer = installer
        self.fileManager = fileManager
    }

    @discardableResult
    public func run(arguments: [String]) -> Int {
        do {
            let output = try execute(arguments: arguments)
            if !output.isEmpty {
                print(output)
            }
            return 0
        } catch {
            fputs("seb: \(error)\n", stderr)
            fputs(Self.help + "\n", stderr)
            return 2
        }
    }

    public func execute(arguments: [String]) throws -> String {
        guard let command = arguments.first else {
            throw SebError.invalidArguments("Missing command.")
        }
        let tail = Array(arguments.dropFirst())

        switch command {
        case "init":
            let parsed = try parseInitArguments(tail)
            let report = try installer.initProject(options: parsed)
            return report.rendered
        case "doctor":
            let path = try parseSinglePath(tail)
            return installer.doctor(path: path).rendered
        case "version", "--version", "-v":
            return "seb \(SebVersion.current)"
        case "help", "--help", "-h":
            return Self.help
        default:
            throw SebError.unknownCommand(command)
        }
    }

    private func parseInitArguments(_ arguments: [String]) throws -> InitOptions {
        var dryRun = false
        var assumeYes = false
        var path: URL?

        for argument in arguments {
            switch argument {
            case "--dry-run":
                dryRun = true
            case "--yes", "-y":
                assumeYes = true
            default:
                if argument.hasPrefix("-") {
                    throw SebError.invalidArguments("Unknown option: \(argument)")
                }
                guard path == nil else {
                    throw SebError.invalidArguments("init accepts at most one path.")
                }
                path = URL(fileURLWithPath: argument, relativeTo: URL(fileURLWithPath: fileManager.currentDirectoryPath))
            }
        }

        return InitOptions(
            path: (path ?? URL(fileURLWithPath: fileManager.currentDirectoryPath)).standardizedFileURL,
            dryRun: dryRun,
            assumeYes: assumeYes
        )
    }

    private func parseSinglePath(_ arguments: [String]) throws -> URL {
        guard arguments.count <= 1 else {
            throw SebError.invalidArguments("doctor accepts at most one path.")
        }
        if let argument = arguments.first {
            if argument.hasPrefix("-") {
                throw SebError.invalidArguments("Unknown option: \(argument)")
            }
            return URL(fileURLWithPath: argument, relativeTo: URL(fileURLWithPath: fileManager.currentDirectoryPath)).standardizedFileURL
        }
        return URL(fileURLWithPath: fileManager.currentDirectoryPath)
    }

    private static let help = """
    Usage:
      seb init [path] [--dry-run] [--yes]
      seb doctor [path]
      seb version
    """
}

private enum RuntimeAdapter: CaseIterable {
    case codex
    case claude

    var fileName: String {
        switch self {
        case .codex:
            return "AGENTS.md"
        case .claude:
            return "CLAUDE.md"
        }
    }

    func body(overlays: [StackOverlay]) -> String {
        let overlayLines: String
        if overlays.isEmpty {
            overlayLines = "- No stack overlays were detected yet."
        } else {
            overlayLines = overlays
                .map { "- `.engineering/overlays/\($0.rawValue)/README.md`" }
                .joined(separator: "\n")
        }

        return """
        ## SEB Engineering Bundle

        This project uses `.engineering/` as the local source of truth for reusable engineering guidance.

        Start with:
        - `.engineering/README.md`
        - `.engineering/domains/backend/SKILL.md`
        - `.engineering/domains/frontend/SKILL.md`
        - `.engineering/domains/mobile/SKILL.md`
        - `.engineering/domains/qa/SKILL.md`
        - `.engineering/domains/productmanager/SKILL.md`

        Detected stack overlays:
        \(overlayLines)

        Keep edits project-local. Do not copy this guidance into global runtime configuration unless the project explicitly asks for that later.
        """
    }
}

private struct ScaffoldFile {
    let relativePath: String
    let content: String
}

private enum Scaffolding {
    static func makeFiles(overlays: [StackOverlay]) -> [ScaffoldFile] {
        var files: [ScaffoldFile] = [
            ScaffoldFile(relativePath: ".engineering/README.md", content: engineeringReadme(overlays: overlays)),
            ScaffoldFile(relativePath: ".engineering/config/codex.config.toml.example", content: codexConfigExample),
            ScaffoldFile(relativePath: ".engineering/config/claude.settings.local.json.example", content: claudeSettingsExample),
            ScaffoldFile(relativePath: ".engineering/templates/AGENTS.md.section.md", content: RuntimeAdapter.codex.body(overlays: overlays) + "\n"),
            ScaffoldFile(relativePath: ".engineering/templates/CLAUDE.md.section.md", content: RuntimeAdapter.claude.body(overlays: overlays) + "\n")
        ]

        files.append(contentsOf: Domain.allCases.flatMap { domain in
            [
                ScaffoldFile(relativePath: ".engineering/domains/\(domain.rawValue)/agent.md", content: domain.agent),
                ScaffoldFile(relativePath: ".engineering/domains/\(domain.rawValue)/SKILL.md", content: domain.skill)
            ]
        })

        files.append(contentsOf: overlays.map { overlay in
            ScaffoldFile(relativePath: ".engineering/overlays/\(overlay.rawValue)/README.md", content: overlay.readme)
        })

        return files.sorted { $0.relativePath < $1.relativePath }
    }

    private static func engineeringReadme(overlays: [StackOverlay]) -> String {
        let overlayList = overlays.isEmpty
            ? "- No stack overlays detected yet."
            : overlays.map { "- `\($0.rawValue)`" }.joined(separator: "\n")

        return """
        # Software Engineer Bundle

        `.engineering/` contains project-local guidance for reusable engineering work. The files are intentionally lightweight and editable.

        ## Domains

        - `backend`
        - `frontend`
        - `mobile`
        - `qa`
        - `productmanager`

        ## Detected Overlays

        \(overlayList)

        ## Runtime Adapters

        `AGENTS.md` and `CLAUDE.md` contain managed SEB marker blocks that point Codex and Claude back to this directory. Keep canonical guidance here.
        """
    }

    private static let codexConfigExample = """
    # Example only. `seb init` does not edit global Codex config.
    # Copy project-specific settings intentionally if a future workflow needs them.

    [project]
    guidance = ".engineering/README.md"
    """

    private static let claudeSettingsExample = """
    {
      "note": "Example only. seb init does not edit Claude global or local settings.",
      "projectGuidance": ".engineering/README.md"
    }
    """
}

private enum Domain: String, CaseIterable {
    case backend
    case frontend
    case mobile
    case qa
    case productmanager

    var title: String {
        switch self {
        case .backend: return "Backend"
        case .frontend: return "Frontend"
        case .mobile: return "Mobile"
        case .qa: return "QA"
        case .productmanager: return "Product Manager"
        }
    }

    var responsibilities: [String] {
        switch self {
        case .backend:
            return ["Own service boundaries, APIs, data models, background jobs, and operational reliability.", "Make behavior observable and keep migrations reversible where practical."]
        case .frontend:
            return ["Own browser UI, client state, accessibility, responsive behavior, and integration with backend contracts.", "Keep interaction flows efficient for the product's real users."]
        case .mobile:
            return ["Own native app architecture, platform conventions, offline behavior, permissions, and release readiness.", "Protect app startup, navigation, and device-specific edge cases."]
        case .qa:
            return ["Own verification strategy, regression risk, test data, acceptance criteria coverage, and release confidence.", "Separate local evidence from remote CI or production evidence."]
        case .productmanager:
            return ["Own problem framing, user outcomes, scope boundaries, prioritization, and acceptance criteria.", "Keep requirements concrete enough for engineering and QA to verify."]
        }
    }

    var expectedInputs: [String] {
        switch self {
        case .backend:
            return ["Product requirement or bug report", "Existing API and data contracts", "Operational constraints"]
        case .frontend:
            return ["User workflow", "Design constraints", "API contract and loading/error states"]
        case .mobile:
            return ["Target platforms and OS versions", "User workflow", "Backend and analytics contracts"]
        case .qa:
            return ["Acceptance criteria", "Changed files or feature scope", "Known risks and supported environments"]
        case .productmanager:
            return ["User or business problem", "Current product context", "Constraints, deadlines, and non-goals"]
        }
    }

    var expectedOutputs: [String] {
        switch self {
        case .backend:
            return ["Implementation notes", "API/data contract changes", "Verification evidence"]
        case .frontend:
            return ["UI behavior changes", "Accessibility and responsive checks", "Verification evidence"]
        case .mobile:
            return ["Platform-specific implementation notes", "Simulator/device verification", "Release risk notes"]
        case .qa:
            return ["Focused test plan", "Executed checks", "Residual risk summary"]
        case .productmanager:
            return ["Scoped requirements", "Acceptance criteria", "Open questions and tradeoffs"]
        }
    }

    var constraints: [String] {
        [
            "Keep guidance project-local unless explicitly asked to change global configuration.",
            "Prefer small, reviewable changes with clear evidence.",
            "Preserve user-authored content outside managed SEB marker blocks."
        ]
    }

    var checklist: [String] {
        [
            "Confirm scope and non-goals.",
            "Inspect existing project conventions before changing files.",
            "Record the checks that prove the work is complete."
        ]
    }

    var agent: String {
        """
        # \(title) Agent

        ## Responsibilities

        \(responsibilities.markdownBullets)

        ## Expected Inputs

        \(expectedInputs.markdownBullets)

        ## Expected Outputs

        \(expectedOutputs.markdownBullets)

        ## Constraints

        \(constraints.markdownBullets)

        ## Minimal Checklist

        \(checklist.markdownCheckboxes)
        """
    }

    var skill: String {
        """
        ---
        name: seb-\(rawValue)
        description: Project-local \(title.lowercased()) guidance installed by SEB.
        ---

        # \(title) Skill

        Use this guidance when work primarily touches the \(title.lowercased()) domain in this project.

        ## Responsibilities

        \(responsibilities.markdownBullets)

        ## Expected Inputs

        \(expectedInputs.markdownBullets)

        ## Expected Outputs

        \(expectedOutputs.markdownBullets)

        ## Constraints

        \(constraints.markdownBullets)

        ## Minimal Checklist

        \(checklist.markdownCheckboxes)
        """
    }
}

private extension StackOverlay {
    var readme: String {
        switch self {
        case .swiftIOS:
            return """
            # Swift/iOS Overlay

            ## Signals

            - `Package.swift`
            - `*.xcodeproj`
            - `*.xcworkspace`

            ## Guidance

            - Prefer Swift Package Manager conventions when present.
            - Keep platform-specific verification explicit, including simulator or device target.
            - Treat signing, provisioning, and App Store credentials as sensitive local state.
            """
        case .nodeTypescript:
            return """
            # Node/TypeScript Overlay

            ## Signals

            - `package.json`
            - `tsconfig.json`
            - npm, yarn, pnpm, or bun lockfiles

            ## Guidance

            - Use the package manager implied by the lockfile.
            - Keep generated artifacts and dependency directories out of commits unless already tracked.
            - Verify type checks, linting, and tests separately when the project defines them.
            """
        case .python:
            return """
            # Python Overlay

            ## Signals

            - `pyproject.toml`
            - `requirements.txt`
            - `uv.lock`

            ## Guidance

            - Use the environment and package manager implied by project files.
            - Keep virtual environments, caches, and local notebooks out of commits unless intentionally tracked.
            - Verify formatting, tests, and type checks according to existing project tooling.
            """
        case .go:
            return """
            # Go Overlay

            ## Signals

            - `go.mod`

            ## Guidance

            - Keep module boundaries aligned with existing packages.
            - Run focused `go test` commands first, then broaden when shared packages change.
            - Avoid changing generated files unless their source definitions changed.
            """
        }
    }
}

private struct LockFile: Codable {
    let version: String
    let installedAt: String
    let selectedOverlays: [String]
    let installedFiles: [InstalledFile]
    let generatedSections: [GeneratedSection]
}

private struct InstalledFile: Codable {
    let path: String
    let checksum: String
}

private struct GeneratedSection: Codable {
    let path: String
    let marker: String
    let checksum: String
}

private enum Checksum {
    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

private extension FileManager {
    func fileExists(at url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return fileExists(atPath: url.path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }

    func directoryExists(at url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    func childNames(in url: URL) -> [String] {
        (try? contentsOfDirectory(atPath: url.path)) ?? []
    }

    func createDirectory(at url: URL, withIntermediateDirectories: Bool) throws {
        try createDirectory(at: url, withIntermediateDirectories: withIntermediateDirectories, attributes: nil)
    }
}

private extension URL {
    func path(relativeTo root: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let ownPath = standardizedFileURL.path
        guard ownPath.hasPrefix(rootPath + "/") else {
            return ownPath
        }
        return String(ownPath.dropFirst(rootPath.count + 1))
    }
}

private extension Array where Element == String {
    var markdownBullets: String {
        map { "- \($0)" }.joined(separator: "\n")
    }

    var markdownCheckboxes: String {
        map { "- [ ] \($0)" }.joined(separator: "\n")
    }
}

private extension String {
    var trimmingTrailingWhitespaceAndNewlines: String {
        var copy = self
        while let last = copy.unicodeScalars.last, CharacterSet.whitespacesAndNewlines.contains(last) {
            copy.removeLast()
        }
        return copy
    }

    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
