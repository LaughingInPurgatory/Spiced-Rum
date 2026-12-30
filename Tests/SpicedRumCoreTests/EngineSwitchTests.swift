import XCTest
@testable import SpicedRumCore

final class EngineSwitchTests: XCTestCase {
    func fixture() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SpicedRumSwitch-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    func engine(in root: URL, name: String, fails: Bool = false, failsStop: Bool = false) throws -> Runtime {
        let bin = root.appendingPathComponent(name + "/bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let wine = bin.appendingPathComponent("wine")
        let script = """
        #!/bin/sh
        if [ "$1" = "--version" ]; then echo wine-test; exit 0; fi
        if [ "$1" = "wineboot" ]; then
          printf '#arch=win64\n' > "$WINEPREFIX/system.reg"
          mkdir -p "$WINEPREFIX/drive_c/windows/system32"
          printf changed > "$WINEPREFIX/drive_c/windows/system32/engine-state"
          exit \(fails ? 42 : 0)
        fi
        exit 0
        """
        try script.write(to: wine, atomically: true, encoding: .utf8)
        let server = bin.appendingPathComponent("wineserver")
        let serverScript = failsStop ? "#!/bin/sh\nexit 1\n" : "#!/bin/sh\nif [ \"$1\" = \"-k\" ]; then exit 1; fi\nexit 0\n"
        try serverScript.write(to: server, atomically: true, encoding: .utf8)
        for file in [wine, server] { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path) }
        var runtime = Runtime(name: name, executable: wine, useRosetta: false, d3dMetal: false, version: "wine-test")
        runtime.nativeEngine = .metalSharp
        return runtime
    }

    func shotglass(in root: URL, runtime: Runtime) throws -> ShotglassEntry {
        var model = Shotglass(name: "Games", runtime: runtime, graphics: .wine); model.initialized = true
        let entry = try ShotglassFiles.create(model, parent: root)
        for path in ["drive_c/windows/system32", "drive_c/windows/syswow64", "drive_c/Program Files/Game", "drive_c/users/player/Saved Games", "drive_c/ProgramData/Game", "dosdevices"] {
            try FileManager.default.createDirectory(at: entry.prefix.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        try "#arch=win64\noriginal registry".write(to: entry.prefix.appendingPathComponent("system.reg"), atomically: true, encoding: .utf8)
        try "original environment".write(to: entry.prefix.appendingPathComponent("drive_c/windows/system32/engine-state"), atomically: true, encoding: .utf8)
        for path in ["drive_c/Program Files/Game/game.exe", "drive_c/users/player/Saved Games/save.dat", "drive_c/ProgramData/Game/data"] {
            try "installed app data".write(to: entry.prefix.appendingPathComponent(path), atomically: true, encoding: .utf8)
        }
        try FileManager.default.createSymbolicLink(atPath: entry.prefix.appendingPathComponent("dosdevices/c:").path, withDestinationPath: "../drive_c")
        return entry
    }

    func testSwitchRestoreAndDeleteBackUpEnvironmentOnly() async throws {
        let root = try fixture()
        let old = try engine(in: root, name: "old")
        let newer = try engine(in: root, name: "new")
        let entry = try shotglass(in: root, runtime: old)
        var switched = try await ShotglassEngines.change(entry, to: newer)
        XCTAssertEqual(try Shotglass.load(from: entry.folder).runtime.id, newer.id)
        let backup = try XCTUnwrap(ShotglassEngines.backups(for: entry).first)
        for path in ["drive_c/Program Files", "drive_c/users", "drive_c/ProgramData"] {
            XCTAssertFalse(FileManager.default.fileExists(atPath: backup.folder.appendingPathComponent("prefix/" + path).path))
        }
        let savedGame = entry.prefix.appendingPathComponent("drive_c/users/player/Saved Games/save.dat")
        try "new save after switching".write(to: savedGame, atomically: true, encoding: .utf8)
        switched.shotglass.programs.append(Program(name: "Game", path: "prefix/drive_c/Program Files/Game/game.exe"))
        try switched.shotglass.save(in: switched.folder)
        let restored = try await ShotglassEngines.restore(backup, to: switched)
        XCTAssertEqual(restored.shotglass.runtime.id, old.id)
        XCTAssertEqual(restored.shotglass.programs.count, 1)
        XCTAssertEqual(try String(contentsOf: savedGame), "new save after switching")
        XCTAssertEqual(try String(contentsOf: restored.prefix.appendingPathComponent("drive_c/windows/system32/engine-state")), "original environment")
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: restored.prefix.appendingPathComponent("dosdevices/c:").path), "../drive_c")
        XCTAssertEqual(try ShotglassEngines.backups(for: restored).count, 2)
        try ShotglassEngines.delete(backup, from: restored)
        XCTAssertFalse(FileManager.default.fileExists(atPath: backup.folder.path))
        XCTAssertEqual(try String(contentsOf: savedGame), "new save after switching")
        XCTAssertFalse(restored.engineChangePending)
    }

