import Foundation
import CryptoKit

public struct EngineAsset: Decodable, Identifiable, Hashable {
    public let id: Int
    public let name: String
    public let size: Int64
    public var digest: String?
    public let browser_download_url: URL
    public var created_at: String? = nil
    public var releaseTag: String? = nil
    public var releaseName: String? = nil
    public var releaseNotes: String? = nil
    public var releaseRepository: String? = nil
    public var verifiedDownload: Bool { digest?.hasPrefix("sha256:") == true }
    public var requiresSikarugirLauncher: Bool { name.contains("WineSikarugir11.") }

    public func displayName(in feed: EngineFeed) -> String {
        switch feed {
        case .whisky: return releaseName ?? releaseTag ?? name
        case .barrelWine: return releaseTag?.replacingOccurrences(of: "wine-cx-", with: "CrossOver ") ?? name
        case .hadron: return "Hadron " + (releaseTag ?? name)
        case .metalSharp: return "MetalSharp " + (releaseTag ?? name)
        case .mach9: return "Mach9 " + (releaseTag ?? releaseName ?? name)
        case .heroicGPTK: return releaseName ?? releaseTag ?? name
        case .wineCrossover: return "Wine-Crossover " + (releaseTag ?? releaseName ?? name)
        default: return name
        }
    }

    public func installedName(in feed: EngineFeed) -> String {
        if feed == .barrelWine {
            return "Barrel Wine · " + (releaseTag?.replacingOccurrences(of: "wine-cx-", with: "CrossOver ") ?? name)
        }
        if feed == .hadron { return "Hadron · " + (releaseTag ?? name) }
        if feed == .metalSharp { return "MetalSharp · " + (releaseTag ?? name) }
        if feed == .mach9 { return "Mach9 · " + (releaseTag ?? name.replacingOccurrences(of: "wine-", with: "").replacingOccurrences(of: "-macos-arm64.tar.xz", with: "")) }
        if feed == .heroicGPTK { return "GPTK · Heroic " + (releaseTag ?? name) }
        if feed == .wineCrossover { return "Wine-Crossover · Heroic " + (releaseTag ?? name) }
        guard feed == .whisky else {
            return name.replacingOccurrences(of: ".tar.xz", with: "").replacingOccurrences(of: ".tar.gz", with: "")
        }
        return "Whisky community runtime \(releaseTag ?? name)"
    }

    public var reportsSteamLoginIssue: Bool {
        let notes = releaseNotes?.lowercased() ?? ""
        return notes.contains("steam's login stalls") || notes.contains("steam login stalls")
    }

    public var requiresAppleGPTKPayload: Bool {
        releaseName?.localizedCaseInsensitiveContains("GPTK") == true
    }
}

struct EngineRelease: Decodable {
    let tag_name: String
    let name: String?
    let body: String?
    let assets: [EngineAsset]
}

public struct EngineReleasePage {
    public let assets: [EngineAsset]
    public let nextPage: Int?
}

public struct DXVKPackage: Identifiable, Hashable {
    public let title: String
    public let folder: URL
    public let installationFolder: URL
    public let releaseTag: String?
    public let releaseRepository: String?
    public var id: String { folder.path }
}

public struct DXMTPackage: Identifiable, Hashable {
    public let title: String
    public let folder: URL
    public let releaseTag: String?
    public var id: String { folder.path }
}

public enum GraphicsRuntimeSource: String, CaseIterable, Identifiable {
    case mtld3d
    case vkd3dProton
    case dxgi
    case zink

    // VKD3D-Proton and its DXGI bridge remain identifiable only so old
    // shotglass metadata can be cleaned up. They are no longer offered in UI.
    public static let allCases: [GraphicsRuntimeSource] = [.mtld3d, .zink]

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .mtld3d: return "mtld3d · Direct3D 9"
        case .vkd3dProton: return "VKD3D-Proton · Direct3D 12"
        case .dxgi: return "DXVK · DXGI bridge for Direct3D 12"
        case .zink: return "Mesa Zink · OpenGL"
        }
    }
    public var repository: String {
        switch self {
        case .mtld3d: return "athei/mtld3d"
        case .vkd3dProton: return "HansKristian-Work/vkd3d-proton"
        case .dxgi: return "doitsujin/dxvk"
        case .zink: return "pal1000/mesa-dist-win"
        }
    }
    public var description: String {
        switch self {
        case .mtld3d: return "A native Metal renderer for Direct3D 9. It needs Wine libraries installed into the engine and an override in this shotglass."
        case .vkd3dProton: return "Direct3D 12 over Vulkan. It needs a Wine Vulkan bridge and a Vulkan driver supported by this engine."
        case .dxgi: return "The matching DXGI DLL required by VKD3D-Proton. It is installed only into shotglasses that select the Direct3D 12 backend."
        case .zink: return "OpenGL over Vulkan. This Mesa Windows package is experimental with Wine and needs a working Vulkan driver."
        }
    }
}

public struct GraphicsRuntimePackage: Identifiable, Hashable {
    public let source: GraphicsRuntimeSource
    public let title: String
    public let folder: URL
    public let releaseTag: String?
    public var id: String { folder.path }
}

public enum DXVKSource: String, CaseIterable, Identifiable {
    case gcenx
    case sarek

    public var id: String { rawValue }
    public var title: String { self == .gcenx ? "Gcenx DXVK-macOS" : "DXVK-Sarek" }
    public var repository: String { self == .gcenx ? "Gcenx/DXVK-macOS" : "pythonlover02/dxvk-sarek" }
    public var releasesURL: URL { URL(string: "https://github.com/\(repository)/releases")! }
    public var guidance: String {
        switch self {
        case .gcenx: return "Built for macOS and MoltenVK."
        case .sarek: return "A MoltenVK-capable DXVK fork for Wine. It is experimental on macOS and requires Wine Vulkan output through MoltenVK."
        }
    }
}

private struct DXVKPackageReceipt: Codable {
    let asset: EngineAsset
    let sha256: String
    let publisherChecksumVerified: Bool
}

private struct DXMTPackageReceipt: Codable {
    let asset: EngineAsset
    let sha256: String
    let publisherChecksumVerified: Bool
}

public enum EngineFeed: String, CaseIterable, Identifiable {
    // Legacy cases remain for reading older code paths. Only native engines
    // are offered or accepted for new installations.
    public static let allCases: [EngineFeed] = [.mach9, .hadron, .metalSharp]
    public var isSupported: Bool { Self.allCases.contains(self) }
    case wineHQ = "Wine Staging / Stable / Devel"
    case heroicGPTK = "GPTK · Heroic macOS builds"
    case wineCrossover = "Wine-Crossover · Heroic mirror"
    case sikarugir = "Sikarugir engines"
    case whisky = "Whisky community Wine Libraries"
    case barrelWine = "Barrel Wine · CrossOver"
    case mach9 = "Mach9 · native ARM64 + FEX"
    case hadron = "Hadron · native ARM64 + FEX"
    case metalSharp = "MetalSharp · native ARM64 + FEX"
    public var nativeEngine: NativeEngine? {
        switch self {
        case .hadron: return .hadron
        case .metalSharp: return .metalSharp
        default: return nil
        }
    }
    public var id: String { rawValue }
    public var repository: String {
        switch self {
        case .wineHQ: return "Gcenx/macOS_Wine_builds"
        case .heroicGPTK: return "Gcenx/game-porting-toolkit"
        case .wineCrossover: return "Heroic-Games-Launcher/wine-crossover"
        case .sikarugir: return "Sikarugir-App/Engines"
        case .whisky: return "frankea/Whisky"
        case .barrelWine: return "MrTuNNe/Barrel"
        case .mach9: return "athei/mach9"
        case .hadron: return "Broyojo/hadron"
        case .metalSharp: return "metalsharp/MetalSharp-Wine"
        }
    }
}

public enum EngineInstaller {
    public static func releases(_ feed: EngineFeed, page: Int = 1) async throws -> EngineReleasePage {
        guard feed.isSupported else { throw RumError.message("This engine requires Rosetta and is no longer supported.") }
        guard page > 0 else { throw RumError.message("Invalid engine history page.") }
        let url = URL(string: "https://api.github.com/repos/\(feed.repository)/releases?per_page=12&page=\(page)")!
        var request = URLRequest(url: url); request.setValue("Spiced-Rum/0.1", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw RumError.message("Cannot load engine releases. GitHub may be unavailable or rate limiting requests. Try again later.") }
        let releases = try JSONDecoder().decode([EngineRelease].self, from: data)
        return releasePage(releaseAssets(from: releases, feed: feed), feed: feed, page: page, link: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Link"))
    }

    public static func graphicsRuntimeReleases(_ source: GraphicsRuntimeSource, page: Int = 1) async throws -> EngineReleasePage {
        guard page > 0 else { throw RumError.message("Invalid graphics runtime history page.") }
        let url = URL(string: "https://api.github.com/repos/\(source.repository)/releases?per_page=12&page=\(page)")!
        var request = URLRequest(url: url)
        request.setValue("Spiced-Rum/0.1", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw RumError.message("Cannot load \(source.title) releases from GitHub. Check the connection and try again.")
        }
        let releases = try JSONDecoder().decode([EngineRelease].self, from: data)
        let assets = releases.flatMap { release in
            release.assets.map { original -> EngineAsset in
                var asset = original
                asset.releaseTag = release.tag_name
                asset.releaseName = release.name
                asset.releaseNotes = release.body
                asset.releaseRepository = source.repository
                return asset
            }
        }.filter { isGraphicsRuntimeAsset($0, source: source) }
        var seen = Set<Int>()
        let available = assets.filter { seen.insert($0.id).inserted }.sorted {
            if $0.created_at != $1.created_at { return ($0.created_at ?? "") > ($1.created_at ?? "") }
            return $0.name.compare($1.name, options: .numeric) == .orderedDescending
        }
        return EngineReleasePage(assets: available, nextPage: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Link")?.contains("rel=\"next\"") == true ? page + 1 : nil)
    }

