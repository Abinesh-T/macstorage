import XCTest
@testable import MacStorageKit

/// Runs EngineService against small stand-in scripts, so the process handling
/// is tested without touching a real home directory.
final class EngineServiceTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func script(_ body: String) throws -> URL {
        let url = directory.appendingPathComponent("engine.sh")
        try body.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testScanDecodesWhatTheEnginePrints() async throws {
        let url = try script(#"""
        [ "$1" = "--json" ] || exit 9
        echo '{"version":"9.9.9","generated":"now","level":2,"disk":{"total":10,"free":4},"categories":[],"items":[]}'
        """#)
        let report = try await EngineService(script: url).scan()
        XCTAssertEqual(report.version, "9.9.9")
        XCTAssertEqual(report.disk.free, 4)
    }

    func testDeletePassesEachPathBehindOnlyWithApply() async throws {
        let log = directory.appendingPathComponent("args.txt")
        let url = try script("printf '%s\\n' \"$@\" > '\(log.path)'\n")
        _ = try await EngineService(script: url).delete(paths: ["/a b/c", "/d"])
        let arguments = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        XCTAssertEqual(arguments, ["--apply", "--only", "/a b/c", "--only", "/d"])
    }

    func testDeleteWithNoPathsNeverStartsTheEngine() async throws {
        let marker = directory.appendingPathComponent("ran")
        let url = try script("touch '\(marker.path)'\n")
        _ = try await EngineService(script: url).delete(paths: [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path),
                       "an empty --only list would become a full cleanup")
    }

    func testANonZeroExitBecomesAnErrorCarryingTheOutput() async throws {
        let url = try script("echo 'not in the manifest, refusing: /x'; exit 2\n")
        do {
            _ = try await EngineService(script: url).delete(paths: ["/x"])
            XCTFail("expected a failure")
        } catch let EngineError.failed(status, output) {
            XCTAssertEqual(status, 2)
            XCTAssertTrue(output.contains("refusing"))
        }
    }

    func testUnreadableScanOutputIsReported() async throws {
        let url = try script("echo 'not json'\n")
        do {
            _ = try await EngineService(script: url).scan()
            XCTFail("expected a failure")
        } catch EngineError.unreadableScan {
            // expected
        }
    }

    func testTheEngineSeesNoneOfTheAppsEnvironmentButNameAndLanguage() {
        let inherited = [
            "BASH_ENV": "/tmp/evil.sh",
            "MACSTORAGE_TMP_DIRS": "/Users/me/Documents",
            "MACSTORAGE_BIN": "/tmp/other-engine",
            "PATH": "/tmp/evil-bin:/usr/bin",
            "HOME": "/tmp/fake-home",
            "USER": "me",
            "LANG": "en_GB.UTF-8",
        ]
        let environment = EngineService.engineEnvironment(
            home: "/Users/me", temporaryDirectory: "/var/folders/x/T/", inherited: inherited)
        XCTAssertEqual(environment, [
            "HOME": "/Users/me",
            "PATH": EngineService.enginePath,
            "TMPDIR": "/var/folders/x/T/",
            "MACSTORAGE_CALLER": "app",
            "USER": "me",
            "LANG": "en_GB.UTF-8",
        ])
    }

    func testTheEngineRunsWithTheBuiltEnvironmentInTheHomeFolder() async throws {
        setenv("MACSTORAGE_TMP_DIRS", "/should-not-reach-the-engine", 1)
        defer { unsetenv("MACSTORAGE_TMP_DIRS") }
        let url = try script("printf '%s\\n' \"$PWD\" \"${MACSTORAGE_TMP_DIRS-unset}\" \"$MACSTORAGE_CALLER\"\n")
        let output = try await EngineService(script: url).delete(paths: ["/x"])
        let lines = output.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines, [EngineService.accountHome(), "unset", "app"])
    }

    func testAReleaseBuildIgnoresAnotherEngineInTheEnvironment() throws {
        let other = try script("exit 0\n")
        XCTAssertThrowsError(try EngineService.bundled(
            bundle: Bundle(for: Self.self),
            environment: ["MACSTORAGE_BIN": other.path],
            honourOverride: false
        )) { error in
            XCTAssertEqual(error as? EngineError, .engineNotFound)
        }
    }

    func testBundledEngineIsMissingOutsideAnAppBundle() {
        XCTAssertThrowsError(try EngineService.bundled(bundle: Bundle(for: Self.self), environment: [:])) { error in
            XCTAssertEqual(error as? EngineError, .engineNotFound)
        }
    }
}
