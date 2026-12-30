import Foundation

public enum Graphics: String, Codable, CaseIterable, Identifiable {
    case wine = "Wine default"
    case dxvk = "DXVK · MoltenVK"
    case metal = "D3DMetal · GPTK"
    case dxmt = "DXMT · Metal"
    public var id: String { rawValue }
}

public enum Direct3D9Backend: String, Codable, CaseIterable, Identifiable {
    case wine = "Wine default"
    case mtld3d = "mtld3d · Metal"
    public var id: String { rawValue }
}

public enum Direct3D12Backend: String, Codable, CaseIterable, Identifiable {
    case wine = "Wine default"
    case vkd3dProton = "VKD3D-Proton · Vulkan"
    public var id: String { rawValue }
}

public enum VulkanBackend: String, Codable, CaseIterable, Identifiable {
    case runtimeDefault = "Runtime default"
    case moltenVK = "MoltenVK"
    case legacyKosmicKrisp = "KosmicKrisp · Metal 4"
    public static let allCases: [VulkanBackend] = [.runtimeDefault, .moltenVK]
    public var id: String { rawValue }
}

public enum OpenGLBackend: String, Codable, CaseIterable, Identifiable {
    case wine = "Wine default"
    case zink = "Zink · Vulkan"
    public var id: String { rawValue }
}

public enum Mach9D3D9Backend: String, Codable, CaseIterable, Identifiable {
    case mtld3d = "mtld3d · Metal"
    case wineD3D = "WineD3D"
    public var id: String { rawValue }
    var compatDBValue: String { self == .mtld3d ? "mtld3d" : "wined3d" }
}

public enum Mach9DXGIBackend: String, Codable, CaseIterable, Identifiable {
    case dxmt = "DXMT · Metal"
    case wineD3D = "WineD3D"
    public var id: String { rawValue }
    var compatDBValue: String { self == .dxmt ? "dxmt" : "wined3d" }
}

public enum Mach9OpenGLBackend: String, Codable, CaseIterable, Identifiable {
    case zink = "Zink · KosmicKrisp Vulkan"
    case apple = "Apple OpenGL"
    public var id: String { rawValue }
    var compatDBValue: String { self == .zink ? "egl" : "cgl" }
}

public enum NativeEngine: String, Codable {
    case hadron, metalSharp
    public var title: String { self == .hadron ? "Hadron" : "MetalSharp" }
}

public enum MetalSharpLane: String, Codable, CaseIterable, Identifiable {
    case mullion = "Mullion · Metal"
    case vkd3d = "VKD3D-Proton / DXVK"
    case dxvk = "DXVK"
    case d3dmetal = "D3DMetal"
    case wine = "WineD3D"
    public var id: String { rawValue }
    public var argument: String {
        switch self {
        case .mullion: return "dxmt"
        case .vkd3d: return "vkd3d"
        case .dxvk: return "dxvk"
        case .d3dmetal: return "d3dmetal"
        case .wine: return "wine"
        }
    }
}

public struct Runtime: Codable, Identifiable, Hashable {
    public var id = UUID()
    public var name: String
    public var executable: URL
    public var useRosetta: Bool
    public var d3dMetal: Bool
    public var dxmt: Bool
    public var version: String
    public var dxvkPackage: URL?
    public var dxmtPackage: URL?
    public var managedRoot: URL?
    public var gptkVersion: String? = nil
    /// Marks the signed, native-ARM64 Mach9 runtime. Optional for old catalogs.
    public var mach9: Bool? = nil
    /// The release-specific macOS floor, which can be higher than Mach9's original 26.4 floor.
    public var mach9MinimumMacOS: String? = nil
    public var nativeEngine: NativeEngine? = nil
    public var isMach9: Bool { mach9 == true }
    public var usesNativeARM64: Bool { !useRosetta && (isMach9 || nativeEngine != nil) }
    public var defaultGraphics: Graphics { dxmt ? .dxmt : d3dMetal ? .metal : .wine }
    public init(name: String, executable: URL, useRosetta: Bool, d3dMetal: Bool, dxmt: Bool = false, version: String) {
        self.name = name; self.executable = executable; self.useRosetta = useRosetta
        self.d3dMetal = d3dMetal; self.dxmt = dxmt; self.version = version
    }
}

