import SwiftUI
import AppKit
import SpicedRumCore

struct EngineDownloadView: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) var dismiss
    @State private var feed: EngineFeed = .wineHQ
    @State private var assets: [EngineAsset] = []
    @State private var loading = true
    @State private var error: String?
    @State private var filter = ""
    @State private var nextPage: Int?
    @State private var legacyAsset: EngineAsset?
    @State private var enginePendingRemoval: Runtime?
    @State private var engineRemovalDescription = ""
    @State private var generation = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Download an engine").font(.title2.weight(.semibold))
            Text("Start with Wine Staging for most games. Spiced-Rum downloads the complete macOS engine, sets up available graphics components, and tests a Windows x64 environment before adding it.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker("Engine source", selection: $feed) { ForEach(EngineFeed.allCases) { Text($0.rawValue).tag($0) } }.disabled(store.setupBusy)
            if feed == .whisky {
                Text("This downloads the Wine Libraries runtime from the active Whisky community fork, not the Whisky app. Releases refresh from GitHub and install side by side. GPTK-capable releases need Apple's evaluation payload; Spiced-Rum finds and mounts its downloaded disk image or reuses an already installed GPTK payload, then keeps Apple's license files with the engine. These runtimes require macOS 15 or later.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if ProcessInfo.processInfo.operatingSystemVersion.majorVersion < 15 {
                    Text("This Mac is running an older macOS version; Whisky community runtimes cannot be installed here.")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            if feed == .heroicGPTK {
                Text("These are the macOS Apple Silicon GPTK builds Heroic downloads from Gcenx. They include D3DMetal and Apple's license files; Spiced-Rum keeps the full package together. This release stream may be older than Apple's latest toolkit, which remains available in the Apple Game Porting Toolkit setup section.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if feed == .wineCrossover {
                Text("Heroic mirrors the latest Gcenx Wine-Crossover build for a small number of games that need it. The upstream project is no longer maintained, so try Wine Staging or GPTK first. This is not the paid CodeWeavers CrossOver app.")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if feed == .sikarugir {
                Text("Spiced-Rum automatically prepares support libraries for standalone-compatible builds. Wine 11 requires Sikarugir's own launcher and is currently unavailable here. Supported builds start with Wine default graphics; optional wrapper renderers are not enabled. Newest uploads appear first.").font(.caption).foregroundStyle(.secondary)
            }
            if feed == .barrelWine {
                Text("Barrel Wine is built from CrossOver Wine sources for Apple Silicon and macOS 14+. Spiced-Rum installs its matching macOS support libraries and the latest official DXMT builtin automatically. You can keep older and newer DXMT versions side by side and switch them in Runtimes & setup.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if feed == .mach9 {
                Text("Mach9 is a separate native ARM64 Wine + FEX engine. It keeps its signed loader intact and includes its own mtld3d, DXMT, VKD3D-Proton, KosmicKrisp and Zink graphics stack. Spiced-Rum installs only the macOS ARM64 runtime archive and verifies both GitHub's SHA-256 and the signed FEX loader. Releases may require a newer macOS version.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !Mach9RuntimeSupport.hostSupportsMach9() {
                    Text("This Mac does not meet Mach9's macOS 26.4 minimum. Engine downloads are disabled.")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            TextField("Filter versions or engine names", text: $filter).textFieldStyle(.roundedBorder)
            if loading && assets.isEmpty { ProgressView("Checking publisher releases…").frame(maxWidth: .infinity, minHeight: 100) }
            else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(assets.filter {
                            filter.isEmpty
                                || $0.name.localizedCaseInsensitiveContains(filter)
                                || $0.displayName(in: feed).localizedCaseInsensitiveContains(filter)
                                || ($0.releaseTag?.localizedCaseInsensitiveContains(filter) ?? false)
                        }) { asset in
                            HStack {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(asset.displayName(in: feed)).fontWeight(.medium).lineLimit(2)
                                    if feed == .whisky, let tag = asset.releaseTag { Text("Runtime release \(tag) · \(asset.name)").font(.caption).foregroundStyle(.secondary) }
                                    if feed == .barrelWine, let tag = asset.releaseTag { Text("Wine build \(tag) · support libraries and latest DXMT set up automatically").font(.caption).foregroundStyle(.secondary) }
                                    if feed == .mach9, let tag = asset.releaseTag { Text("Mach9 runtime \(tag) · signed loader and bundled graphics stay intact").font(.caption).foregroundStyle(.secondary) }
                                    if asset.id == assets.first(where: { $0.name.contains("wine-staging") && $0.verifiedDownload })?.id { Text("Recommended starting point").font(.caption).foregroundStyle(.orange) }
                                    if asset.requiresSikarugirLauncher { Text("Requires Sikarugir's launcher · not yet supported").font(.caption).foregroundStyle(.orange) }
                                    if feed == .whisky && asset.requiresAppleGPTKPayload { Text("GPTK-capable · Apple's evaluation payload is attached automatically during install").font(.caption).foregroundStyle(.orange) }
                                    if asset.reportsSteamLoginIssue { Text("Preview caveat: this release reports that Steam login can stall. Keep another engine for Steam.").font(.caption).foregroundStyle(.orange) }
                                    Text("\(ByteCountFormatter.string(fromByteCount: asset.size, countStyle: .file)) · \(asset.verifiedDownload ? "SHA-256 verified download" : "Publisher checksum unavailable")")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                engineAction(for: asset)
                            }.padding(12).rumGlassSurface(cornerRadius: 12)
                        }
                        if loading { ProgressView("Loading older releases…") }
                        if nextPage != nil {
                            Button("Load older releases") { Task { await load(reset: false) } }.disabled(loading || store.setupBusy)
                        } else if !loading { Text("End of the publisher's available release history.").font(.caption).foregroundStyle(.secondary) }
                    }
                }.frame(height: 280)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
                Button("Retry loading releases") { Task { await load(reset: assets.isEmpty) } }.disabled(loading)
            }
            if !store.setupMessage.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.setupMessage).font(.callout)
                    if store.setupBusy { if let progress = store.setupProgress { ProgressView(value: progress) } else { ProgressView().controlSize(.small) } }
                }
            }
            if !store.setupBusy, let error = store.error { ScrollView { Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled) }.frame(maxHeight: 100) }
            Text("Older and newer engines install side by side. Existing shotglasses keep their engine until you choose Change engine. Spiced-Rum attaches Apple's matching evaluation payload to GPTK-capable Whisky releases; the Heroic GPTK builds already include their matching graphics files.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Refresh newest releases") { Task { await load() } }.disabled(loading || store.setupBusy)
                Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).disabled(store.setupBusy)
            }
        }.padding(28).frame(width: 680)
        .task(id: feed) { await load() }
        .interactiveDismissDisabled(store.setupBusy)
        .confirmationDialog("Install a release without a publisher checksum?", isPresented: Binding(get: { legacyAsset != nil }, set: { if !$0 { legacyAsset = nil } }), titleVisibility: .visible) {
            if let asset = legacyAsset { Button("Install from publisher") { store.installEngine(asset, feed: feed, allowUnverified: true); legacyAsset = nil } }
            Button("Cancel", role: .cancel) { legacyAsset = nil }
        } message: {
            Text("This older download comes from the selected publisher's HTTPS release page, but has no published SHA-256 checksum. Spiced-Rum can record its checksum and test Windows startup, but cannot verify it against a publisher checksum. Install only if you trust this release.")
        }
        .confirmationDialog("Remove this engine?", isPresented: Binding(
            get: { enginePendingRemoval != nil },
            set: { if !$0 { enginePendingRemoval = nil } }
        ), titleVisibility: .visible) {
            if let runtime = enginePendingRemoval {
                Button("Remove engine", role: .destructive) {
                    do { try store.removeRuntime(runtime) }
                    catch { store.error = error.localizedDescription }
                    enginePendingRemoval = nil
                }
            }
            Button("Cancel", role: .cancel) { enginePendingRemoval = nil }
        } message: {
            Text(engineRemovalDescription)
        }
    }

    private func installedRuntime(for asset: EngineAsset) -> Runtime? {
        let engines = store.support.appendingPathComponent("Engines", isDirectory: true)
        return store.catalog.runtimes.first { runtime in
            runtime.name == asset.installedName(in: feed)
                && RuntimeManagement.managedEngineDirectory(for: runtime, inside: engines) != nil
        }
    }

    @ViewBuilder
    private func engineAction(for asset: EngineAsset) -> some View {
        let requiredMach9MacOS = Mach9RuntimeSupport.minimumMacOS(for: asset.releaseNotes)
        if let runtime = installedRuntime(for: asset) {
            HStack(spacing: 10) {
                Label("Installed", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium)).foregroundStyle(.green)
                Button("Remove…") { requestEngineRemoval(runtime) }
                    .disabled(store.setupBusy || !store.storageAvailable)
            }
        } else if feed == .mach9 && !Mach9RuntimeSupport.hostSupportsMach9(minimumMacOS: requiredMach9MacOS) {
            Label("Requires macOS \(requiredMach9MacOS)", systemImage: "exclamationmark.circle")
                .font(.caption).foregroundStyle(.orange)
        } else if feed == .mach9 && !asset.verifiedDownload {
            Label("SHA-256 unavailable", systemImage: "xmark.shield")
                .font(.caption).foregroundStyle(.orange)
        } else {
            Button(asset.verifiedDownload ? "Install & set up" : "Install legacy download…") {
                if asset.verifiedDownload { store.installEngine(asset, feed: feed) }
                else { legacyAsset = asset }
            }.disabled(store.setupBusy || asset.requiresSikarugirLauncher
                       || (feed == .whisky && ProcessInfo.processInfo.operatingSystemVersion.majorVersion < 15)
                       || (feed == .mach9 && !Mach9RuntimeSupport.hostSupportsMach9(minimumMacOS: requiredMach9MacOS)))
        }
    }

    private func requestEngineRemoval(_ runtime: Runtime) {
        if let blocker = store.runtimeRemovalBlocker(for: runtime) {
            store.error = blocker
            return
        }
        engineRemovalDescription = store.runtimeRemovalPrompt(for: runtime)
        enginePendingRemoval = runtime
    }

    func load(reset: Bool = true) async {
        let requestedFeed = feed
        let page = reset ? 1 : (nextPage ?? 1)
        if reset { generation = UUID(); assets = []; nextPage = nil }
        let requestGeneration = generation
        loading = true; error = nil
        do {
            let result = try await EngineInstaller.releases(requestedFeed, page: page)
            guard requestedFeed == feed, generation == requestGeneration, !Task.isCancelled else { return }
            var seen = Set(assets.map(\.id))
            assets.append(contentsOf: result.assets.filter { seen.insert($0.id).inserted })
            nextPage = result.nextPage
        }
        catch { guard requestedFeed == feed, generation == requestGeneration, !Task.isCancelled else { return }; self.error = error.localizedDescription }
        loading = false
    }
}

