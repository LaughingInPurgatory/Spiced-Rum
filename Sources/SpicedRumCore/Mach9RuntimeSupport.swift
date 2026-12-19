import Foundation

public enum Mach9RuntimeSupport {
    public static let minimumMacOS = "26.4"

    public static func minimumMacOS(for releaseNotes: String?) -> String {
        guard let releaseNotes,
              let requirement = releaseNotes.components(separatedBy: .newlines).first(where: {
                  $0.localizedCaseInsensitiveContains("needs macOS")
              }),
              let range = requirement.range(of: "needs macOS", options: .caseInsensitive) else { return minimumMacOS }
        let token = requirement[range.upperBound...]
            .trimmingCharacters(in: .whitespaces)
            .split(whereSeparator: \.isWhitespace)
            .first
            .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".,;")) }
        let version = token?.split(separator: ".").compactMap { Int($0) } ?? []
        guard let major = version.first, major >= 14 else { return minimumMacOS }
        return version.count > 1 ? "\(major).\(version[1])" : "\(major).0"
    }

    public static func hostSupportsMach9(_ version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion,
                                         minimumMacOS requiredVersion: String = minimumMacOS) -> Bool {
        let required = requiredVersion.split(separator: ".").compactMap { Int($0) }
        guard let requiredMajor = required.first else { return false }
        let requiredMinor = required.count > 1 ? required[1] : 0
        return version.majorVersion > requiredMajor
            || (version.majorVersion == requiredMajor && version.minorVersion >= requiredMinor)
    }

    public static func requireSupportedHost(minimumMacOS requiredVersion: String = minimumMacOS) throws {
        guard hostSupportsMach9(minimumMacOS: requiredVersion) else {
            throw RumError.message("This Mach9 release requires macOS \(requiredVersion) or later. It has not been downloaded.")
        }
    }

    /// Mach9's Wine refreshes a changed wine.inf when the next session starts.
    /// A full wineboot -u is only required for prefixes that explicitly disabled
    /// that refresh, or when their update marker is missing or unreadable.
    public static func requiresFullWinebootUpdate(for prefix: URL) -> Bool {
        let marker = prefix.appendingPathComponent(".update-timestamp")
        guard let value = try? String(contentsOf: marker, encoding: .utf8) else { return true }
        return value.trimmingCharacters(in: .whitespacesAndNewlines).localizedCaseInsensitiveCompare("disable") == .orderedSame
    }

    public static func loaderBundle(in root: URL) -> URL {
        // Recent releases seal the whole runtime inside a root-level wine.app;
        // older releases place only the loader under lib/wine/aarch64-unix.
        let current = root.appendingPathComponent("wine.app", isDirectory: true)
        if FileManager.default.fileExists(atPath: current.path) { return current }
        return root.appendingPathComponent("lib/wine/aarch64-unix/wine.app", isDirectory: true)
    }

    /// Find the bundle root before looking for Wine. In the current layout bin,
    /// lib and share are links into wine.app; moving that inner tree alone would
    /// discard the signed loader and invalidate the runtime.
    public static func findRuntime(in folder: URL) throws -> URL {
        let fm = FileManager.default
        let children = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles])
        let directories = children.filter { child in
            guard child.pathExtension.lowercased() != "app",
                  let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false }
            return values.isDirectory == true && values.isSymbolicLink != true
        }
        for root in [folder] + directories {
            let wine = root.appendingPathComponent("bin/wine")
            let canonicalRoot = root.resolvingSymlinksInPath().standardizedFileURL.path + "/"
            guard fm.isExecutableFile(atPath: wine.path),
                  wine.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(canonicalRoot),
                  fm.fileExists(atPath: loaderBundle(in: root).path) else { continue }
            return root
        }
        throw RumError.message("The Mach9 archive is missing its signed Wine loader app or public Wine launcher. It was not installed.")
    }

    public static func runtimeRoot(containing wineExecutable: URL) -> URL {
        let bin = wineExecutable.deletingLastPathComponent()
        return bin.lastPathComponent == "bin" ? bin.deletingLastPathComponent() : bin
    }

    public static func vulkanManifest(in root: URL) -> URL? {
        let directory = root.appendingPathComponent("share/vulkan/icd.d", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey]) else { return nil }
        return files.first {
            $0.pathExtension.lowercased() == "json"
                && $0.lastPathComponent.localizedCaseInsensitiveContains("kosmic")
                && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
    }

    public static func validateRuntimeTree(at root: URL) async throws {
        try requireSupportedHost()
        let fm = FileManager.default
        let loader = loaderBundle(in: root)
        let info = loader.appendingPathComponent("Contents/Info.plist")
        let profile = loader.appendingPathComponent("Contents/embedded.provisionprofile")
        let canonicalRoot = root.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        guard fm.fileExists(atPath: info.path),
              loader.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(canonicalRoot),
              let data = try? Data(contentsOf: info),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let executableName = plist["CFBundleExecutable"] as? String, !executableName.isEmpty,
              executableName == (executableName as NSString).lastPathComponent,
              executableName != ".", executableName != "..",
              fm.isExecutableFile(atPath: loader.appendingPathComponent("Contents/MacOS/" + executableName).path),
              fm.isReadableFile(atPath: profile.path) else {
            throw RumError.message("The Mach9 archive is missing its signed Wine loader app or provisioning profile. Its FEX runtime cannot run without them.")
        }
        guard vulkanManifest(in: root) != nil else {
            throw RumError.message("The Mach9 runtime is missing its bundled KosmicKrisp Vulkan driver. It was not installed.")
        }
        let plugins = root.appendingPathComponent("lib/external/gstreamer-1.0", isDirectory: true)
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: plugins.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw RumError.message("The Mach9 runtime is missing its bundled GStreamer plugins. It was not installed.")
        }
        do {
            _ = try await ProcessRunner.capture(
                URL(fileURLWithPath: "/usr/bin/lipo"),
                ["-verify_arch", "arm64", loader.appendingPathComponent("Contents/MacOS/" + executableName).path],
                timeout: 30
            )
        } catch {
            throw RumError.message("Mach9's Wine loader is not a native ARM64 executable. The archive was not installed.\n\(error.localizedDescription)")
        }
        try await verifySignedLoader(in: root)
    }

    /// Checks the publisher's nested loader as-is. Never re-sign it: its
    /// provisioning profile and cross-architecture entitlements are required by FEX.
    public static func verifySignedLoader(in root: URL) async throws {
        let loader = loaderBundle(in: root)
        do {
            _ = try await ProcessRunner.capture(
                URL(fileURLWithPath: "/usr/bin/codesign"),
                ["--verify", "--deep", "--strict", "--verbose=2", loader.path],
                timeout: 300
            )
        } catch {
            throw RumError.message("Mach9's signed Wine loader did not pass macOS signature verification. Spiced-Rum leaves this loader untouched because its FEX permissions are required. Download a fresh Mach9 release and try again.\n\(error.localizedDescription)")
        }
    }

    public static func compatibilityDatabase(for shotglass: Shotglass) -> String? {
        var fields = ["exe=*"]
        if shotglass.mach9D3D9 == .wineD3D { fields.append("d3d9=wined3d") }
        if shotglass.mach9DXGI == .wineD3D { fields.append("dxgi=wined3d") }
        if shotglass.mach9OpenGL == .apple { fields.append("opengl=cgl") }
        return fields.count == 1 ? nil : fields.joined(separator: ";")
    }

    public static func gstreamerEnvironment(for entry: ShotglassEntry, root: URL) -> [String: String] {
        let pluginDirectory = root.appendingPathComponent("lib/external/gstreamer-1.0", isDirectory: true)
        let registry = entry.folder.appendingPathComponent("gstreamer-registry-mach9.bin").path
        var values = [
            "GST_PLUGIN_SYSTEM_PATH": pluginDirectory.path,
            "GST_PLUGIN_SYSTEM_PATH_1_0": pluginDirectory.path,
            "GST_PLUGIN_PATH": "",
            "GST_PLUGIN_PATH_1_0": "",
            "GST_REGISTRY": registry,
            "GST_REGISTRY_1_0": registry
        ]
        let scanners = [
            root.appendingPathComponent("lib/external/gstreamer-1.0/gst-plugin-scanner"),
            root.appendingPathComponent("libexec/gstreamer-1.0/gst-plugin-scanner")
        ]
        if let scanner = scanners.first(where: { FileManager.default.isExecutableFile(atPath: $0.path) }) {
            values["GST_PLUGIN_SCANNER"] = scanner.path
            values["GST_PLUGIN_SCANNER_1_0"] = scanner.path
        }
        return values
    }
}