public enum RuntimeManagement {
    /// Returns an installed engine directory only when it is a real direct child
    /// of Spiced-Rum's managed Engines folder. Other paths are never deleted.
    public static func managedEngineDirectory(for runtime: Runtime, inside enginesDirectory: URL) -> URL? {
        guard let root = runtime.managedRoot?.standardizedFileURL,
              root.deletingLastPathComponent() == enginesDirectory.standardizedFileURL,
              root != enginesDirectory.standardizedFileURL,
              let engineValues = try? enginesDirectory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              engineValues.isDirectory == true, engineValues.isSymbolicLink != true,
              let rootValues = try? root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              rootValues.isDirectory == true, rootValues.isSymbolicLink != true else { return nil }

        let resolvedEngines = enginesDirectory.resolvingSymlinksInPath().standardizedFileURL
        let resolvedRoot = root.resolvingSymlinksInPath().standardizedFileURL
        guard resolvedRoot.deletingLastPathComponent() == resolvedEngines else { return nil }
        return root
    }
}

public struct Program: Codable, Identifiable, Hashable {
    public var id = UUID()
    public var name: String
    public var path: String
    public var launchArguments: [String]

    private enum CodingKeys: String, CodingKey { case id, name, path, launchArguments }

    public init(name: String, path: String, launchArguments: [String] = []) {
        self.name = name; self.path = path; self.launchArguments = launchArguments
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try values.decode(String.self, forKey: .name)
        path = try values.decode(String.self, forKey: .path)
        launchArguments = try values.decodeIfPresent([String].self, forKey: .launchArguments) ?? []
        // Migrate earlier Heroic GPU workarounds and software-renderer settings.
        if isHeroicLauncher {
            let hadPreviousWorkaround = launchArguments.contains { Self.previousHeroicUIWorkaroundFlags.contains($0.lowercased()) }
            let hadSoftwareRenderer = launchArguments.contains { Self.heroicUIWorkaroundFlags.contains($0.lowercased()) }
            if hadPreviousWorkaround || hadSoftwareRenderer {
                launchArguments.removeAll { Self.heroicUIWorkaroundFlags.contains($0.lowercased()) }
                launchArguments.append(contentsOf: Self.heroicUIWorkaroundArguments)
            }
        }
    }

    private static let heroicUIWorkaroundArguments = ["--use-gl=angle", "--use-angle=swiftshader", "--disable-gpu-rasterization"]
    private static let previousHeroicUIWorkaroundFlags: Set<String> = ["--disable-gpu", "--single-process", "--disable-d3d11", "--disable-direct-composition"]
    private static let heroicUIWorkaroundFlags: Set<String> = Set(heroicUIWorkaroundArguments + Array(previousHeroicUIWorkaroundFlags))

    public var isHeroicLauncher: Bool {
        let executableName = path.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
        return name.localizedCaseInsensitiveContains("heroic") || executableName.localizedCaseInsensitiveContains("heroic")
    }

    public var heroicUIWorkaroundEnabled: Bool {
        launchArguments.contains { $0.caseInsensitiveCompare("--use-angle=swiftshader") == .orderedSame }
    }

    public mutating func setHeroicUIWorkaround(_ enabled: Bool) {
        launchArguments.removeAll { Self.heroicUIWorkaroundFlags.contains($0.lowercased()) }
        if enabled { launchArguments.append(contentsOf: Self.heroicUIWorkaroundArguments) }
    }
}