struct RosettaSetupView: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) var dismiss
    @State private var agreed = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Set up Rosetta 2").font(.title2.weight(.semibold))
            Text("The downloadable Wine engines contain Intel code. Apple's Rosetta 2 translates that code for your Apple Silicon Mac. Spiced-Rum will use Apple's software updater to install it.")
            Text("Apple requires acceptance of its license. Review the terms before continuing. The installer may require administrator authorization or an internet connection.").foregroundStyle(.secondary)
            Link("Apple software license agreements ↗", destination: URL(string: "https://www.apple.com/legal/sla/")!)
            Link("Apple's Rosetta installation guide ↗", destination: URL(string: "https://support.apple.com/en-us/102527")!)
            Toggle("I have reviewed and agree to Apple's Rosetta 2 license terms", isOn: $agreed)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Install Rosetta 2") { store.installRosetta(); dismiss() }.buttonStyle(PrimaryButtonStyle()).disabled(!agreed || store.setupBusy)
            }
        }.padding(28).frame(width: 560)
    }
}

struct DependencyView: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) var dismiss
    let entry: ShotglassEntry
    @State private var dependencies = Dependencies.recommended
    @State private var selectedID = "vcrun2022"
    @State private var filter = ""
    @State private var listError: String?

    private var filteredDependencies: [WindowsDependency] {
        dependencies.filter {
            filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter)
                || $0.rawValue.localizedCaseInsensitiveContains(filter)
                || $0.category.localizedCaseInsensitiveContains(filter)
        }
    }

    private var filteredCategories: [String] { Array(Set(filteredDependencies.map(\.category))).sorted() }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Winetricks components and tweaks").font(.title2.weight(.semibold))
            Text("Selected items install only into “\(entry.shotglass.name)”. Close its running Windows apps first. Start with Visual C++ 2015–2022 when a game reports missing VCRUNTIME or MSVCP files.")
                .foregroundStyle(.secondary)
            TextField("Search Winetricks verbs", text: $filter).textFieldStyle(.roundedBorder)
            List {
                ForEach(filteredCategories, id: \.self) { category in
                    Section(category.replacingOccurrences(of: "_", with: " ").capitalized) {
                        ForEach(filteredDependencies.filter { $0.category == category }) { item in
                            Button { selectedID = item.id } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title).lineLimit(2)
                                        Text(item.rawValue).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 4)
                                    if selectedID == item.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.listStyle(.inset).frame(height: 245)
            if let listError { Text(listError).font(.caption).foregroundStyle(.orange) }
            Text("Winetricks lists applications, benchmarks, DLLs, fonts and settings supported by the installed version. Some entries run installers or change Windows settings; choose the item your app asks for. The shader compiler can fix D3DCOMPILER_47 errors, DirectX 9 helpers provide D3DX9 libraries, and .NET 4.8 is only for apps that require it. Avoid installing multiple Visual C++ versions in one shotglass.").font(.caption).foregroundStyle(.secondary)
            if Dependencies.winetricks == nil {
                Text(Dependencies.brew != nil ? "Spiced-Rum will automatically install Winetricks and its extraction tools with Homebrew before installing this component." : "Homebrew is needed to install Winetricks and its extraction tools. Follow its installer once, then return here; Spiced-Rum handles the remaining setup.").font(.callout)
                HStack {
                    Button("Install dependency tools") { store.installDependencyTools() }.disabled(store.setupBusy)
                    if Dependencies.brew == nil { Button("Set up Homebrew…") { store.prepareHomebrew() }.disabled(store.setupBusy) }
                }
                if store.setupBusy { ProgressView(store.setupMessage) }
                if store.waitingForHomebrew { Text(store.setupMessage).font(.caption).foregroundStyle(.secondary) }
            }
            Text("Winetricks downloads installers from their upstream sources and verifies its recipe checksums. Complete any license or setup dialogs that appear. Installation can take several minutes; details are written to the shotglass's log.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Install selected item") {
                    guard let dependency = dependencies.first(where: { $0.id == selectedID }) else { return }
                    store.installDependency(dependency, entry: entry); dismiss()
                }.buttonStyle(PrimaryButtonStyle())
                    .disabled((Dependencies.winetricks == nil && Dependencies.brew == nil) || store.busy.contains(entry.id) || store.setupBusy)
            }
        }.padding(28).frame(width: 600)
        .task(id: Dependencies.winetricks?.path) { await loadDependencies() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in store.resumeSetup() }
    }

    private func loadDependencies() async {
        guard Dependencies.winetricks != nil else { return }
        do {
            let values = try await Dependencies.listAll()
            guard !Task.isCancelled else { return }
            dependencies = values
            if !values.contains(where: { $0.id == selectedID }) { selectedID = values.first?.id ?? "" }
            listError = nil
        } catch {
            guard !Task.isCancelled else { return }
            listError = "Could not refresh Winetricks' list. The common components remain available. \(error.localizedDescription)"
        }
    }
}

