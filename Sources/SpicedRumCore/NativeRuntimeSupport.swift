import Foundation

/// The two publishers ship complete, signed ARM64 runtimes. Keep their bundles
/// intact and configure renderers per process or in the shotglass prefix.
public enum NativeRuntimeSupport {
    public static func requireHost(_ engine: NativeEngine) throws {
        guard Mach9RuntimeSupport.hostSupportsMach9(minimumMacOS: "27.0") else {
            throw RumError.message("\(engine.title)'s ARM64 + FEX build requires macOS 27 or later. It was not installed.")
        }
    }

    public static func wine(in root: URL, engine: NativeEngine) throws -> URL {
        let path = engine == .hadron ? "runtime/dist/bin/wine" : "MetalSharp-Wine.app/Contents/MacOS/wine"
        let url = root.appendingPathComponent(path)
        guard FileManager.default.isExecutableFile(atPath: url.path),
              url.resolvingSymlinksInPath().path.hasPrefix(root.resolvingSymlinksInPath().path + "/") else {
            throw RumError.message("The \(engine.title) package does not contain its expected native Wine loader.")
        }
        return url
    }

    public static func unpackHadron(_ archive: URL, into folder: URL) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let mount = archive.deletingLastPathComponent().appendingPathComponent("hadron-mount", isDirectory: true)
        try fm.createDirectory(at: mount, withIntermediateDirectories: true)
        let hdiutil = URL(fileURLWithPath: "/usr/bin/hdiutil")
        _ = try await ProcessRunner.capture(hdiutil, ["attach", "-readonly", "-nobrowse", "-mountpoint", mount.path, archive.path], timeout: 180)
        do {
            let source = mount.appendingPathComponent("Hadron.app/Contents/SharedSupport/runtime")
            guard fm.fileExists(atPath: source.appendingPathComponent("dist/bin/wine").path) else {
                throw RumError.message("The Hadron disk image does not contain its standalone runtime.")
            }
            _ = try await ProcessRunner.capture(URL(fileURLWithPath: "/usr/bin/ditto"), [source.path, folder.appendingPathComponent("runtime").path], timeout: 600)
        } catch {
            _ = try? await ProcessRunner.capture(hdiutil, ["detach", mount.path], timeout: 60)
            throw error
        }
        _ = try await ProcessRunner.capture(hdiutil, ["detach", mount.path], timeout: 60)
    }

    public static func validate(root: URL, engine: NativeEngine) async throws {
        try requireHost(engine)
        let fm = FileManager.default
        let wine = try wine(in: root, engine: engine)
        let loader = engine == .hadron
            ? root.appendingPathComponent("runtime/dist/lib/wine/aarch64-unix/wine.app")
            : root.appendingPathComponent("MetalSharp-Wine.app")
        let profile = loader.appendingPathComponent("Contents/embedded.provisionprofile")
        let nativeLoader = engine == .hadron ? loader.appendingPathComponent("Contents/MacOS/wine") : wine
        guard fm.isReadableFile(atPath: profile.path), fm.isExecutableFile(atPath: nativeLoader.path) else {
            throw RumError.message("The \(engine.title) package is missing its signed FEX loader or provisioning profile.")
        }
        _ = try await ProcessRunner.capture(URL(fileURLWithPath: "/usr/bin/lipo"), ["-verify_arch", "arm64", nativeLoader.path], timeout: 30)
        _ = try await ProcessRunner.capture(URL(fileURLWithPath: "/usr/bin/codesign"), ["--verify", "--deep", "--strict", loader.path], timeout: 300)
        if engine == .hadron {
            for path in ["dist/mesa/share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json",
                         "dist/lib/hadron/d3d9/aarch64/d3d9.dll", "dist/vkd3d-proton/x64/d3d12.dll",
                         "dist/dxvk/x64/dxgi.dll", "dist/mesa-zink/lib/libEGL.1.dylib"] {
                guard fm.fileExists(atPath: root.appendingPathComponent("runtime/" + path).path) else {
                    throw RumError.message("Hadron's bundled graphics component is missing: \(path)")
                }
            }
        }
    }

    public static func environment(for entry: ShotglassEntry) -> [String: String] {
        guard let engine = entry.shotglass.runtime.nativeEngine else { return [:] }
        let root = entry.shotglass.runtime.managedRoot ?? entry.shotglass.runtime.executable
            .deletingLastPathComponent().deletingLastPathComponent()
        var env = ["WINEMSYNC": "1"]
        switch engine {
        case .hadron:
            let dist = root.appendingPathComponent("runtime/dist")
            let icd = dist.appendingPathComponent("mesa/share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json")
            let zink = dist.appendingPathComponent("mesa-zink")
            env["DYLD_FALLBACK_LIBRARY_PATH"] = zink.appendingPathComponent("lib").path + ":" + dist.appendingPathComponent("ext/lib").path
            env["VK_DRIVER_FILES"] = icd.path
            env["MESA_KK_EXPERIMENTAL"] = "dgc,xfb,sparse"
            env["WINE_MAC_OPENGL"] = "egl"
            env["MESA_LOADER_DRIVER_OVERRIDE"] = "zink"
            env["DRIRC_CONFIGDIR"] = zink.appendingPathComponent("share/drirc.d").path
            env["GST_PLUGIN_SYSTEM_PATH_1_0"] = dist.appendingPathComponent("gstreamer/lib/gstreamer-1.0").path
            env["GST_PLUGIN_SCANNER_1_0"] = dist.appendingPathComponent("gstreamer/libexec/gstreamer-1.0/gst-plugin-scanner").path
            env["GST_REGISTRY_1_0"] = entry.folder.appendingPathComponent("hadron-gstreamer-registry.bin").path
            env["FEX_DISKCACHE"] = "1"
            env["FEX_DISKCACHEMAXFILESIZE"] = "4294967296"
            env["FEX_X87REDUCEDPRECISION"] = "1"
            env["WINE_LARGE_ADDRESS_AWARE"] = "1"
            env["MTLD3D_NO_CRASH_HANDLER"] = "1"
            env["MTLD3D_CONFIG"] = "color.hdr.enable=false"
            env["MESA_SHADER_CACHE_DIR"] = entry.prefix.appendingPathComponent("shadercache").path
            env["VKD3D_SHADER_CACHE_PATH"] = entry.prefix.appendingPathComponent("shadercache").path
            var overrides = ["mshtml=", "steamclient,steamclient64=d", "lsteamclient=b"]
            if entry.shotglass.hadronD3D9 ?? .mtld3d == .mtld3d { overrides.append("d3d9=n,b") }
            if entry.shotglass.hadronD3D12 ?? true { overrides.append("d3d12,d3d12core=n") }
            env["WINEDLLOVERRIDES"] = overrides.joined(separator: ";")
        case .metalSharp:
            env["GRAPHICS_BACKEND"] = (entry.shotglass.metalSharpLane ?? .mullion).argument
            if entry.shotglass.metalSharpKosmicKrisp == true { env["SharpVK_Switch"] = "1" }
            if entry.shotglass.metalSharpZink == true { env["SharpGL_Switch"] = "1" }
        }
        return env
    }

    /// Hadron's additional Windows DLLs are not Wine builtins. Match the
    /// upstream play script and keep originals so changing engines is reversible.
    public static func prepareHadron(_ entry: ShotglassEntry) throws {
        guard entry.shotglass.runtime.nativeEngine == .hadron, let root = entry.shotglass.runtime.managedRoot else { return }
        let dist = root.appendingPathComponent("runtime/dist")
        let fm = FileManager.default
        let originals = entry.prefix.appendingPathComponent("drive_c/windows/.spiced-rum-hadron-originals", isDirectory: true)
        func install(_ source: String, _ system: String, _ name: String) throws {
            let src = dist.appendingPathComponent(source)
            let dest = entry.prefix.appendingPathComponent("drive_c/windows/\(system)/\(name)")
            let backup = originals.appendingPathComponent("\(system)/\(name)")
            guard fm.fileExists(atPath: src.path) else { throw RumError.message("Hadron is missing \(source).") }
            try fm.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: backup.path) && !fm.fileExists(atPath: backup.appendingPathExtension("absent").path) {
                if fm.fileExists(atPath: dest.path) { try fm.copyItem(at: dest, to: backup) }
                else { try Data().write(to: backup.appendingPathExtension("absent")) }
            }
            try Data(contentsOf: src).write(to: dest, options: .atomic)
        }
        for (arch, system) in [("aarch64", "system32"), ("i386", "syswow64")] {
            for dll in ["lsteamclient.dll", "winemetal.dll"] {
                try install("lib/wine/\(arch)-windows/\(dll)", system, dll)
            }
            if entry.shotglass.hadronD3D9 ?? .mtld3d == .mtld3d {
                try install("lib/hadron/d3d9/\(arch)/d3d9.dll", system, "d3d9.dll")
                try install("lib/hadron/d3d9/markers/\(system)/mtld3d.dll", system, "mtld3d.dll")
            } else { try restoreHadronFile("d3d9.dll", system: system, entry: entry) ; try restoreHadronFile("mtld3d.dll", system: system, entry: entry) }
        }
        if entry.shotglass.hadronD3D12 ?? true {
            for dll in ["d3d12.dll", "d3d12core.dll"] { try install("vkd3d-proton/x64/\(dll)", "system32", dll) }
            try install("dxvk/x64/dxgi.dll", "system32", "dxgi_dxvk.dll")
        } else {
            for dll in ["d3d12.dll", "d3d12core.dll", "dxgi_dxvk.dll"] { try restoreHadronFile(dll, system: "system32", entry: entry) }
        }
    }

    private static func restoreHadronFile(_ name: String, system: String, entry: ShotglassEntry) throws {
        let fm = FileManager.default
        let backup = entry.prefix.appendingPathComponent("drive_c/windows/.spiced-rum-hadron-originals/\(system)/\(name)")
        let dest = entry.prefix.appendingPathComponent("drive_c/windows/\(system)/\(name)")
        if fm.fileExists(atPath: backup.path) {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: backup, to: dest)
        } else if fm.fileExists(atPath: backup.appendingPathExtension("absent").path), fm.fileExists(atPath: dest.path) {
            try fm.removeItem(at: dest)
        }
    }

    public static func restoreHadron(_ entry: ShotglassEntry) throws {
        let folder = entry.prefix.appendingPathComponent("drive_c/windows/.spiced-rum-hadron-originals")
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        for system in ["system32", "syswow64"] {
            let dir = folder.appendingPathComponent(system)
            for file in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
                let name = file.pathExtension == "absent" ? file.deletingPathExtension().lastPathComponent : file.lastPathComponent
                try restoreHadronFile(name, system: system, entry: entry)
            }
        }
        try FileManager.default.removeItem(at: folder)
    }
}