public struct Shotglass: Codable, Identifiable {
    public var schemaVersion = 1
    public var id = UUID()
    public var name: String
    public var runtime: Runtime
    public var graphics: Graphics
    /// Optional fields preserve the existing graphics choice when decoding older shotglasses.
    public var direct3D9: Direct3D9Backend? = nil
    public var direct3D12: Direct3D12Backend? = nil
    public var vulkan: VulkanBackend? = nil
    public var openGL: OpenGLBackend? = nil
    /// Mach9's compatibility database choices are separate from generic Wine backends.
    public var hadronD3D9: Mach9D3D9Backend? = nil
    public var hadronD3D12: Bool? = nil
    public var metalSharpLane: MetalSharpLane? = nil
    public var metalSharpKosmicKrisp: Bool? = nil
    public var metalSharpZink: Bool? = nil
    public var mach9D3D9: Mach9D3D9Backend? = nil
    public var mach9DXGI: Mach9DXGIBackend? = nil
    public var mach9OpenGL: Mach9OpenGLBackend? = nil
    public var mtld3dPackage: URL? = nil
    public var vkd3dProtonPackage: URL? = nil
    public var dxgiPackage: URL? = nil
    public var zinkPackage: URL? = nil
    /// A per-shotglass DXVK choice. Nil keeps compatibility with catalogs that
    /// stored the selected package on the runtime.
    public var dxvkPackage: URL? = nil
    public var created = Date()
    public var initialized = false
    public var programs: [Program] = []
    public init(name: String, runtime: Runtime, graphics: Graphics, dxvkPackage: URL? = nil) {
        self.name = name; self.runtime = runtime; self.graphics = graphics; self.dxvkPackage = dxvkPackage
    }
    public func save(in folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: folder.appendingPathComponent("shotglass.json"), options: .atomic)
    }
    public static func load(from folder: URL) throws -> Self {
        let metadata = folder.appendingPathComponent("shotglass.json")
        // Read metadata and backups saved before the terminology change.
        let source = FileManager.default.fileExists(atPath: metadata.path) ? metadata : folder.appendingPathComponent("bottle.json")
        let shotglass = try JSONDecoder().decode(Self.self, from: Data(contentsOf: source))
        guard shotglass.schemaVersion == 1 else { throw RumError.message("This shotglass was created by a newer version of Spiced-Rum.") }
        return shotglass
    }
}

public struct ShotglassEntry: Identifiable {
    public var shotglass: Shotglass
    public var folder: URL
    public var id: UUID { shotglass.id }
    public init(shotglass: Shotglass, folder: URL) { self.shotglass = shotglass; self.folder = folder }
    public var prefix: URL { folder.appendingPathComponent("prefix", isDirectory: true) }
    public var log: URL { folder.appendingPathComponent("session.log") }
    public var dxvkPackage: URL? { shotglass.dxvkPackage ?? shotglass.runtime.dxvkPackage }
    public var mtld3dPackage: URL? { shotglass.mtld3dPackage }
    public var vkd3dProtonPackage: URL? { shotglass.vkd3dProtonPackage }
    public var dxgiPackage: URL? { shotglass.dxgiPackage }
    public var zinkPackage: URL? { shotglass.zinkPackage }
    public var engineChangePending: Bool { FileManager.default.fileExists(atPath: folder.appendingPathComponent("engine-change.json").path) }
}

public struct Catalog: Codable {
    public var shotglassFolders: [URL] = []
    public var runtimes: [Runtime] = []
    public var defaultLocation: URL
    public init(defaultLocation: URL) { self.defaultLocation = defaultLocation }

    private enum CodingKeys: String, CodingKey {
        case shotglassFolders, runtimes, defaultLocation
    }
    private enum LegacyKeys: String, CodingKey {
        case folders = "bottleFolders"
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if values.contains(.shotglassFolders) {
            shotglassFolders = try values.decode([URL].self, forKey: .shotglassFolders)
        } else {
            shotglassFolders = try decoder.container(keyedBy: LegacyKeys.self).decode([URL].self, forKey: .folders)
        }
        runtimes = try values.decode([Runtime].self, forKey: .runtimes)
        defaultLocation = try values.decode(URL.self, forKey: .defaultLocation)
    }
}