struct DXVKVersionView: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) var dismiss
    let entry: ShotglassEntry?
    @State private var assets: [EngineAsset] = []
    @State private var installed: [DXVKPackage] = []
    @State private var loading = true
    @State private var error: String?
    @State private var filter = ""
    @State private var nextPage: Int?
    @State private var uncheckedAsset: EngineAsset?
    @State private var packagePendingRemoval: DXVKPackage?
    @State private var generation = UUID()
    @State private var source: DXVKSource = .gcenx

    init(entry: ShotglassEntry? = nil) { self.entry = entry }

    private var currentEntry: ShotglassEntry? {
        guard let entry else { return nil }
        return store.entries.first(where: { $0.id == entry.id }) ?? entry
    }
    private var currentPackagePath: String? { currentEntry?.dxvkPackage?.standardizedFileURL.path }
    private var filteredAssets: [EngineAsset] {
        assets.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) || ($0.releaseTag?.localizedCaseInsensitiveContains(filter) ?? false) }
    }
    private var uncheckedSourceTitle: String {
        guard let uncheckedAsset, let source = EngineInstaller.dxvkSource(for: uncheckedAsset) else { return "the publisher" }
        return source.title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(entry.map { "DXVK version · \($0.shotglass.name)" } ?? "DXVK versions").font(.title2.weight(.semibold))
            Text(entry == nil
                 ? "Install and manage macOS DXVK versions here, then assign a version to each compatible shotglass."
                 : "Choose the DXVK version for \(currentEntry?.shotglass.name ?? entry?.shotglass.name ?? "this shotglass"). This changes only this shotglass.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker("Source", selection: $source) {
                ForEach(DXVKSource.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).disabled(loading || store.setupBusy)
            Text(source.guidance).font(.caption).foregroundStyle(.secondary)
            Link("\(source.title) release source ↗", destination: source.releasesURL)
            if !installed.isEmpty {
                Text("Installed versions").font(.headline)
                ForEach(installed) { package in
                    installedPackageRow(package)
                }
            }
            Text("Available downloads").font(.headline)
            TextField("Filter DXVK releases", text: $filter).textFieldStyle(.roundedBorder)
            if loading && assets.isEmpty { ProgressView("Checking DXVK releases…").frame(maxWidth: .infinity, minHeight: 90) }
            else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(filteredAssets) { asset in availableAssetRow(asset) }
                        if loading { ProgressView("Loading older releases…") }
                        if nextPage != nil { Button("Load older releases") { Task { await load(reset: false) } }.disabled(loading || store.setupBusy) }
                    }
                }.frame(height: 225)
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red); Button("Retry") { Task { await load() } }.disabled(loading) }
            if store.setupBusy {
                VStack(alignment: .leading, spacing: 7) {
                    Text(store.setupMessage).font(.callout)
                    if let progress = store.setupProgress { ProgressView(value: progress) } else { ProgressView().controlSize(.small) }
                }
            }
            if !store.setupBusy, let error = store.error { Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                Button("Refresh releases") { Task { await load() } }.disabled(loading || store.setupBusy)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).disabled(store.setupBusy)
            }
        }.padding(28).frame(width: 700)
            .task { installed = store.installedDXVKPackages(); await load() }
            .onChange(of: store.setupBusy) { wasBusy, isBusy in
                if wasBusy && !isBusy { installed = store.installedDXVKPackages() }
            }
            .interactiveDismissDisabled(store.setupBusy)
            .onChange(of: source) { _, _ in Task { await load() } }
            .confirmationDialog(packagePendingRemoval == nil ? "Install DXVK without a publisher checksum?" : "Remove this DXVK version?", isPresented: Binding(get: { uncheckedAsset != nil || packagePendingRemoval != nil }, set: { if !$0 { uncheckedAsset = nil; packagePendingRemoval = nil } }), titleVisibility: .visible) {
                if let pendingPackage = packagePendingRemoval {
                    Button("Remove DXVK version", role: .destructive) {
                        if store.removeDXVKPackage(pendingPackage) {
                            installed.removeAll { $0.id == pendingPackage.id }
                        }
                        packagePendingRemoval = nil
                    }
                } else if let asset = uncheckedAsset {
                    Button("Install from \(EngineInstaller.dxvkSource(for: asset)?.title ?? "publisher")") {
                        store.installDXVK(asset, applyingTo: currentEntry, allowUnverified: true)
                        uncheckedAsset = nil
                    }
                }
                Button("Cancel", role: .cancel) { uncheckedAsset = nil; packagePendingRemoval = nil }
            } message: {
                if packagePendingRemoval != nil {
                    Text("Spiced-Rum will remove this DXVK version. Change any shotglass currently using it to another graphics option first. Saved engine backups that need it must be deleted first; inactive saved choices will be cleared.")
                } else {
                    Text("The archive comes from \(uncheckedSourceTitle)’s HTTPS release page, but this release has no publisher checksum. Spiced-Rum can record its local checksum and validate its DLL layout, but cannot authenticate the download against a publisher checksum. Install only if you trust this release.")
                }
            }
    }

    @ViewBuilder
    private func availableAssetRow(_ asset: EngineAsset) -> some View {
        let installedPackage = installed.first { candidate in
            candidate.releaseTag == asset.releaseTag && candidate.releaseRepository == source.repository
        }
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(asset.releaseTag ?? asset.name).fontWeight(.medium).lineLimit(2)
                Text("\(asset.name) · \(ByteCountFormatter.string(fromByteCount: asset.size, countStyle: .file)) · \(asset.verifiedDownload ? "publisher SHA-256" : "no publisher checksum")")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            if let package = installedPackage {
                if let currentEntry {
                    Button(package.folder.standardizedFileURL.path == currentPackagePath ? "Selected" : "Use installed") {
                        store.selectDXVK(package, for: currentEntry)
                    }.disabled(store.setupBusy || package.folder.standardizedFileURL.path == currentPackagePath || !canAssign(package, to: currentEntry))
                } else if !store.entries.isEmpty {
                    Menu("Assign to shotglass") {
                        ForEach(store.entries) { entry in
                            Button(entry.shotglass.name) { store.selectDXVK(package, for: entry) }
                                .disabled(store.setupBusy || uses(package, in: entry) || !canAssign(package, to: entry))
                        }
                    }.disabled(store.setupBusy)
                } else {
                    Text("Installed").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                let canApply = currentEntry.map { EngineInstaller.supportsMacOSDXVK($0.shotglass.runtime) } == true
                let buttonTitle = asset.verifiedDownload ? (canApply ? "Download & use" : "Download") : "Install legacy release…"
                Button(buttonTitle) {
                    if asset.verifiedDownload { store.installDXVK(asset, applyingTo: canApply ? currentEntry : nil) }
                    else { uncheckedAsset = asset }
                }.disabled(store.setupBusy)
            }
        }.padding(10).rumGlassSurface(cornerRadius: 12)
    }

    @ViewBuilder
    private func installedPackageRow(_ package: DXVKPackage) -> some View {
        let isSelected = package.folder.standardizedFileURL.path == currentPackagePath
        let isActive = store.entries.contains { $0.shotglass.graphics == .dxvk && uses(package, in: $0) }
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(package.title).fontWeight(.medium)
                if let repository = package.releaseRepository {
                    Text(repository == DXVKSource.sarek.repository ? "DXVK-Sarek" : "Gcenx DXVK-macOS")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if entry != nil, isSelected { Text("Saved for this shotglass").font(.caption).foregroundStyle(.green) }
            }
            Spacer()
            if let currentEntry {
                Button(isSelected ? "Selected" : "Use version") {
                    store.selectDXVK(package, for: currentEntry)
                }.disabled(store.setupBusy || isSelected || !canAssign(package, to: currentEntry))
            } else if !store.entries.isEmpty {
                Menu("Assign to shotglass") {
                    ForEach(store.entries) { entry in
                        Button(entry.shotglass.name) { store.selectDXVK(package, for: entry) }
                        .disabled(store.setupBusy || uses(package, in: entry) || !canAssign(package, to: entry))
                    }
                }.disabled(store.setupBusy)
            } else {
                Text("Installed").font(.caption).foregroundStyle(.secondary)
            }
            Button(role: .destructive) { packagePendingRemoval = package } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Remove DXVK \(package.title)")
            .help(isActive
                  ? "Change the shotglass graphics selection before removing this version."
                  : "Remove this DXVK version")
            .disabled(store.setupBusy || isActive)
        }.padding(10).rumGlassSurface(cornerRadius: 12)
    }

    private func uses(_ package: DXVKPackage, in entry: ShotglassEntry) -> Bool {
        entry.dxvkPackage?.standardizedFileURL == package.folder.standardizedFileURL
    }

    private func canAssign(_ package: DXVKPackage, to entry: ShotglassEntry) -> Bool {
        EngineInstaller.supportsMacOSDXVK(entry.shotglass.runtime) || uses(package, in: entry)
    }

    private func load(reset: Bool = true) async {
        let page = reset ? 1 : (nextPage ?? 1)
        if reset { generation = UUID(); assets = []; nextPage = nil }
        let requestGeneration = generation
        let requestedSource = source
        loading = true; error = nil
        do {
            let result = try await EngineInstaller.dxvkReleases(source: requestedSource, page: page)
            guard source == requestedSource else { return }
            guard requestGeneration == generation, !Task.isCancelled else { return }
            var seen = Set(assets.map(\.id))
            assets.append(contentsOf: result.assets.filter { seen.insert($0.id).inserted })
            nextPage = result.nextPage
        } catch {
            guard requestGeneration == generation, !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
        loading = false
    }
}