    func testFailedMigrationAutomaticallyRestoresWineWithoutTouchingApps() async throws {
        let root = try fixture()
        let old = try engine(in: root, name: "old")
        let broken = try engine(in: root, name: "broken", fails: true)
        let entry = try shotglass(in: root, runtime: old)
        do { _ = try await ShotglassEngines.change(entry, to: broken); XCTFail("Expected update failure") }
        catch { XCTAssertTrue(error.localizedDescription.contains("have been restored")) }
        XCTAssertEqual(try Shotglass.load(from: entry.folder).runtime.id, old.id)
        XCTAssertEqual(try String(contentsOf: entry.prefix.appendingPathComponent("drive_c/windows/system32/engine-state")), "original environment")
        XCTAssertEqual(try String(contentsOf: entry.prefix.appendingPathComponent("drive_c/Program Files/Game/game.exe")), "installed app data")
        XCTAssertFalse(entry.engineChangePending)
    }

    func testEngineCanBeChangedBeforeInitialization() async throws {
        let root = try fixture()
        let old = try engine(in: root, name: "old")
        let replacement = try engine(in: root, name: "replacement")
        let entry = try ShotglassFiles.create(Shotglass(name: "Not initialized", runtime: old, graphics: .wine), parent: root)
        let changed = try await ShotglassEngines.change(entry, to: replacement)
        XCTAssertEqual(try Shotglass.load(from: entry.folder).runtime.id, replacement.id)
        XCTAssertFalse(changed.shotglass.initialized)
        XCTAssertTrue(try ShotglassEngines.backups(for: changed).isEmpty)
    }




    func testD3DMetalCannotBeSelectedWhenEngineDoesNotSupportIt() async throws {
        let root = try fixture()
        let runtime = try engine(in: root, name: "wine-only")
        let entry = try ShotglassFiles.create(Shotglass(name: "Wine only", runtime: runtime, graphics: .wine), parent: root)
        do {
            _ = try await ShotglassGraphics.change(entry, to: .metal)
            XCTFail("Expected unsupported D3DMetal selection to fail")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("per-shotglass graphics"))
        }
        XCTAssertEqual(try Shotglass.load(from: entry.folder).graphics, .wine)
    }

    func testWinetricksListParsesCategoriesAndFiltersNonVerbLines() {
        let dependencies = Dependencies.parseListAll("""
        | ===== apps =====
        | heroic Helper Application [downloadable]
        | ===== dlls =====
        | vcrun2022 Visual C++ 2015-2022 [downloadable]
        | dxvk Vulkan-based D3D10/D3D11 implementation for Linux / Wine (latest)
        | dxvk1000 Vulkan-based D3D10/D3D11 implementation for Linux / Wine (1.0)
        | dxvk_async DXVK async for Linux / Wine
        | vkd3d Vulkan-based D3D12 implementation for Linux / Wine (latest)
        | linuxapp A Linux-only helper
        | invalid/verb This must be skipped
        | ===== settings =====
        | win10 Set Windows version to Windows 10
        """)
        XCTAssertEqual(dependencies.first(where: { $0.id == "heroic" })?.category, "apps")
        XCTAssertEqual(dependencies.first(where: { $0.id == "vcrun2022" })?.title, "Visual C++ 2015-2022 [downloadable]")
        XCTAssertEqual(dependencies.first(where: { $0.id == "win10" })?.category, "settings")
        XCTAssertFalse(dependencies.contains(where: { $0.id == "invalid/verb" }))
        XCTAssertFalse(dependencies.contains(where: { ["dxvk", "dxvk1000", "dxvk_async", "vkd3d", "linuxapp"].contains($0.id) }))
        XCTAssertTrue(dependencies.contains(where: { $0.id == "corefonts" }))
    }



    func testRecoveryBackupCannotBeDeletedUntilRestored() async throws {
        let root = try fixture()
        let old = try engine(in: root, name: "old")
        let broken = try engine(in: root, name: "broken", fails: true, failsStop: true)
        let entry = try shotglass(in: root, runtime: old)
        do { _ = try await ShotglassEngines.change(entry, to: broken); XCTFail("Expected recovery failure") } catch {}
        XCTAssertTrue(entry.engineChangePending)
        let backup = try XCTUnwrap(ShotglassEngines.backups(for: entry).first)
        XCTAssertThrowsError(try ShotglassEngines.delete(backup, from: entry))
        try "#!/bin/sh\nexit 0\n".write(to: broken.executable.deletingLastPathComponent().appendingPathComponent("wineserver"), atomically: false, encoding: .utf8)
        let restored = try await ShotglassEngines.restore(backup, to: entry)
        XCTAssertFalse(restored.engineChangePending)
        try ShotglassEngines.delete(backup, from: restored)
    }



}