public enum RumError: LocalizedError {
    case message(String)
    public var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
}

public enum ShotglassFiles {
    public static func create(_ shotglass: Shotglass, parent: URL) throws -> ShotglassEntry {
        guard !shotglass.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RumError.message("Give your shotglass a name.")
        }
        // Folder identity never comes from a user-supplied name.
        let folder = parent.appendingPathComponent(shotglass.id.uuidString + ".spicedrum", isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        do { try shotglass.save(in: folder) }
        catch { try? FileManager.default.removeItem(at: folder); throw error }
        return ShotglassEntry(shotglass: shotglass, folder: folder)
    }

    public static func validateForRemoval(_ entry: ShotglassEntry) throws {
        let folder = entry.folder.standardizedFileURL
        let values = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else {
            throw RumError.message("This shotglass folder is missing or is a symbolic link. Spiced-Rum left it untouched.")
        }
        let onDisk = try Shotglass.load(from: folder)
        guard onDisk.id == entry.id else {
            throw RumError.message("The shotglass metadata no longer matches this library entry. Refresh the library before removing it.")
        }
    }

    public static func rename(_ entry: ShotglassEntry, to name: String) throws -> ShotglassEntry {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw RumError.message("Give your shotglass a name.") }
        try validateForRemoval(entry)
        var renamed = entry
        renamed.shotglass.name = name
        try renamed.shotglass.save(in: renamed.folder)
        return renamed
    }

    public static func duplicate(_ entry: ShotglassEntry, name: String) throws -> ShotglassEntry {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw RumError.message("Give your shotglass a name.") }
        try validateForRemoval(entry)
        guard !entry.engineChangePending else {
            throw RumError.message("Restore the unfinished engine change before duplicating this shotglass.")
        }

        let identifier = UUID()
        let parent = entry.folder.deletingLastPathComponent()
        let folder = parent.appendingPathComponent(identifier.uuidString + ".spicedrum", isDirectory: true)
        let staging = parent.appendingPathComponent(".\(identifier.uuidString).duplicating", isDirectory: true)
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
        do {
            let excludedItems: Set<String> = ["engine-backups", "engine-change.json", "session.log"]
            for item in try fileManager.contentsOfDirectory(at: entry.folder, includingPropertiesForKeys: nil) {
                guard !excludedItems.contains(item.lastPathComponent) else { continue }
                try fileManager.copyItem(at: item, to: staging.appendingPathComponent(item.lastPathComponent))
            }

            var duplicate = entry.shotglass
            duplicate.id = identifier
            duplicate.name = name
            duplicate.created = Date()
            for index in duplicate.programs.indices { duplicate.programs[index].id = UUID() }
            try duplicate.save(in: staging)
            try fileManager.moveItem(at: staging, to: folder)
            return ShotglassEntry(shotglass: duplicate, folder: folder)
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
    }

    public static func programPath(_ executable: URL, in entry: ShotglassEntry) -> String {
        let root = entry.folder.standardizedFileURL.path + "/"
        let path = executable.standardizedFileURL.path
        return path.hasPrefix(root) ? String(path.dropFirst(root.count)) : path
    }

    public static func programURL(_ program: Program, in entry: ShotglassEntry) throws -> URL {
        if program.path.hasPrefix("/") { return URL(fileURLWithPath: program.path) }
        let url = entry.folder.appendingPathComponent(program.path).standardizedFileURL
        guard url.path.hasPrefix(entry.folder.standardizedFileURL.path + "/") else {
            throw RumError.message("The shortcut path escapes its shotglass folder.")
        }
        return url
    }
}