struct DXMTVersionView: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) var dismiss
    let runtime: Runtime
    @State private var installed: [DXMTPackage] = []
    @State private var assets: [EngineAsset] = []
    @State private var loading = true
    @State private var error: String?
    @State private var filter = ""
    @State private var nextPage: Int?
    @State private var generation = UUID()
    @State private var uncheckedAsset: EngineAsset?
    @State private var packagePendingRemoval: DXMTPackage?

    private var currentRuntime: Runtime { store.catalog.runtimes.first(where: { $0.id == runtime.id }) ?? runtime }
    private var currentPackagePath: String { currentRuntime.dxmtPackage?.standardizedFileURL.path ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("DXMT versions · \(runtime.name)").font(.title2.weight(.semibold))
            Text("DXMT translates Direct3D 10/11 to Metal. Spiced-Rum downloads the official Wine builtin release and keeps versions side by side. Changing the selected version updates this engine and its shotglasses, stops any running Wine processes in those shotglasses, and restores Wine's original winemetal.dll when you switch away from DXMT.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Link("Official 3Shain DXMT releases ↗", destination: URL(string: "https://github.com/3Shain/dxmt/releases")!)
            if !installed.isEmpty {
                Text("Installed versions").font(.headline)
                ForEach(installed) { package in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(package.title).fontWeight(.medium)
                            if package.folder.standardizedFileURL.path == currentPackagePath { Text("Currently selected").font(.caption).foregroundStyle(.green) }
                        }
                        Spacer()
                        Button(package.folder.standardizedFileURL.path == currentPackagePath ? "Selected" : "Use version") {
                            store.selectDXMT(package, for: currentRuntime)
                        }.disabled(store.setupBusy || package.folder.standardizedFileURL.path == currentPackagePath)
                        Button(role: .destructive) { packagePendingRemoval = package } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove DXMT \(package.title)")
                        .help(package.folder.standardizedFileURL.path == currentPackagePath
                              ? "Select another DXMT version before removing this one."
                              : "Remove this installed DXMT version.")
                        .disabled(store.setupBusy || package.folder.standardizedFileURL.path == currentPackagePath)
                    }.padding(10).rumGlassSurface(cornerRadius: 12)
                }
            }
            Text("Available downloads").font(.headline)
            TextField("Filter DXMT releases", text: $filter).textFieldStyle(.roundedBorder)
            if loading && assets.isEmpty { ProgressView("Checking official DXMT releases…").frame(maxWidth: .infinity, minHeight: 90) }
            else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(assets.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) || ($0.releaseTag?.localizedCaseInsensitiveContains(filter) ?? false) }) { asset in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(asset.releaseTag ?? asset.name).fontWeight(.medium).lineLimit(2)
                                    Text("\(asset.name) · \(ByteCountFormatter.string(fromByteCount: asset.size, countStyle: .file)) · \(asset.verifiedDownload ? "publisher SHA-256" : "no publisher checksum")")
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer()
                                if let package = installed.first(where: { $0.releaseTag != nil && $0.releaseTag == asset.releaseTag }) {
                                    Button(package.folder.standardizedFileURL.path == currentPackagePath ? "Selected" : "Use installed") {
                                        store.selectDXMT(package, for: currentRuntime)
                                    }.disabled(store.setupBusy || package.folder.standardizedFileURL.path == currentPackagePath)
                                } else {
                                    Button(asset.verifiedDownload ? "Download & apply" : "Install legacy release…") {
                                        if asset.verifiedDownload { store.installDXMT(asset, for: currentRuntime) }
                                        else { uncheckedAsset = asset }
                                    }.disabled(store.setupBusy)
                                }
                            }.padding(10).rumGlassSurface(cornerRadius: 12)
                        }
                        if loading { ProgressView("Loading older releases…") }
                        if nextPage != nil { Button("Load older releases") { Task { await load(reset: false) } }.disabled(loading || store.setupBusy) }
                    }
                }.frame(height: 225)
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red); Button("Retry") { Task { await load() } }.disabled(loading) }
            if store.setupBusy {
                VStack(alignment: .leading, spacing: 7) {
                    Text(store.setupMessage).font(.callout)
                    if let progress = store.setupProgress { ProgressView(value: progress) } else { ProgressView().controlSize(.small) }
                }
            }
            if !store.setupBusy, let error = store.error { Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                Button("Refresh releases") { Task { await load() } }.disabled(loading || store.setupBusy)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).disabled(store.setupBusy)
            }
        }.padding(28).frame(width: 700)
            .task { installed = EngineInstaller.installedDXMTPackages(for: currentRuntime); await load() }
            .onChange(of: store.setupBusy) { _, busy in
                if !busy { installed = EngineInstaller.installedDXMTPackages(for: currentRuntime) }
            }
            .interactiveDismissDisabled(store.setupBusy)
            .confirmationDialog("Install DXMT without a publisher checksum?", isPresented: Binding(get: { uncheckedAsset != nil }, set: { if !$0 { uncheckedAsset = nil } }), titleVisibility: .visible) {
                if let asset = uncheckedAsset {
                    Button("Install from 3Shain") { store.installDXMT(asset, for: currentRuntime, allowUnverified: true); uncheckedAsset = nil }
                }
                Button("Cancel", role: .cancel) { uncheckedAsset = nil }
            } message: {
                Text("This archive comes from 3Shain's HTTPS release page, but has no publisher checksum. Spiced-Rum records its local checksum and validates the Wine builtin layout, but cannot authenticate the archive against a publisher checksum. Install only if you trust this release.")
            }
            .confirmationDialog("Remove this DXMT version?", isPresented: Binding(get: { packagePendingRemoval != nil }, set: { if !$0 { packagePendingRemoval = nil } }), titleVisibility: .visible) {
                if let package = packagePendingRemoval {
                    Button("Remove DXMT version", role: .destructive) {
                        if store.removeDXMTPackage(package, for: currentRuntime) {
                            installed = EngineInstaller.installedDXMTPackages(for: currentRuntime)
                        }
                        packagePendingRemoval = nil
                    }
                }
                Button("Cancel", role: .cancel) { packagePendingRemoval = nil }
            } message: {
                Text("Spiced-Rum removes only this downloaded DXMT version. Engines, shotglasses, and apps stay in place. A version selected by an engine or saved in an engine backup cannot be deleted.")
            }
    }

    private func load(reset: Bool = true) async {
        let page = reset ? 1 : (nextPage ?? 1)
        if reset { generation = UUID(); assets = []; nextPage = nil }
        let requestGeneration = generation
        loading = true; error = nil
        do {
            let result = try await EngineInstaller.dxmtReleases(page: page)
            guard requestGeneration == generation, !Task.isCancelled else { return }
            var seen = Set(assets.map(\.id))
            assets.append(contentsOf: result.assets.filter { seen.insert($0.id).inserted })
            nextPage = result.nextPage
        } catch {
            guard requestGeneration == generation, !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
        loading = false
    }
}