    public static func isGraphicsRuntimeAsset(_ asset: EngineAsset, source: GraphicsRuntimeSource) -> Bool {
        guard asset.browser_download_url.scheme == "https",
              asset.browser_download_url.host?.lowercased() == "github.com",
              asset.browser_download_url.path.lowercased().hasPrefix("/\(source.repository.lowercased())/releases/download/"),
              asset.size > 0, asset.size < 2_000_000_000 else { return false }
        let name = asset.name.lowercased()
        switch source {
        case .mtld3d:
            return name.range(of: #"^mtld3d(?:-[a-z0-9._-]+)?\.tar\.(?:xz|gz)$"#, options: .regularExpression) != nil
        case .vkd3dProton:
            return name.range(of: #"^vkd3d-proton-[a-z0-9._-]+\.tar\.(?:zst|xz|gz)$"#, options: .regularExpression) != nil
        case .dxgi:
            guard asset.browser_download_url.path.lowercased().hasPrefix("/doitsujin/dxvk/releases/download/"),
                  name.range(of: #"^dxvk-[0-9]+(?:\.[0-9]+)*\.tar\.gz$"#, options: .regularExpression) != nil else { return false }
            let version = name.dropFirst(5).replacingOccurrences(of: ".tar.gz", with: "")
            let numbers = version.split(separator: ".").compactMap { Int($0) }
            guard let major = numbers.first else { return false }
            return major > 2 || (major == 2 && (numbers.dropFirst().first ?? 0) >= 1)
        case .zink:
            return name.range(of: #"^mesa3d-[0-9.]+-release-msvc\.7z$"#, options: .regularExpression) != nil
        }
    }

    public static func installedGraphicsRuntimePackages(_ source: GraphicsRuntimeSource, in directory: URL) -> [GraphicsRuntimePackage] {
        guard let folders = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return [] }
        return folders.compactMap { installationFolder in
            guard !installationFolder.lastPathComponent.hasPrefix("."),
                  let values = try? installationFolder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true,
                  let folder = [installationFolder.appendingPathComponent("package", isDirectory: true), installationFolder]
                    .first(where: { isGraphicsPackage($0, source: source) }) else { return nil }
            let receiptURL = installationFolder.appendingPathComponent("download-receipt.json")
            let receipt = (try? Data(contentsOf: receiptURL)).flatMap { try? JSONDecoder().decode(DXVKPackageReceipt.self, from: $0) }
            return GraphicsRuntimePackage(source: source, title: receipt?.asset.releaseTag ?? installationFolder.lastPathComponent, folder: folder,
                                          releaseTag: receipt?.asset.releaseTag)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedDescending }
    }

    public static func isGraphicsPackage(_ folder: URL, source: GraphicsRuntimeSource) -> Bool {
        let fm = FileManager.default
        switch source {
        case .mtld3d:
            let i386 = folder.appendingPathComponent("native/i386-windows/d3d9.dll")
            let x64 = folder.appendingPathComponent("native/x86_64-windows/d3d9.dll")
            let arm64 = folder.appendingPathComponent("native/aarch64-windows/d3d9.dll")
            let hasX64 = fm.isReadableFile(atPath: x64.path)
                && isWindowsPE(x64, machine: 0x8664)
                && fm.isReadableFile(atPath: folder.appendingPathComponent("wine/x86_64-windows/mtld3d.dll").path)
                && fm.isReadableFile(atPath: folder.appendingPathComponent("wine/x86_64-unix/mtld3d.so").path)
            let hasArm64 = fm.isReadableFile(atPath: arm64.path)
                && fm.isReadableFile(atPath: folder.appendingPathComponent("wine/aarch64-windows/mtld3d.dll").path)
                && fm.isReadableFile(atPath: folder.appendingPathComponent("wine/aarch64-unix/mtld3d.so").path)
            return fm.isReadableFile(atPath: i386.path)
                && isWindowsPE(i386, machine: 0x014c)
                && fm.isReadableFile(atPath: folder.appendingPathComponent("wine/i386-windows/mtld3d.dll").path)
                && (hasX64 || hasArm64)
        case .vkd3dProton:
            return vkd3dProtonDLL(folder, named: "d3d12.dll") != nil && vkd3dProtonDLL(folder, named: "d3d12core.dll") != nil
        case .dxgi:
            return dxgiDLL(folder) != nil
        case .zink:
            return zinkOpenGLDLL(folder, architecture: "x64") != nil && zinkOpenGLDLL(folder, architecture: "x86") != nil
        }
    }

    public static func installGraphicsRuntimePackage(_ asset: EngineAsset, source: GraphicsRuntimeSource, in directory: URL,
                                                      allowUnverified: Bool = false,
                                                      update: @escaping @Sendable (String, Double?) -> Void) async throws -> URL {
        guard asset.verifiedDownload || allowUnverified else {
            throw RumError.message("This graphics release has no publisher SHA-256 checksum. Review its release page before installing it.")
        }
        guard isGraphicsRuntimeAsset(asset, source: source) else {
            throw RumError.message("This release is not a supported \(source.title) package.")
        }
        if let tag = asset.releaseTag,
           let installed = installedGraphicsRuntimePackages(source, in: directory).first(where: { $0.releaseTag == tag }) {
            return installed.folder
        }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let staging = directory.appendingPathComponent(".install-\(source.rawValue)-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: staging) }
        update("Downloading \(source.title)…", nil)
        var request = URLRequest(url: asset.browser_download_url); request.timeoutInterval = 1800
        let (download, response) = try await URLSession.shared.download(for: request)
        defer { try? FileManager.default.removeItem(at: download) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw RumError.message("The graphics runtime download failed. Please retry.") }
        let archive = staging.appendingPathComponent(asset.name)
        try FileManager.default.copyItem(at: download, to: archive)
        guard (try FileManager.default.attributesOfItem(atPath: archive.path)[.size] as? NSNumber)?.int64Value == asset.size else {
            throw RumError.message("The graphics runtime download is incomplete. Please retry.")
        }
        if asset.verifiedDownload, let digest = asset.digest { update("Verifying publisher SHA-256…", nil); try verify(archive, digest: digest) }
        let archiveDigest = try checksum(archive)
        let content = staging.appendingPathComponent("content", isDirectory: true)
        update("Unpacking \(source.title)…", nil)
        if archive.pathExtension.lowercased() == "7z" || archive.pathExtension.lowercased() == "zst" {
            let sevenZip = try await Dependencies.ensureSevenZip(log: directory.appendingPathComponent("graphics-install.log"))
            let listing = try await ProcessRunner.capture(sevenZip, ["l", "-slt", archive.path])
            let memberPaths = try archiveMemberPathsFrom7ZipListing(listing)
            if memberPaths.isEmpty {
                // A .zst file is a compressed stream rather than a container, so 7-Zip
                // lists its size but no member path. Its validated VKD3D-Proton asset
                // name determines the extracted .tar name; validate that tar's members
                // with `unpack` below before extracting them.
                guard source == .vkd3dProton, archive.pathExtension.lowercased() == "zst" else {
                    throw RumError.message("Spiced-Rum could not read any archive member paths. The archive was not extracted.")
                }
            } else {
                try validateArchivePaths(memberPaths.joined(separator: "\n"))
            }
            try FileManager.default.createDirectory(at: content, withIntermediateDirectories: true)
            _ = try await ProcessRunner.capture(sevenZip, ["x", "-y", "-o\(content.path)", archive.path])
        } else {
            try await unpack(archive, into: content)
        }
        if source == .vkd3dProton, findGraphicsPackage(in: content, source: source) == nil,
           let enumerator = FileManager.default.enumerator(at: content, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles]) {
            let tarArchives = enumerator.compactMap { $0 as? URL }.filter {
                guard $0.pathExtension.lowercased() == "tar",
                      let values = try? $0.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
                return values.isRegularFile == true && values.isSymbolicLink != true
            }
            for tar in tarArchives {
                try await unpack(tar, into: content.appendingPathComponent("expanded-" + UUID().uuidString, isDirectory: true))
            }
        }
        guard let package = findGraphicsPackage(in: content, source: source) else {
            throw RumError.message("The downloaded archive does not contain the expected macOS/Wine-compatible \(source.title) files. No runtime files were changed.")
        }
        let safeTag = String((asset.releaseTag ?? asset.name).map { $0.isLetter || $0.isNumber || "._-".contains($0) ? $0 : "-" })
        let destination = directory.appendingPathComponent("\(source.rawValue)-\(safeTag)", isDirectory: true)
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw RumError.message("A folder for this release already exists but could not be validated. Inspect it before removing it, then retry.")
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        do {
            let installedPackage = destination.appendingPathComponent("package", isDirectory: true)
            try FileManager.default.moveItem(at: package, to: installedPackage)
            let receipt = try JSONEncoder().encode(DXVKPackageReceipt(asset: asset, sha256: archiveDigest, publisherChecksumVerified: asset.verifiedDownload))
            try receipt.write(to: destination.appendingPathComponent("download-receipt.json"), options: .atomic)
            update("\(source.title) installed", 1)
            return installedPackage
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    private static func findGraphicsPackage(in root: URL, source: GraphicsRuntimeSource) -> URL? {
        if isGraphicsPackage(root, source: source) { return root }
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles]) else { return nil }
        for case let folder as URL in enumerator {
            guard let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true,
                  isGraphicsPackage(folder, source: source) else { continue }
            return folder
        }
        return nil
    }

    private static func findWindowsPEFile(named name: String, under root: URL, architectureDirectories: [String], machine: UInt16) -> URL? {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles]) else { return nil }
        for case let url as URL in enumerator where url.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  architectureDirectories.contains(where: { url.path.lowercased().contains("/\($0)/") }),
                  isWindowsPE(url, machine: machine) else { continue }
            return url
        }
        return nil
    }

