import Foundation
import Testing
@testable import SebCore

@Suite("Project root detection")
struct ProjectRootDetectionTests {
    @Test func prefersGitRootOverNestedManifest() throws {
        let fixture = try TemporaryProject()
        try fixture.createDirectory(".git")
        try fixture.createDirectory("Sources/App")
        try fixture.write("Sources/App/package.json", "{}")

        let root = ProjectRootDetector.detect(startingAt: fixture.url.appendingPathComponent("Sources/App"))

        #expect(root.standardizedFileURL == fixture.url.standardizedFileURL)
    }

    @Test func fallsBackToNearestManifest() throws {
        let fixture = try TemporaryProject()
        try fixture.createDirectory("app/src")
        try fixture.write("app/Package.swift", "// swift package")

        let root = ProjectRootDetector.detect(startingAt: fixture.url.appendingPathComponent("app/src"))

        #expect(root.standardizedFileURL == fixture.url.appendingPathComponent("app").standardizedFileURL)
    }
}

@Suite("Stack detection")
struct StackDetectionTests {
    @Test func detectsSwiftIOSSignals() throws {
        let fixture = try TemporaryProject()
        try fixture.write("Package.swift", "// swift package")

        #expect(StackDetector.detect(in: fixture.url) == [.swiftIOS])
    }

    @Test func detectsNodeTypescriptSignals() throws {
        let fixture = try TemporaryProject()
        try fixture.write("package.json", "{}")
        try fixture.write("tsconfig.json", "{}")

        #expect(StackDetector.detect(in: fixture.url) == [.nodeTypescript])
    }

    @Test func detectsPythonSignals() throws {
        let fixture = try TemporaryProject()
        try fixture.write("pyproject.toml", "[project]\nname = \"sample\"\n")

        #expect(StackDetector.detect(in: fixture.url) == [.python])
    }

    @Test func detectsGoSignals() throws {
        let fixture = try TemporaryProject()
        try fixture.write("go.mod", "module example.com/sample\n")

        #expect(StackDetector.detect(in: fixture.url) == [.go])
    }

    @Test func detectsMultipleStacksInStableOrder() throws {
        let fixture = try TemporaryProject()
        try fixture.write("Package.swift", "// swift package")
        try fixture.write("package.json", "{}")
        try fixture.write("go.mod", "module example.com/sample\n")

        #expect(StackDetector.detect(in: fixture.url) == [.go, .nodeTypescript, .swiftIOS])
    }
}

@Suite("Marker merge")
struct MarkerMergeTests {
    @Test func createsManagedBlockForEmptyFile() {
        let block = MarkerMerge.managedBlock(body: "Body")
        let result = MarkerMerge.merge(existing: nil, managedBlock: block)

        #expect(result.content == "\(block)\n")
        #expect(result.hadExistingMarker == false)
        #expect(result.driftDetected == false)
    }

    @Test func appendsManagedBlockToExistingUserContent() {
        let block = MarkerMerge.managedBlock(body: "Body")
        let result = MarkerMerge.merge(existing: "# Existing\n", managedBlock: block)

        #expect(result.content == "# Existing\n\n\(block)\n")
        #expect(result.hadExistingMarker == false)
        #expect(result.driftDetected == false)
    }

    @Test func replacesPreviouslyManagedBlockAndReportsDrift() {
        let previous = MarkerMerge.managedBlock(body: "Old")
        let next = MarkerMerge.managedBlock(body: "New")
        let result = MarkerMerge.merge(existing: "Before\n\n\(previous)\n\nAfter\n", managedBlock: next)

        #expect(result.content == "Before\n\n\(next)\n\nAfter\n")
        #expect(result.hadExistingMarker == true)
        #expect(result.driftDetected == true)
    }
}

@Suite("Installer")
struct InstallerTests {
    @Test func dryRunDoesNotWriteTrackedProjectFiles() throws {
        let fixture = try TemporaryProject()
        let installer = SebInstaller(now: { Date(timeIntervalSince1970: 0) })

        let report = try installer.initProject(options: InitOptions(path: fixture.url, dryRun: true, assumeYes: true))

        #expect(report.dryRun == true)
        #expect(FileManager.default.fileExists(atPath: fixture.path(".engineering")) == false)
        #expect(FileManager.default.fileExists(atPath: fixture.path("AGENTS.md")) == false)
        #expect(FileManager.default.fileExists(atPath: fixture.path("CLAUDE.md")) == false)
    }

    @Test func yesCreatesExpectedEngineeringAndAdapters() throws {
        let fixture = try TemporaryProject()
        try fixture.createDirectory(".git")
        try fixture.write("Package.swift", "// swift package")
        let installer = SebInstaller(now: { Date(timeIntervalSince1970: 0) })

        let report = try installer.initProject(options: InitOptions(path: fixture.url, dryRun: false, assumeYes: true))

        #expect(report.overlays == [.swiftIOS])
        #expect(FileManager.default.fileExists(atPath: fixture.path(".engineering/README.md")))
        #expect(FileManager.default.fileExists(atPath: fixture.path(".engineering/domains/backend/SKILL.md")))
        #expect(FileManager.default.fileExists(atPath: fixture.path(".engineering/overlays/swift-ios/README.md")))
        #expect(FileManager.default.fileExists(atPath: fixture.path("AGENTS.md")))
        #expect(FileManager.default.fileExists(atPath: fixture.path("CLAUDE.md")))
        #expect(FileManager.default.fileExists(atPath: fixture.path(".engineering/seb.lock.json")))
        #expect(try fixture.read("AGENTS.md").contains(MarkerMerge.begin))
        #expect(try fixture.read("CLAUDE.md").contains(".engineering/domains/mobile/SKILL.md"))
    }

    @Test func createsBackupBeforeModifyingExistingAdapter() throws {
        let fixture = try TemporaryProject()
        try fixture.write("AGENTS.md", "# User guidance\n")
        let installer = SebInstaller(now: { Date(timeIntervalSince1970: 0) })

        let report = try installer.initProject(options: InitOptions(path: fixture.url, assumeYes: true))

        #expect(report.backups.contains("AGENTS.md.seb-backup-19700101T000000Z"))
        #expect(FileManager.default.fileExists(atPath: fixture.path("AGENTS.md.seb-backup-19700101T000000Z")))
        #expect(try fixture.read("AGENTS.md").contains("# User guidance"))
    }

    @Test func writesLockFileAndSecondRunIsIdempotent() throws {
        let fixture = try TemporaryProject()
        try fixture.write("package.json", "{}")
        let installer = SebInstaller(now: { Date(timeIntervalSince1970: 0) })

        _ = try installer.initProject(options: InitOptions(path: fixture.url, assumeYes: true))
        let firstLock = try fixture.read(".engineering/seb.lock.json")
        let second = try installer.initProject(options: InitOptions(path: fixture.url, assumeYes: true))
        let secondLock = try fixture.read(".engineering/seb.lock.json")

        #expect(firstLock == secondLock)
        #expect(second.driftedPaths.isEmpty)
        #expect(second.backups.isEmpty)
        #expect(second.actions.contains("unchanged AGENTS.md"))
    }
}

private struct TemporaryProject {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("seb-tests")
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func path(_ relativePath: String) -> String {
        url.appendingPathComponent(relativePath).path
    }

    func createDirectory(_ relativePath: String) throws {
        try FileManager.default.createDirectory(
            at: url.appendingPathComponent(relativePath),
            withIntermediateDirectories: true
        )
    }

    func write(_ relativePath: String, _ content: String) throws {
        let fileURL = url.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try content.write(to: fileURL, atomically: true, encoding: .utf8)
    }

    func read(_ relativePath: String) throws -> String {
        try String(contentsOf: url.appendingPathComponent(relativePath), encoding: .utf8)
    }
}