    public static func zinkOpenGLDLL(_ root: URL, architecture: String) -> URL? {
        let candidates = architecture == "x64" ? ["x64", "win64", "x86_64"] : ["x86", "win32", "i386"]
        let machine: UInt16 = architecture == "x64" ? 0x8664 : 0x014c
        for folder in candidates {
            let url = root.appendingPathComponent(folder).appendingPathComponent("opengl32.dll")
            if FileManager.default.isReadableFile(atPath: url.path), isWindowsPE(url, machine: machine) { return url }
        }
        let expectedNames = architecture == "x64" ? ["x64", "win64", "x86_64", "amd64"] : ["x86", "win32", "i386", "x32"]
        return findWindowsPEFile(named: "opengl32.dll", under: root, architectureDirectories: expectedNames, machine: machine)
    }

    public static func dxmtReleases(page: Int = 1) async throws -> EngineReleasePage {
        guard page > 0 else { throw RumError.message("Invalid DXMT release history page.") }
        let url = URL(string: "https://api.github.com/repos/3Shain/dxmt/releases?per_page=12&page=\(page)")!
        var request = URLRequest(url: url)
        request.setValue("Spiced-Rum/0.1", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw RumError.message("Cannot load official DXMT releases. GitHub may be unavailable or rate limiting requests. Try again later.")
        }
        let releases = try JSONDecoder().decode([EngineRelease].self, from: data)
        let assets = releaseAssets(from: releases, feed: .barrelWine)
        return dxmtReleasePage(assets, page: page, link: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Link"))
    }

    static func dxmtReleasePage(_ assets: [EngineAsset], page: Int, link: String?) -> EngineReleasePage {
        var seen = Set<Int>()
        let filtered = assets.filter { isDXMTAsset($0) && seen.insert($0.id).inserted }
        let sorted = filtered.sorted {
            if $0.created_at != $1.created_at { return ($0.created_at ?? "") > ($1.created_at ?? "") }
            return $0.name.compare($1.name, options: .numeric) == .orderedDescending
        }
        return EngineReleasePage(assets: sorted, nextPage: link?.contains("rel=\"next\"") == true ? page + 1 : nil)
    }

    static func isDXMTAsset(_ asset: EngineAsset) -> Bool {
        let name = asset.name.lowercased()
        return asset.browser_download_url.host?.lowercased() == "github.com"
            && asset.browser_download_url.path.lowercased().hasPrefix("/3shain/dxmt/releases/download/")
            && name.range(of: #"^dxmt-v[0-9]+(?:\.[0-9]+)*-builtin\.tar\.gz$"#, options: .regularExpression) != nil
    }

    static func isBarrelWineAsset(_ asset: EngineAsset) -> Bool {
        guard let releaseTag = asset.releaseTag?.lowercased() else { return false }
        let name = asset.name.lowercased()
        return releaseTag.hasPrefix("wine-cx-")
            && releaseTag.range(of: #"^wine-cx-[0-9]+(?:\.[0-9]+)+$"#, options: .regularExpression) != nil
            && asset.browser_download_url.host?.lowercased() == "github.com"
            && asset.browser_download_url.path.lowercased().hasPrefix("/mrtunne/barrel/releases/download/")
            && name.range(of: #"^barrel-wine-[0-9]+(?:\.[0-9]+)+\.tar\.xz$"#, options: .regularExpression) != nil
    }

    static func isHeroicGPTKAsset(_ asset: EngineAsset) -> Bool {
        let name = asset.name.lowercased()
        return asset.browser_download_url.host?.lowercased() == "github.com"
            && asset.browser_download_url.path.lowercased().hasPrefix("/gcenx/game-porting-toolkit/releases/download/")
            && name.range(of: #"^game-porting-toolkit-[a-z0-9._-]+\.tar\.xz$"#, options: .regularExpression) != nil
    }

    static func isHeroicWineCrossoverAsset(_ asset: EngineAsset) -> Bool {
        let name = asset.name.lowercased()
        return asset.browser_download_url.host?.lowercased() == "github.com"
            && asset.browser_download_url.path.lowercased().hasPrefix("/heroic-games-launcher/wine-crossover/releases/download/")
            && name.range(of: #"^wine-crossover-[0-9][a-z0-9._-]*\.tar\.xz$"#, options: .regularExpression) != nil
    }

    public static func dxvkReleases(source: DXVKSource = .gcenx, page: Int = 1) async throws -> EngineReleasePage {
        guard page > 0 else { throw RumError.message("Invalid DXVK release history page.") }
        let url = URL(string: "https://api.github.com/repos/\(source.repository)/releases?per_page=12&page=\(page)")!
        var request = URLRequest(url: url)
        request.setValue("Spiced-Rum/0.1", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw RumError.message("Cannot load macOS DXVK releases. GitHub may be unavailable or rate limiting requests. Try again later.")
        }
        let releases = try JSONDecoder().decode([EngineRelease].self, from: data)
        let assets = releases.flatMap { release in
            release.assets.map { original -> EngineAsset in
                var asset = original
                asset.releaseTag = release.tag_name
                asset.releaseName = release.name
                asset.releaseNotes = release.body
                asset.releaseRepository = source.repository
                return asset
            }
        }
        return dxvkReleasePage(assets, page: page, link: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Link"))
    }

    public static func supportsMacOSDXVK(_ runtime: Runtime) -> Bool {
        guard runtime.useRosetta, runtime.managedRoot != nil else { return false }
        let wineRoot = runtime.executable.deletingLastPathComponent().deletingLastPathComponent()
        return FileManager.default.fileExists(atPath: wineRoot.appendingPathComponent("lib/libMoltenVK.dylib").path)
    }

    public static func supportsVKD3DProton(_ runtime: Runtime) -> Bool {
        let wineRoot = runtime.executable.deletingLastPathComponent().deletingLastPathComponent()
        let windowsLibraries = [
            wineRoot.appendingPathComponent("lib/wine/x86_64-windows/vulkan-1.dll"),
            wineRoot.appendingPathComponent("lib/wine/x86_64-windows/winevulkan.dll"),
            wineRoot.appendingPathComponent("lib/wine/vulkan-1.dll")
        ]
        return windowsLibraries.contains(where: { FileManager.default.isReadableFile(atPath: $0.path) })
            && supportsMoltenVK(runtime)
    }

    public static func supportsMoltenVK(_ runtime: Runtime) -> Bool {
        let wineRoot = runtime.executable.deletingLastPathComponent().deletingLastPathComponent()
        let roots = [runtime.managedRoot, wineRoot].compactMap { $0 }
        let libraries = roots.flatMap { root in [
            root.appendingPathComponent("lib/libMoltenVK.dylib"),
            root.appendingPathComponent("lib/MoltenVK.framework/Versions/A/MoltenVK"),
            root.appendingPathComponent("lib/external/MoltenVK.framework/Versions/A/MoltenVK")
        ] }
        return libraries.contains { FileManager.default.isReadableFile(atPath: $0.path) }
            || moltenVKManifestURL(in: roots) != nil
    }

    public static func moltenVKManifest(for runtime: Runtime) -> URL? {
        let wineRoot = runtime.executable.deletingLastPathComponent().deletingLastPathComponent()
        let roots = [runtime.managedRoot, wineRoot].compactMap { $0 }
        if let existing = moltenVKManifestURL(in: roots) { return existing }
        guard let library = roots.flatMap({ root in [
            root.appendingPathComponent("lib/libMoltenVK.dylib"),
            root.appendingPathComponent("lib/MoltenVK.framework/Versions/A/MoltenVK"),
            root.appendingPathComponent("lib/external/MoltenVK.framework/Versions/A/MoltenVK")
        ] }).first(where: { FileManager.default.isReadableFile(atPath: $0.path) }),
              let writableRoot = runtime.managedRoot else { return nil }
        let manifest = writableRoot.appendingPathComponent("spiced-rum-moltenvk-icd.json")
        let content: [String: Any] = [
            "file_format_version": "1.0.1",
            "ICD": ["library_path": library.path, "api_version": "1.4.0", "name": "MoltenVK"]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: content, options: [.prettyPrinted, .sortedKeys]),
              (try? data.write(to: manifest, options: .atomic)) != nil else { return nil }
        return manifest
    }

    private static func moltenVKManifestURL(in roots: [URL]) -> URL? {
        let names = ["MoltenVK_icd.json", "moltenvk_icd.json", "MoltenVK_icd.json"]
        for root in roots {
            let candidates = names.flatMap { name in [
                root.appendingPathComponent(name),
                root.appendingPathComponent("lib/\(name)"),
                root.appendingPathComponent("lib/vulkan/icd.d/\(name)"),
                root.appendingPathComponent("share/vulkan/icd.d/\(name)")
            ] }
            if let found = candidates.first(where: { FileManager.default.isReadableFile(atPath: $0.path) }) { return found }
        }
        return nil
    }

    public static func vkd3dProtonDLL(_ package: URL, named name: String) -> URL? {
        guard ["d3d12.dll", "d3d12core.dll"].contains(name.lowercased()) else { return nil }
        return findWindowsPEFile(named: name, under: package, architectureDirectories: ["x64", "x86_64-windows", "x86_64", "amd64"], machine: 0x8664)
    }

    public static func dxgiDLL(_ package: URL) -> URL? {
        findWindowsPEFile(named: "dxgi.dll", under: package, architectureDirectories: ["x64", "x86_64", "amd64"], machine: 0x8664)
    }

    public static func isWindowsPE(_ file: URL, machine: UInt16) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        guard let dos = try? handle.read(upToCount: 64), dos.count == 64,
              dos[0] == 0x4d, dos[1] == 0x5a else { return false }
        let offset = Int(UInt32(dos[0x3c]) | UInt32(dos[0x3d]) << 8 | UInt32(dos[0x3e]) << 16 | UInt32(dos[0x3f]) << 24)
        guard offset >= 64, offset < 64 * 1024 * 1024,
              (try? handle.seek(toOffset: UInt64(offset))) != nil,
              let header = try? handle.read(upToCount: 6), header.count == 6,
              header[0] == 0x50, header[1] == 0x45, header[2] == 0, header[3] == 0 else { return false }
        return UInt16(header[4]) | UInt16(header[5]) << 8 == machine
    }

    static func isMacOSDXVKAsset(_ asset: EngineAsset) -> Bool {
        let name = asset.name.lowercased()
        let path = asset.browser_download_url.path.lowercased()
        guard asset.browser_download_url.host?.lowercased() == "github.com",
              name.hasSuffix(".tar.gz"), !name.contains("source"), !name.contains("linux") else { return false }
        if path.hasPrefix("/gcenx/dxvk-macos/releases/download/") {
            return name.contains("dxvk-macos")
        }
        return path.hasPrefix("/pythonlover02/dxvk-sarek/releases/download/")
            && name.contains("dxvk")
    }

    public static func dxvkSource(for asset: EngineAsset) -> DXVKSource? {
        let path = asset.browser_download_url.path.lowercased()
        if path.hasPrefix("/gcenx/dxvk-macos/releases/download/") { return .gcenx }
        if path.hasPrefix("/pythonlover02/dxvk-sarek/releases/download/") { return .sarek }
        return nil
    }

    static func dxvkReleasePage(_ assets: [EngineAsset], page: Int, link: String?) -> EngineReleasePage {
        let pageResult = releasePage(assets, page: page, link: link)
        return EngineReleasePage(assets: pageResult.assets.filter(isMacOSDXVKAsset), nextPage: pageResult.nextPage)
    }

    public static func installedDXVKPackages(for runtime: Runtime) -> [DXVKPackage] {
        guard let managedRoot = runtime.managedRoot else { return [] }
        return installedDXVKPackages(in: managedRoot.appendingPathComponent("graphics", isDirectory: true))
    }

    public static func installedDXVKPackages(in directory: URL) -> [DXVKPackage] {
        let graphics = directory
        guard let folders = try? FileManager.default.contentsOfDirectory(at: graphics, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return [] }
        return folders.compactMap { folder in
            guard !folder.lastPathComponent.hasPrefix("."),
                  let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true else { return nil }
            let nested = folder.appendingPathComponent("package", isDirectory: true)
            let package = FileManager.default.fileExists(atPath: nested.appendingPathComponent("x64/d3d11.dll").path) ? nested : folder
            guard (try? Wine.validateDXVK(package)) != nil else { return nil }
            let title = folder.lastPathComponent.hasPrefix("DXVK-") ? String(folder.lastPathComponent.dropFirst(5)) : folder.lastPathComponent
            let receiptURL = folder.appendingPathComponent("download-receipt.json")
            let receipt = (try? Data(contentsOf: receiptURL)).flatMap { try? JSONDecoder().decode(DXVKPackageReceipt.self, from: $0) }
            let repository = receipt?.asset.releaseRepository ?? receipt.flatMap { Self.dxvkSource(for: $0.asset)?.repository }
            return DXVKPackage(title: title, folder: package, installationFolder: folder, releaseTag: receipt?.asset.releaseTag,
                               releaseRepository: repository)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedDescending }
    }

    public static func supportsDXMTVersions(_ runtime: Runtime) -> Bool {
        guard runtime.dxmt, let root = runtime.managedRoot else { return false }
        return FileManager.default.fileExists(atPath: root.appendingPathComponent("barrel-wine.json").path)
    }

    public static func installedDXMTPackages(for runtime: Runtime) -> [DXMTPackage] {
        guard supportsDXMTVersions(runtime), let managedRoot = runtime.managedRoot else { return [] }
        let graphics = managedRoot.appendingPathComponent("graphics", isDirectory: true)
        guard let folders = try? FileManager.default.contentsOfDirectory(at: graphics, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return [] }
        return folders.compactMap { folder in
            guard let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true,
                  folder.lastPathComponent.hasPrefix("DXMT-") else { return nil }
            let package = folder.appendingPathComponent("package", isDirectory: true)
            guard (try? Wine.validateDXMT(package)) != nil else { return nil }
            let receiptURL = folder.appendingPathComponent("download-receipt.json")
            let receipt = (try? Data(contentsOf: receiptURL)).flatMap { try? JSONDecoder().decode(DXMTPackageReceipt.self, from: $0) }
            let title = receipt?.asset.releaseTag ?? folder.lastPathComponent.replacingOccurrences(of: "DXMT-", with: "")
            return DXMTPackage(title: title, folder: package, releaseTag: receipt?.asset.releaseTag)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedDescending }
    }

    public static func installDXVKPackage(_ asset: EngineAsset, in graphics: URL, allowUnverified: Bool = false,
                                          update: @escaping @Sendable (String, Double?) -> Void) async throws -> URL {
        guard asset.verifiedDownload || allowUnverified else {
            throw RumError.message("This DXVK release has no publisher checksum. Review the release before installing it.")
        }
        guard asset.browser_download_url.scheme == "https", isMacOSDXVKAsset(asset),
              asset.size > 0, asset.size < 1_000_000_000 else {
            throw RumError.message("The DXVK release asset has an unexpected URL, format, or size.")
        }
        let repository = asset.releaseRepository ?? Self.dxvkSource(for: asset)?.repository
        if let releaseTag = asset.releaseTag,
           let existing = installedDXVKPackages(in: graphics).first(where: {
               $0.releaseTag == releaseTag && $0.releaseRepository == repository
           }) {
            return existing.folder
        }

        try FileManager.default.createDirectory(at: graphics, withIntermediateDirectories: true)
        let staging = graphics.appendingPathComponent(".install-dxvk-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: staging) }
        update("Downloading DXVK (\(ByteCountFormatter.string(fromByteCount: asset.size, countStyle: .file)))…", nil)
        var request = URLRequest(url: asset.browser_download_url)
        request.timeoutInterval = 1800
        let (download, response) = try await URLSession.shared.download(for: request)
        defer { try? FileManager.default.removeItem(at: download) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw RumError.message("DXVK download failed. Please retry.") }
        let archive = staging.appendingPathComponent("dxvk.tar.gz")
        try FileManager.default.copyItem(at: download, to: archive)
        let actualSize = (try FileManager.default.attributesOfItem(atPath: archive.path)[.size] as? NSNumber)?.int64Value
        guard actualSize == asset.size else { throw RumError.message("The DXVK download is incomplete. Please retry.") }
        update(asset.verifiedDownload ? "Verifying DXVK SHA-256…" : "Recording DXVK download checksum…", nil)
        if asset.verifiedDownload, let digest = asset.digest { try verify(archive, digest: digest) }
        let archiveDigest = try checksum(archive)
        let content = staging.appendingPathComponent("content", isDirectory: true)
        update("Unpacking DXVK…", nil)
        try await unpack(archive, into: content)
        let candidates = (try FileManager.default.contentsOfDirectory(at: content, includingPropertiesForKeys: nil))
        let package = ([content] + candidates).first {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("x64/d3d11.dll").path)
        } ?? findDXVKPackage(in: content)
        guard let package else { throw RumError.message("This DXVK archive has an unexpected layout. No engine files were changed.") }
        try Wine.validateDXVK(package)
        let tag = String(asset.releaseTag ?? asset.name).map { character -> Character in
            character.isLetter || character.isNumber || "._-".contains(character) ? character : "-"
        }
        let sourceName = Self.dxvkSource(for: asset)?.id ?? "external"
        let destination = graphics.appendingPathComponent("DXVK-\(sourceName)-" + String(tag) + "-" + asset.name.replacingOccurrences(of: ".tar.gz", with: ""), isDirectory: true)
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw RumError.message("A DXVK folder with this release name already exists but could not be recognized. Remove it manually after checking its contents, then retry.")
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        do {
            let installedPackage = destination.appendingPathComponent("package", isDirectory: true)
            try FileManager.default.moveItem(at: package, to: installedPackage)
            let receipt = try JSONEncoder().encode(DXVKPackageReceipt(asset: asset, sha256: archiveDigest, publisherChecksumVerified: asset.verifiedDownload))
            try receipt.write(to: destination.appendingPathComponent("download-receipt.json"), options: .atomic)
            update("DXVK installed", 1)
            return installedPackage
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    private static func findDXVKPackage(in root: URL) -> URL? {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                              options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return nil }
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true,
                  FileManager.default.fileExists(atPath: url.appendingPathComponent("x64/d3d11.dll").path) else { continue }
            return url
        }
        return nil
    }

    public static func installDXMTPackage(_ asset: EngineAsset, for runtime: Runtime, allowUnverified: Bool = false,
                                           update: @escaping @Sendable (String, Double?) -> Void) async throws -> URL {
        guard supportsDXMTVersions(runtime), let managedRoot = runtime.managedRoot else {
            throw RumError.message("Install Barrel Wine to use separately managed DXMT versions.")
        }
        guard asset.verifiedDownload || allowUnverified else {
            throw RumError.message("This DXMT release has no publisher checksum. Review the release before installing it.")
        }
        guard asset.browser_download_url.scheme == "https", isDXMTAsset(asset),
              asset.size > 0, asset.size < 1_000_000_000 else {
            throw RumError.message("The DXMT release asset has an unexpected URL, format, or size.")
        }
        if let releaseTag = asset.releaseTag,
           let existing = installedDXMTPackages(for: runtime).first(where: { $0.releaseTag == releaseTag }) {
            return existing.folder
        }

        let graphics = managedRoot.appendingPathComponent("graphics", isDirectory: true)
        try FileManager.default.createDirectory(at: graphics, withIntermediateDirectories: true)
        let staging = graphics.appendingPathComponent(".install-dxmt-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: staging) }
        update("Downloading DXMT (\(ByteCountFormatter.string(fromByteCount: asset.size, countStyle: .file)))…", nil)
        var request = URLRequest(url: asset.browser_download_url)
        request.timeoutInterval = 1800
        let (download, response) = try await URLSession.shared.download(for: request)
        defer { try? FileManager.default.removeItem(at: download) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw RumError.message("DXMT download failed. Please retry.") }
        let archive = staging.appendingPathComponent("dxmt.tar.gz")
        try FileManager.default.copyItem(at: download, to: archive)
        let actualSize = (try FileManager.default.attributesOfItem(atPath: archive.path)[.size] as? NSNumber)?.int64Value
        guard actualSize == asset.size else { throw RumError.message("The DXMT download is incomplete. Please retry.") }
        update(asset.verifiedDownload ? "Verifying DXMT SHA-256…" : "Recording DXMT download checksum…", nil)
        if asset.verifiedDownload, let digest = asset.digest { try verify(archive, digest: digest) }
        let archiveDigest = try checksum(archive)
        let content = staging.appendingPathComponent("content", isDirectory: true)
        update("Unpacking DXMT…", nil)
        try await unpack(archive, into: content)
        guard let package = findDXMTPackage(in: content) else {
            throw RumError.message("The DXMT archive does not contain the official Wine builtin layout. No engine files were changed.")
        }
        try Wine.validateDXMT(package)
        let tag = String(asset.releaseTag ?? asset.name).map { character -> Character in
            character.isLetter || character.isNumber || "._-".contains(character) ? character : "-"
        }
        let destination = graphics.appendingPathComponent("DXMT-" + String(tag), isDirectory: true)
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw RumError.message("A DXMT folder for this release already exists but could not be recognized. Check its contents before removing it, then retry.")
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        do {
            let installedPackage = destination.appendingPathComponent("package", isDirectory: true)
            try FileManager.default.moveItem(at: package, to: installedPackage)
            let receipt = try JSONEncoder().encode(DXMTPackageReceipt(asset: asset, sha256: archiveDigest, publisherChecksumVerified: asset.verifiedDownload))
            try receipt.write(to: destination.appendingPathComponent("download-receipt.json"), options: .atomic)
            update("DXMT installed", 1)
            return installedPackage
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    static func findDXMTPackage(in folder: URL) -> URL? {
        if (try? Wine.validateDXMT(folder)) != nil { return folder }
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return nil }
        for case let candidate as URL in enumerator where (try? Wine.validateDXMT(candidate)) != nil {
            let base = folder.resolvingSymlinksInPath().standardizedFileURL.path + "/"
            guard candidate.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(base),
                  (try? candidate.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else { continue }
            return candidate
        }
        return nil
    }

    static func releaseAssets(from releases: [EngineRelease], feed: EngineFeed) -> [EngineAsset] {
        releases.flatMap { release in
            release.assets.map { original in
                var asset = original
                asset.releaseTag = release.tag_name
                asset.releaseName = release.name
                asset.releaseNotes = release.body
                if feed == .mach9 || feed.nativeEngine != nil { asset.releaseRepository = feed.repository }
                if feed == .whisky, !asset.verifiedDownload {
                    asset.digest = publisherChecksum(in: release.body, for: asset.name)
                }
                return asset
            }
        }
    }

    static func releasePage(_ assets: [EngineAsset], feed: EngineFeed = .mach9, page: Int, link: String?) -> EngineReleasePage {
        guard feed.isSupported else { return EngineReleasePage(assets: [], nextPage: nil) }
        var seen = Set<Int>()
        let filtered = assets.filter {
            let name = $0.name.lowercased()
            let supportedArchive = name.hasSuffix(".tar.xz") || name.hasSuffix(".tar.gz")
            let feedArchive: Bool
            switch feed {
            case .whisky: feedArchive = name.contains("libraries") && name.hasSuffix(".tar.gz")
            case .barrelWine: feedArchive = isBarrelWineAsset($0)
            case .mach9: feedArchive = isMach9Asset($0)
            case .hadron, .metalSharp: feedArchive = isNativeAsset($0, feed: feed)
            case .heroicGPTK: feedArchive = isHeroicGPTKAsset($0)
            case .wineCrossover: feedArchive = isHeroicWineCrossoverAsset($0)
            default: feedArchive = supportedArchive
            }
            return feedArchive && !name.contains("32bit") && seen.insert($0.id).inserted
        }
        let newestFirst = filtered.sorted {
            if $0.created_at != $1.created_at { return ($0.created_at ?? "") > ($1.created_at ?? "") }
            return $0.name.compare($1.name, options: .numeric) == .orderedDescending
        }
        return EngineReleasePage(assets: newestFirst, nextPage: link?.contains("rel=\"next\"") == true ? page + 1 : nil)
    }

    static func isNativeAsset(_ asset: EngineAsset, feed: EngineFeed) -> Bool {
        let pattern = feed == .hadron ? #"^Hadron-[0-9]+(?:\.[0-9]+)*\.dmg$"# : #"^MetalSharp-Wine-[0-9]+(?:\.[0-9]+)*-arm64\.zip$"#
        return asset.name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func isMach9Asset(_ asset: EngineAsset) -> Bool {
        asset.name.range(of: #"^wine-v[0-9]+(?:\.[0-9]+)*-macos-arm64\.tar\.xz$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func publisherChecksum(in releaseNotes: String?, for assetName: String) -> String? {
        guard let releaseNotes else { return nil }
        let line = releaseNotes.components(separatedBy: .newlines).first {
            $0.localizedCaseInsensitiveContains("sha-256") && $0.localizedCaseInsensitiveContains(assetName)
        }
        guard let line,
              let expression = try? NSRegularExpression(pattern: "[A-Fa-f0-9]{64}"),
              let match = expression.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range, in: line) else { return nil }
        return "sha256:" + line[range].lowercased()
    }

    static let sikarugirTemplate = "Template-1.0.24"
    static let sikarugirTemplateDigest = "sha256:4b5f89eeb9ef139936bdfad33d9b420b05ea4597cb7d63376674f7a8e171321c"

    static func newestBarrelTemplateAsset(in assets: [EngineAsset]) -> EngineAsset? {
        func version(_ asset: EngineAsset) -> [Int] {
            String(asset.name.dropFirst("Template-".count).dropLast(".tar.xz".count))
                .split(separator: ".").compactMap { Int($0) }
        }
        return assets.max { version($0).lexicographicallyPrecedes(version($1)) }
    }

    static func latestBarrelTemplateAsset() async throws -> EngineAsset {
        let url = URL(string: "https://api.github.com/repos/Sikarugir-App/Template/releases/tags/v1.0")!
        var request = URLRequest(url: url)
        request.setValue("Spiced-Rum/0.1", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw RumError.message("Barrel Wine's macOS support libraries could not be found on GitHub. Retry engine setup when the connection is available.")
        }
        let release = try JSONDecoder().decode(EngineRelease.self, from: data)
        let candidates = release.assets.filter { asset in
            asset.browser_download_url.host?.lowercased() == "github.com"
                && asset.browser_download_url.path.lowercased().hasPrefix("/sikarugir-app/template/releases/download/v1.0/")
                && asset.name.range(of: #"^Template-[0-9]+(?:\.[0-9]+)+\.tar\.xz$"#, options: .regularExpression) != nil
                && asset.verifiedDownload
        }
        guard let asset = newestBarrelTemplateAsset(in: candidates) else {
            throw RumError.message("The Template publisher has no versioned support archive with a SHA-256 digest. Barrel Wine was not installed.")
        }
        var selected = asset
        selected.releaseTag = release.tag_name
        selected.releaseName = release.name
        selected.releaseNotes = release.body
        return selected
    }

    static func setupBarrelWine(_ runtime: Runtime, template: EngineAsset,
                                update: @escaping @Sendable (String, Double?) -> Void) async throws -> URL {
        let engine = runtime.executable.deletingLastPathComponent().deletingLastPathComponent()
        let support = engine.appendingPathComponent("support", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        update("Downloading Barrel Wine's support libraries (\(ByteCountFormatter.string(fromByteCount: template.size, countStyle: .file)))…", nil)
        var request = URLRequest(url: template.browser_download_url)
        request.timeoutInterval = 1800
        let (download, response) = try await URLSession.shared.download(for: request)
        defer { try? FileManager.default.removeItem(at: download) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw RumError.message("Barrel Wine's support libraries could not be downloaded. Retry engine setup when the connection is available.")
        }
        let actualSize = (try FileManager.default.attributesOfItem(atPath: download.path)[.size] as? NSNumber)?.int64Value
        guard actualSize == template.size, let digest = template.digest else {
            throw RumError.message("Barrel Wine's support-library download is incomplete or has no publisher checksum.")
        }
        update("Verifying support-library SHA-256…", nil)
        try verify(download, digest: digest)
        let templateName = template.name.replacingOccurrences(of: ".tar.xz", with: "")
        let archive = support.appendingPathComponent(template.name)
        try FileManager.default.copyItem(at: download, to: archive)
        defer { try? FileManager.default.removeItem(at: archive) }
        do {
            update("Unpacking Barrel Wine support libraries…", nil)
            try await unpack(archive, into: support)
            let bundle = support.appendingPathComponent(templateName + ".app", isDirectory: true)
            guard FileManager.default.fileExists(atPath: bundle.appendingPathComponent("Contents/Frameworks/libinotify.0.dylib").path) else {
                throw RumError.message("The support archive does not contain the macOS Wine libraries Barrel needs.")
            }
            try linkTemplateLibraries(template: bundle, engine: engine)
            struct BarrelReceipt: Encodable { let engine: String; let support: EngineAsset; let supportSHA256: String }
            let receipt = try JSONEncoder().encode(BarrelReceipt(engine: "Barrel Wine", support: template, supportSHA256: digest))
            try receipt.write(to: engine.appendingPathComponent("barrel-wine.json"), options: .atomic)
            return try barrelWineLaunchers(in: engine, templateName: templateName)
        } catch {
            try? FileManager.default.removeItem(at: support)
            throw error
        }
    }

    static func barrelWineLaunchers(in engine: URL, templateName: String) throws -> URL {
        let folder = engine.appendingPathComponent("spiced-rum-barrel-launchers", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        for binary in ["wine", "wineserver"] {
            let script = """
            #!/bin/sh
            engine_dir=$(CDPATH= cd -- "$(/usr/bin/dirname "$0")/.." && pwd -P) || exit 1
            frameworks="$engine_dir/support/\(templateName).app/Contents/Frameworks"
            export DYLD_FALLBACK_LIBRARY_PATH="$frameworks:$frameworks/GStreamer.framework/Libraries:/usr/lib"
            export GST_PLUGIN_PATH="$frameworks/GStreamer.framework/Libraries/gstreamer-1.0"
            export WINEMSYNC=1
            exec "$engine_dir/bin/\(binary)" "$@"

            """
            let file = folder.appendingPathComponent(binary)
            try script.write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        return folder.appendingPathComponent("wine")
    }

    static func preserveFailedSetupLog(in engine: URL, under engines: URL, id: UUID) -> URL? {
        let fm = FileManager.default
        guard let folders = try? fm.contentsOfDirectory(at: engine, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              let shotglass = folders.first(where: { folder in
                  guard folder.pathExtension == "spicedrum",
                        let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false }
                  return values.isDirectory == true && values.isSymbolicLink != true
              }) else { return nil }
        let log = shotglass.appendingPathComponent("session.log")
        guard let values = try? log.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true else { return nil }
        let folder = engines.appendingPathComponent("Install Logs", isDirectory: true)
        let saved = folder.appendingPathComponent("\(id.uuidString)-session.log")
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try fm.copyItem(at: log, to: saved)
            return saved
        } catch { return nil }
    }

    static func validateStandaloneSikarugir(_ wine: URL) throws {
        let module = wine.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("lib/wine/x86_64-unix/ntdll.so")
        let data = try Data(contentsOf: module, options: .mappedIfSafe)
        if data.range(of: Data("SikarugirAppWine".utf8)) != nil {
            throw RumError.message("This Sikarugir engine requires the publisher's own launcher before it will start Windows programs. Spiced-Rum does not yet integrate that launcher. Use this build in Sikarugir itself. Within Spiced-Rum, choose Wine Staging or a compatible older Sikarugir engine.")
        }
    }

    static func setupSikarugir(_ runtime: Runtime, update: @escaping @Sendable (String, Double?) -> Void) async throws -> URL {
        update("Downloading Sikarugir's runtime support libraries…", nil)
        // Engines omit dependencies supplied by the publisher's separate wrapper template.
        // Keep its original files and notices intact; launch Wine directly, not the wrapper.
        let url = URL(string: "https://github.com/Sikarugir-App/Template/releases/download/v1.0/\(sikarugirTemplate).tar.xz")!
        let (file, response) = try await URLSession.shared.download(from: url)
        defer { try? FileManager.default.removeItem(at: file) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw RumError.message("Sikarugir's support package could not be downloaded. Its engines also need this package to run; retry engine setup when the connection is available.")
        }
        try verify(file, digest: sikarugirTemplateDigest)
        let engine = runtime.executable.deletingLastPathComponent().deletingLastPathComponent()
        let support = engine.appendingPathComponent("support", isDirectory: true)
        try await unpack(file, into: support)
        let template = support.appendingPathComponent(sikarugirTemplate + ".app", isDirectory: true)
        try linkTemplateLibraries(template: template, engine: engine)
        struct Receipt: Encodable { let template: String; let sha256: String; let source: URL }
        try JSONEncoder().encode(Receipt(template: sikarugirTemplate, sha256: sikarugirTemplateDigest, source: url))
            .write(to: support.appendingPathComponent("download-receipt.json"), options: .atomic)
        return try sikarugirLaunchers(in: engine)
    }

    static func sikarugirLaunchers(in engine: URL) throws -> URL {
        let folder = engine.appendingPathComponent("spiced-rum-launchers", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        for binary in ["wine", "wineserver"] {
            // Set dyld paths after the system shell starts: arch and system interpreters
            // strip inherited DYLD variables. Wine's children inherit these fresh values.
            let script = """
            #!/bin/sh
            engine_dir=$(CDPATH= cd -- "$(/usr/bin/dirname "$0")/.." && pwd -P) || exit 1
            export DYLD_LIBRARY_PATH="$engine_dir/lib"
            exec "$engine_dir/bin/\(binary)" "$@"

            """
            let file = folder.appendingPathComponent(binary)
            try script.write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        return folder.appendingPathComponent("wine")
    }

    static func linkTemplateLibraries(template: URL, engine: URL) throws {
        let fm = FileManager.default
        let frameworks = template.appendingPathComponent("Contents/Frameworks", isDirectory: true)
        guard fm.fileExists(atPath: frameworks.appendingPathComponent("libinotify.0.dylib").path) else {
            throw RumError.message("Sikarugir's support package is missing libinotify. Retry setup or choose Wine Staging.")
        }
        let sources = [frameworks, frameworks.appendingPathComponent("GStreamer.framework/Versions/1.0/lib")]
        let destinations = [engine.appendingPathComponent("lib"), engine.appendingPathComponent("lib/wine/x86_64-unix")]
        let supportRoot = engine.appendingPathComponent("support").resolvingSymlinksInPath().path + "/"
        for source in sources {
            let files = try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil).filter { $0.pathExtension == "dylib" }
            for file in files {
                guard file.resolvingSymlinksInPath().path.hasPrefix(supportRoot) else {
                    throw RumError.message("A Template support library points outside its package.")
                }
                let relative = String(file.standardizedFileURL.path.dropFirst(engine.standardizedFileURL.path.count + 1))
                for destination in destinations {
                    try fm.createDirectory(at: destination, withIntermediateDirectories: true)
                    let link = destination.appendingPathComponent(file.lastPathComponent)
                    // Preserve any libraries included by the selected engine itself.
                    guard (try? fm.attributesOfItem(atPath: link.path)) == nil else { continue }
                    let depth = destination.pathComponents.count - engine.pathComponents.count
                    try fm.createSymbolicLink(atPath: link.path, withDestinationPath: String(repeating: "../", count: depth) + relative)
                }
            }
        }
    }

    public static func checksum(_ file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file); defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty { hash.update(data: chunk) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func verify(_ file: URL, digest: String) throws {
        guard digest.hasPrefix("sha256:"), digest.count == 71 else { throw RumError.message("The publisher has not supplied a SHA-256 digest for this asset.") }
        let actual = try checksum(file)
        guard actual == digest.dropFirst(7).lowercased() else { throw RumError.message("Engine checksum mismatch. The download was discarded; retry from the publisher.") }
    }

    public static func validateArchivePaths(_ listing: String) throws {
        for path in listing.components(separatedBy: .newlines).filter({ !$0.isEmpty }) {
            let normalized = path.replacingOccurrences(of: "\\", with: "/")
            let hasWindowsDrive = path.range(of: #"^[A-Za-z]:"#, options: .regularExpression) != nil
            guard !path.hasPrefix("/"), !path.hasPrefix("\\"), !hasWindowsDrive,
                  !normalized.components(separatedBy: "/").contains("..") else {
                throw RumError.message("The archive contains an unsafe path: \(path)")
            }
        }
    }

    private static func archiveMemberPathsFrom7ZipListing(_ listing: String) throws -> [String] {
        let lines = listing.components(separatedBy: .newlines)
        guard let separator = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "----------" }) else {
            throw RumError.message("Spiced-Rum could not identify the archive member list. The archive was not extracted.")
        }
        let paths = lines.dropFirst(separator + 1).compactMap { line -> String? in
            guard line.hasPrefix("Path = ") else { return nil }
            return String(line.dropFirst("Path = ".count))
        }
        return paths
    }

    public static func unpack(_ archive: URL, into folder: URL) async throws {
        if archive.pathExtension.lowercased() == "zip" {
            let listing = try await ProcessRunner.capture(URL(fileURLWithPath: "/usr/bin/unzip"), ["-Z1", archive.path])
            try validateArchivePaths(listing)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // Apple ditto preserves the signed app bundle's resource forks and extended attributes.
            _ = try await ProcessRunner.capture(URL(fileURLWithPath: "/usr/bin/ditto"), ["-x", "-k", archive.path, folder.path])
            return
        }
        let listing = try await ProcessRunner.capture(URL(fileURLWithPath: "/usr/bin/tar"), ["-tf", archive.path])
        try validateArchivePaths(listing)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // macOS bsdtar defaults reject absolute paths, .. and extraction through symlinks.
        // Do not pass -P / --absolute-paths, which would disable those protections.
        _ = try await ProcessRunner.capture(URL(fileURLWithPath: "/usr/bin/tar"), ["-xf", archive.path, "-C", folder.path, "--no-same-owner", "--no-same-permissions"])
    }

    public static func checkX64(_ runtime: Runtime, in root: URL) async throws {
        let test = try ShotglassFiles.create(Shotglass(name: "Engine validation", runtime: runtime, graphics: .wine), parent: root)
        do {
            let ready = try await Wine.initialize(test, dxvk: nil)
            let marker = "SPICED_RUM_ENGINE_OK"
            if runtime.usesNativeARM64 {
                let probe = ready.prefix.appendingPathComponent("spiced-x64-probe.exe")
                try NativeX64Probe.executable.write(to: probe, options: .atomic)
                try await Wine.execute(runtime: runtime, arguments: [probe.path], environment: Wine.environment(for: ready), directory: ready.folder, log: ready.log, timeout: 180)
                try await Wine.execute(runtime: runtime, arguments: [#"C:\windows\syswow64\cmd.exe"#, "/c", "echo", "SPICED_RUM_X86_OK"], environment: Wine.environment(for: ready), directory: ready.folder, log: ready.log, timeout: 180)
            } else {
                try await Wine.execute(runtime: runtime, arguments: ["cmd", "/c", "echo", marker], environment: Wine.environment(for: ready), directory: ready.folder, log: ready.log)
            }
            let output = try String(contentsOf: ready.log).components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if runtime.usesNativeARM64 {
                guard output.contains("SPICED_RUM_X64_OK"), output.contains("SPICED_RUM_X86_OK") else {
                    throw RumError.message("The engine did not run both Windows x64 and x86 test programs.")
                }
            } else {
                guard output.contains(marker) else { throw RumError.message("The engine did not run its Windows 64-bit test command.") }
            }
            try await Wine.execute(runtime: runtime, arguments: ["wineboot", "--shutdown", "--force", "--kill"], environment: Wine.environment(for: ready), directory: ready.folder, log: ready.log)
            try FileManager.default.removeItem(at: test.folder)
        } catch {
            let details = String(((try? String(contentsOf: test.log)) ?? "").suffix(2500))
            let server = runtime.executable.deletingLastPathComponent().appendingPathComponent("wineserver")
            if FileManager.default.isExecutableFile(atPath: server.path) {
                var serverRuntime = runtime; serverRuntime.executable = server
                let (binary, args) = Wine.command(runtime: serverRuntime, arguments: ["-k"])
                try? await ProcessRunner.run(binary, args, environment: Wine.environment(for: test), directory: test.folder, log: test.log, timeout: 10)
            }
            throw RumError.message("The engine could not create and run its Windows x64 environment. It has not been marked ready.\n\(error.localizedDescription)\n\(details)")
        }
    }

    public static func findWine(in folder: URL) throws -> URL {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else { throw RumError.message("Cannot inspect extracted engine.") }
        var candidates: [URL] = []
        for case let url as URL in enumerator {
            if ["wine", "wine64"].contains(url.lastPathComponent), url.path.contains("/bin/"), fm.isExecutableFile(atPath: url.path) {
                guard url.resolvingSymlinksInPath().path.hasPrefix(folder.resolvingSymlinksInPath().path + "/") else { continue }
                candidates.append(url)
            }
        }
        // Prefer the public bin launcher to lib/wine's internal loader or an app UI wrapper.
        guard let candidate = candidates.sorted(by: { $0.path.count < $1.path.count }).first else {
            throw RumError.message("The archive has no standalone Wine launcher. This engine requires its publisher's wrapper setup; use manual registration after preparing it.")
        }
        return candidate
    }

    static func relativeExecutablePath(in folder: URL, executable: URL) throws -> String {
        let folderPath = folder.standardizedFileURL.path + "/"
        let executablePath = executable.standardizedFileURL.path
        let canonicalFolder = folder.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        let canonicalExecutable = executable.resolvingSymlinksInPath().standardizedFileURL.path
        guard executablePath.hasPrefix(folderPath), canonicalExecutable.hasPrefix(canonicalFolder) else {
            throw RumError.message("The engine executable points outside its installation folder.")
        }
        // Keep the public bin launcher path. Whisky uses relative symlinks from
        // Wine/bin into lib/wine; relocating the resolved target breaks Wine's
        // root discovery and hides GPTK's lib/wine tree from payload setup.
        return String(executablePath.dropFirst(folderPath.count))
    }

    public static func install(_ asset: EngineAsset, feed: EngineFeed, into engines: URL, allowUnverified: Bool = false, update: @escaping @Sendable (String, Double?) -> Void) async throws -> Runtime {
        guard feed.isSupported else { throw RumError.message("Rosetta-based engines are no longer supported. Choose Mach9, Hadron or MetalSharp.") }
        if let native = feed.nativeEngine {
            try NativeRuntimeSupport.requireHost(native)
            guard isNativeAsset(asset, feed: feed), asset.verifiedDownload else {
                throw RumError.message("This native engine needs a supported release package with a GitHub SHA-256 digest.")
            }
        }
        if feed == .mach9 {
            try Mach9RuntimeSupport.requireSupportedHost(minimumMacOS: Mach9RuntimeSupport.minimumMacOS(for: asset.releaseNotes))
        }
        var evaluation: GPTKEvaluationEnvironment?
        if feed == .whisky, asset.requiresAppleGPTKPayload {
            guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 15 else {
                throw RumError.message("Whisky community Wine Libraries and Apple's GPTK 4 payload require macOS 15 or later. The engine has not been downloaded.")
            }
            update("Finding Apple's downloaded GPTK evaluation payload…", nil)
            evaluation = try await GPTKInstaller.findOrMountEvaluationEnvironment()
                ?? GPTKInstaller.installedEvaluationPayload(in: engines)
            guard evaluation != nil else {
                throw RumError.message("This GPTK-capable Whisky runtime needs Apple's Game Porting Toolkit evaluation environment .dmg. Spiced-Rum couldn't find it in Downloads, on a mounted toolkit image, or in an installed GPTK runtime. Download the evaluation environment from Apple's developer downloads and retry; the engine has not been downloaded.")
            }
        }
        do {
            let runtime = try await installArchive(asset, feed: feed, into: engines, allowUnverified: allowUnverified, evaluation: evaluation, update: update)
            if let evaluation { await GPTKInstaller.unmountIfMountedBySpicedRum(evaluation) }
            return runtime
        } catch {
            if let evaluation { await GPTKInstaller.unmountIfMountedBySpicedRum(evaluation) }
            throw error
        }
    }

    private static func installArchive(_ asset: EngineAsset, feed: EngineFeed, into engines: URL, allowUnverified: Bool,
                                       evaluation: GPTKEvaluationEnvironment?, update: @escaping @Sendable (String, Double?) -> Void) async throws -> Runtime {
        if feed == .whisky, ProcessInfo.processInfo.operatingSystemVersion.majorVersion < 15 {
            throw RumError.message("Whisky community Wine Libraries require macOS 15 or later. This runtime has not been downloaded.")
        }
        if let native = feed.nativeEngine {
            try NativeRuntimeSupport.requireHost(native)
            guard isNativeAsset(asset, feed: feed), asset.verifiedDownload else {
                throw RumError.message("This native engine needs a supported release package with a GitHub SHA-256 digest.")
            }
        }
        if feed == .mach9 {
            try Mach9RuntimeSupport.requireSupportedHost(minimumMacOS: Mach9RuntimeSupport.minimumMacOS(for: asset.releaseNotes))
            guard Self.isMach9Asset(asset), asset.verifiedDownload else {
                throw RumError.message("Spiced-Rum only installs Mach9's macOS ARM64 runtime archive when GitHub provides a SHA-256 digest. This asset cannot be verified and was not installed.")
            }
        }
        guard !asset.requiresSikarugirLauncher else {
            throw RumError.message("Sikarugir Wine 11 requires the publisher's launcher, which Spiced-Rum does not yet integrate. Use this build in Sikarugir itself. Within Spiced-Rum, choose Wine Staging or a compatible older Sikarugir version.")
        }
        guard asset.verifiedDownload || allowUnverified else { throw RumError.message("This older release has no publisher checksum. Choose Install legacy download and review the explanation to install it from the publisher.") }
        guard asset.browser_download_url.scheme == "https", asset.browser_download_url.host == "github.com", asset.browser_download_url.path.lowercased().hasPrefix("/\(feed.repository.lowercased())/releases/download/"), asset.size > 0, asset.size < 2_000_000_000 else { throw RumError.message("The release asset has an unexpected URL or size.") }
        if feed == .barrelWine, !isBarrelWineAsset(asset) { throw RumError.message("This is not a supported Barrel Wine CrossOver engine release.") }
        if feed == .heroicGPTK, !isHeroicGPTKAsset(asset) { throw RumError.message("This is not a supported macOS Game Porting Toolkit release.") }
        if feed == .wineCrossover, !isHeroicWineCrossoverAsset(asset) { throw RumError.message("This is not a supported Wine-Crossover release from Heroic's macOS mirror.") }
        let fm = FileManager.default
        try fm.createDirectory(at: engines, withIntermediateDirectories: true)
        let staging = engines.appendingPathComponent(".install-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: staging) }
        update("Downloading engine (\(ByteCountFormatter.string(fromByteCount: asset.size, countStyle: .file)))…", nil)
        var request = URLRequest(url: asset.browser_download_url); request.timeoutInterval = 1800
        let (download, response) = try await URLSession.shared.download(for: request)
        defer { try? fm.removeItem(at: download) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw RumError.message("Engine download failed. Please retry.") }
        let archive = staging.appendingPathComponent(feed == .hadron ? "engine.dmg" : asset.name.lowercased().hasSuffix(".zip") ? "engine.zip" : "engine.tar")
        try fm.copyItem(at: download, to: archive)
        let actualSize = (try fm.attributesOfItem(atPath: archive.path)[.size] as? NSNumber)?.int64Value
        guard actualSize == asset.size else { throw RumError.message("Engine download is incomplete. Please retry.") }
        try Task.checkCancellation()
        update(asset.verifiedDownload ? "Verifying SHA-256…" : "Recording download checksum…", nil)
        if asset.verifiedDownload, let digest = asset.digest { try verify(archive, digest: digest) }
        let calculatedDigest = try checksum(archive)
        let content = staging.appendingPathComponent("content", isDirectory: true)
        update("Unpacking engine…", nil)
        if feed == .hadron {
            try await NativeRuntimeSupport.unpackHadron(archive, into: content)
        } else {
            try await unpack(archive, into: content)
        }
        let wine: URL
        let engineTree: URL
        if let native = feed.nativeEngine {
            engineTree = content
            wine = try NativeRuntimeSupport.wine(in: content, engine: native)
            try await NativeRuntimeSupport.validate(root: content, engine: native)
        } else if feed == .mach9 {
            engineTree = try Mach9RuntimeSupport.findRuntime(in: content)
            wine = engineTree.appendingPathComponent("bin/wine")
        } else {
            // Some Wineskin-era engines have one inner wine archive.
            if (try? findWine(in: content)) == nil {
                let files = fm.enumerator(at: content, includingPropertiesForKeys: nil)
                var inner: [URL] = []
                while let file = files?.nextObject() as? URL {
                    if ["wine.tar.xz", "wine.tar.gz"].contains(file.lastPathComponent) { inner.append(file) }
                }
                if inner.count == 1 { try await unpack(inner[0], into: inner[0].deletingLastPathComponent()) }
            }
            wine = try findWine(in: content)
            engineTree = content
        }
        try Task.checkCancellation()
        if feed == .mach9 {
            update("Checking Mach9's signed loader and bundled graphics…", nil)
            try await Mach9RuntimeSupport.validateRuntimeTree(at: engineTree)
        }
        update("Checking macOS Wine…", nil)
        var runtime = Runtime(name: asset.installedName(in: feed), executable: wine, useRosetta: false, d3dMetal: false, version: "")
        runtime.nativeEngine = feed.nativeEngine
        runtime.managedRoot = feed.nativeEngine != nil ? engineTree : nil
        runtime.mach9 = feed == .mach9
        if feed == .mach9 { runtime.mach9MinimumMacOS = Mach9RuntimeSupport.minimumMacOS(for: asset.releaseNotes) }
        if feed == .heroicGPTK {
            let wineRoot = wine.deletingLastPathComponent().deletingLastPathComponent()
            guard RuntimeDiscovery.hasD3DMetal(in: wineRoot) else {
                throw RumError.message("The GPTK archive is missing its D3DMetal framework. It has not been registered as an engine.")
            }
            runtime.d3dMetal = true
            runtime.gptkVersion = asset.releaseTag ?? asset.releaseName
        }
        if feed == .sikarugir {
            try validateStandaloneSikarugir(wine)
            runtime.executable = try await setupSikarugir(runtime, update: update)
        } else if feed == .barrelWine {
            update("Finding the newest Barrel Wine support libraries…", nil)
            let template = try await latestBarrelTemplateAsset()
            runtime.dxmt = true
            runtime.executable = try await setupBarrelWine(runtime, template: template, update: update)
        }
        do { runtime.version = try await Wine.probe(runtime) }
        catch { throw RumError.message("The extracted engine could not start.\n\(error.localizedDescription)") }
        try Task.checkCancellation()
        let destination = engines.appendingPathComponent(runtime.id.uuidString, isDirectory: true)
        let relative = try relativeExecutablePath(in: engineTree, executable: runtime.executable)
        do {
            do { try fm.moveItem(at: engineTree, to: destination) }
            catch { throw RumError.message("Cannot place the extracted engine in its installation folder.\n\(error.localizedDescription)") }
            runtime.executable = destination.appendingPathComponent(relative)
            runtime.managedRoot = destination
            if let native = feed.nativeEngine {
                try await NativeRuntimeSupport.validate(root: destination, engine: native)
            }
            if feed == .mach9 {
                update("Rechecking Mach9's signed loader after installation…", nil)
                try await Mach9RuntimeSupport.validateRuntimeTree(at: destination)
            }
            if feed == .barrelWine {
                let hasTemplate = (try? FileManager.default.contentsOfDirectory(at: destination.appendingPathComponent("support"), includingPropertiesForKeys: nil)
                    .contains { $0.pathExtension == "app" && $0.lastPathComponent.hasPrefix("Template-") }) == true
                guard hasTemplate else { throw RumError.message("Barrel Wine's support libraries are missing from the installed engine.") }
            }
            if let evaluation {
                update("Attaching Apple's GPTK \(evaluation.version) payload to the Wine engine…", nil)
                runtime = try await GPTKInstaller.attachPayload(evaluation, to: runtime, into: destination)
            }
            if feed == .barrelWine {
                update("Finding the latest DXMT builtin release…", nil)
                guard let dxmt = try await dxmtReleases().assets.first else {
                    throw RumError.message("Barrel Wine was unpacked, but DXMT has no official builtin macOS release asset available. Retry setup when DXMT publishes one.")
                }
                runtime.dxmtPackage = try await installDXMTPackage(dxmt, for: runtime, update: update)
            }
            // Verify again after relocation; some engines contain absolute paths.
            runtime.version = try await Wine.probe(runtime)
            if feed == .mach9 || feed.nativeEngine != nil {
                update("Keeping the engine’s bundled video and graphics support…", nil)
            } else {
                update("Preparing video playback and H.264 codecs…", nil)
                try await MediaSupport.prepare(runtime)
            }
            update("Testing Windows x64 setup (first run may take a minute)…", nil)
            try await checkX64(runtime, in: destination)
            struct Receipt: Encodable { let asset: EngineAsset; let sha256: String; let publisherChecksumVerified: Bool }
            let receipt = try JSONEncoder().encode(Receipt(asset: asset, sha256: calculatedDigest, publisherChecksumVerified: asset.verifiedDownload))
            try receipt.write(to: destination.appendingPathComponent("download-receipt.json"), options: .atomic)
        } catch {
            let setupLog = preserveFailedSetupLog(in: destination, under: engines, id: runtime.id)
            try? fm.removeItem(at: destination)
            if let setupLog {
                throw RumError.message("\(error.localizedDescription)\nFull setup log was preserved at \(setupLog.path)")
            }
            throw error
        }
        update("Engine installed", 1)
        return runtime
    }
}

extension EngineAsset: Encodable {}
