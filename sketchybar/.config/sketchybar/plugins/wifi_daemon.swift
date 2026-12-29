#!/usr/bin/env swift
// Persistent, event-driven CoreWLAN daemon for SketchyBar's Wi-Fi item and popup.
// NOTE: Must be executed via `swift wifi_daemon.swift` rather than compiled into an
// ad-hoc binary with `swiftc`, because macOS CoreWLAN redacts `CWNetwork.ssid` to `nil`
// for binaries lacking Apple's `swift-frontend` signature/entitlements.

import Foundation
import CoreWLAN
import SystemConfiguration
import Darwin

// MARK: - Constants & Paths

let parentItem = "wifi"
let wifiDev = "en0"
let poolSize = 15
let rowWidth = 240
let maxBarChars = 20

let lockPath = "/tmp/sketchybar_wifi_daemon.lock"
let pidPath = "/tmp/sketchybar_wifi_daemon.pid"
let pipePath = "/tmp/sketchybar_wifi_daemon.pipe"
let openTrackerPath = "/tmp/sketchybar_rift_popup_open"
let barStatePath = "/tmp/sketchybar_wifi_bar_state"

let homeDir = NSHomeDirectory()
let env = ProcessInfo.processInfo.environment
let configDir = env["CONFIG_DIR"] ?? "\(homeDir)/.config/sketchybar"
let pluginDir = "\(configDir)/plugins"
let themeFile = "\(homeDir)/.config/theme/sketchybar.sh"
let sketchybarBin = FileManager.default.isExecutableFile(atPath: "\(homeDir)/.local/bin/sketchybar")
    ? "\(homeDir)/.local/bin/sketchybar"
    : (FileManager.default.isExecutableFile(atPath: "/opt/homebrew/bin/sketchybar")
        ? "/opt/homebrew/bin/sketchybar"
        : "/usr/local/bin/sketchybar")

// MARK: - Single-instance lock

let lockFd = open(lockPath, O_CREAT | O_RDWR, 0o600)
if lockFd < 0 {
    exit(1)
}
if flock(lockFd, LOCK_EX | LOCK_NB) != 0 {
    // Another instance is already running.
    close(lockFd)
    exit(0)
}
try? "\(getpid())\n".write(toFile: pidPath, atomically: true, encoding: .utf8)

// MARK: - Data Models

struct ThemeColors {
    var text = "0xffcdd6f4"
    var subtext = "0xffa6adc8"
    var surface = "0xff313244"
    var overlay = "0xff45475a"
    var transparent = "0x00000000"
    var green = "0xffa6e3a1"
    var red = "0xfff38ba8"
    var yellow = "0xfff9e2af"
    var mauve = "0xffcba6f7"
    var sapphire = "0xff74c7ec"
    var rosewater = "0xfff5e0dc"
    var lavender = "0xffb4befe"
    var blue = "0xff89b4fa"

    private var lastMtime: Date?

    mutating func reload(force: Bool = false) {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: themeFile) else { return }
        let mtime = attrs[.modificationDate] as? Date
        if !force, let m = mtime, m == lastMtime { return }
        guard let content = try? String(contentsOfFile: themeFile, encoding: .utf8) else { return }
        lastMtime = mtime

        var map: [String: String] = [:]
        for rawLine in content.components(separatedBy: .newlines) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("export ") {
                line = String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces)
            }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eq]).trimmingCharacters(in: .whitespaces)
            var val = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if let commentIdx = val.firstIndex(of: "#") {
                val = String(val[..<commentIdx]).trimmingCharacters(in: .whitespaces)
            }
            if (val.hasPrefix("\"") && val.hasSuffix("\"")) || (val.hasPrefix("'") && val.hasSuffix("'")) {
                if val.count >= 2 {
                    val = String(val.dropFirst().dropLast())
                }
            }
            if !key.isEmpty && !val.isEmpty {
                map[key] = val
            }
        }

        if let v = map["TEXT_COLOR"] { text = v }
        if let v = map["SUBTEXT_COLOR"] { subtext = v }
        if let v = map["SURFACE_COLOR"] { surface = v }
        if let v = map["OVERLAY_COLOR"] { overlay = v }
        if let v = map["TRANSPARENT"] { transparent = v }
        if let v = map["GREEN"] { green = v }
        if let v = map["RED"] { red = v }
        if let v = map["YELLOW"] { yellow = v }
        if let v = map["MAUVE"] { mauve = v }
        if let v = map["SAPPHIRE"] { sapphire = v }
        if let v = map["ROSEWATER"] { rosewater = v }
        if let v = map["LAVENDER"] { lavender = v }
        if let v = map["BLUE"] { blue = v }
    }
}

struct ScannedNetwork {
    let ssid: String
    let rssi: Int
    let isOpen: Bool
}

struct PopupRow {
    let icon: String
    let iconColor: String
    let label: String
    let labelColor: String
    let clickScript: String
    let isActive: Bool
}

// MARK: - Subprocess helpers

@discardableResult
func runCommand(_ path: String, _ args: [String], capture: Bool = false) -> (status: Int32, output: String) {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: path)
    proc.arguments = args
    let outPipe = Pipe()
    if capture {
        proc.standardOutput = outPipe
        proc.standardError = outPipe
    } else {
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
    }
    do {
        try proc.run()
        var data = Data()
        if capture {
            data = outPipe.fileHandleForReading.readDataToEndOfFile()
        }
        proc.waitUntilExit()
        let out = capture ? (String(data: data, encoding: .utf8) ?? "") : ""
        return (proc.terminationStatus, out)
    } catch {
        return (-1, "")
    }
}

func runSketchybar(_ args: [String]) {
    guard !args.isEmpty else { return }
    _ = runCommand(sketchybarBin, args, capture: false)
}

func shellSingleQuote(_ s: String) -> String {
    return "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

func truncate(_ s: String, maxLen: Int, suffix: String = "…") -> String {
    if s.count <= maxLen { return s }
    let keep = max(0, maxLen - suffix.count)
    return String(s.prefix(keep)) + suffix
}

func signalIcon(rssi: Int) -> String {
    if rssi >= -55 { return "󰤨" }
    if rssi >= -67 { return "󰤥" }
    if rssi >= -77 { return "󰤢" }
    return "󰤟"
}

func queryCurrentSSID() -> String {
    let res = runCommand("/usr/sbin/ipconfig", ["getsummary", wifiDev], capture: true)
    guard res.status == 0 else { return "" }
    for line in res.output.components(separatedBy: .newlines) {
        if let range = line.range(of: "  SSID : ") {
            let ssid = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !ssid.isEmpty { return ssid }
        }
    }
    return ""
}

func queryIsVPN() -> Bool {
    let res = runCommand("/usr/sbin/scutil", ["--nc", "list"], capture: true)
    guard res.status == 0 else { return false }
    return res.output.contains("Connected")
}

func promptPasswordDialog(ssid: String) -> String? {
    let script = """
    on run argv
        set ssid to item 1 of argv
        tell application "System Events"
            set dlg to display dialog ("Enter password for Wi-Fi network \\"" & ssid & "\\":") default answer "" with title "Wi-Fi Network" with hidden answer buttons {"Cancel", "Connect"} default button "Connect"
            return text returned of dlg
        end tell
    end run
    """
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    proc.arguments = ["-", ssid]
    let inPipe = Pipe()
    let outPipe = Pipe()
    proc.standardInput = inPipe
    proc.standardOutput = outPipe
    proc.standardError = FileHandle.nullDevice
    do {
        try proc.run()
        if let data = script.data(using: .utf8) {
            inPipe.fileHandleForWriting.write(data)
        }
        inPipe.fileHandleForWriting.closeFile()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else { return nil }
        let pass = (String(data: outData, encoding: .utf8) ?? "").trimmingCharacters(in: .newlines)
        return pass.isEmpty ? nil : pass
    } catch {
        return nil
    }
}

func findSketchybarPid() -> pid_t {
    let cliArgs = CommandLine.arguments
    if let idx = cliArgs.firstIndex(of: "--sketchybar-pid"), idx + 1 < cliArgs.count,
       let pid = Int32(cliArgs[idx + 1]), pid > 0 {
        return pid
    }
    let res = runCommand("/usr/bin/pgrep", ["-x", "sketchybar"], capture: true)
    if res.status == 0 {
        for line in res.output.components(separatedBy: .newlines) {
            if let pid = Int32(line.trimmingCharacters(in: .whitespaces)), pid > 0 {
                return pid
            }
        }
    }
    return 0
}

// MARK: - Daemon

final class WifiDaemon: NSObject, CWEventDelegate {
    private let client = CWWiFiClient.shared()
    private var colors = ThemeColors()

    private let scanQueue = DispatchQueue(label: "com.sketchybar.wifi.scan", qos: .userInitiated)
    private let queryQueue = DispatchQueue(label: "com.sketchybar.wifi.query", qos: .userInitiated)
    private let actionQueue = DispatchQueue(label: "com.sketchybar.wifi.action", qos: .userInitiated)

    // State (main thread only)
    private var powerOn = true
    private var currentSSID = ""
    private var isVPN = false
    private var preferredSSIDs: Set<String> = []
    private var cachedNetworks: [ScannedNetwork] = []
    private var activeScanNetworks: [ScannedNetwork] = []
    private var cwNetworksBySSID: [String: CWNetwork] = [:]
    private var isScanning = false
    private var lastScanFinished: Date?
    private var scheduledScanWork: DispatchWorkItem?
    private var connectingSSID: String?

    private var popupOpen = false
    private var scrollOffset = 0
    private var pendingScrollDelta = 0
    private var scrollWork: DispatchWorkItem?
    private var hoverGen: UInt64 = 0
    private var hoveredItem: String?
    private var hoveredItems: Set<String> = []
    private var hideWork: DispatchWorkItem?

    private var lastBarSig = ""
    private var lastPopupSig = ""
    private var lastLinkQualityUpdate = Date.distantPast
    private var lastRows: [PopupRow] = []

    // IPC & OS sources
    private var pipeFd: Int32 = -1
    private var pipeSource: DispatchSourceRead?
    private var pipeBuffer = Data()
    private var sigTermSource: DispatchSourceSignal?
    private var sigIntSource: DispatchSourceSignal?
    private var sbWatchSource: DispatchSourceProcess?
    private var dynamicStore: SCDynamicStore?

    override init() {
        super.init()
        colors.reload(force: true)
    }

    func start() {
        setupSignalHandlers()
        setupSketchybarWatcher()
        setupIPC()
        setupCoreWLAN()
        setupDynamicStore()

        // Initial synchronous hydrate from in-process CoreWLAN + fast CLI calls
        refreshPreferredAndCache()
        powerOn = client.interface(withName: wifiDev)?.powerOn() ?? client.interface()?.powerOn() ?? true
        currentSSID = queryCurrentSSID()
        isVPN = queryIsVPN()
        renderAll(force: true)

        // Warm active scan gently in background if cache is empty
        if powerOn && cachedNetworks.isEmpty {
            triggerActiveScan(force: true)
        }
    }

    func cleanup() {
        pipeSource?.cancel()
        if pipeFd >= 0 { close(pipeFd); pipeFd = -1 }
        unlink(pipePath)
        unlink(pidPath)
    }

    // MARK: - Lifecycle

    private func setupSignalHandlers() {
        signal(SIGTERM, SIG_IGN)
        signal(SIGINT, SIG_IGN)

        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler { [weak self] in
            self?.cleanup()
            exit(0)
        }
        term.resume()
        sigTermSource = term

        let intr = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        intr.setEventHandler { [weak self] in
            self?.cleanup()
            exit(0)
        }
        intr.resume()
        sigIntSource = intr
    }

    private func setupSketchybarWatcher() {
        let sbPid = findSketchybarPid()
        guard sbPid > 0 else { return }
        let src = DispatchSource.makeProcessSource(identifier: sbPid, eventMask: .exit, queue: .main)
        src.setEventHandler { [weak self] in
            self?.cleanup()
            exit(0)
        }
        src.resume()
        sbWatchSource = src
        // Guard against race where SketchyBar exited before attaching source
        if kill(sbPid, 0) != 0 && errno == ESRCH {
            cleanup()
            exit(0)
        }
    }

    // MARK: - IPC FIFO

    private func setupIPC() {
        unlink(pipePath)
        if mkfifo(pipePath, 0o600) != 0 && errno != EEXIST {
            return
        }
        chmod(pipePath, 0o600)
        // Open O_RDWR so we never receive EOF when writers close.
        pipeFd = open(pipePath, O_RDWR | O_NONBLOCK)
        guard pipeFd >= 0 else { return }

        let src = DispatchSource.makeReadSource(fileDescriptor: pipeFd, queue: .main)
        src.setEventHandler { [weak self] in
            self?.drainPipe()
        }
        src.resume()
        pipeSource = src
    }

    private func drainPipe() {
        guard pipeFd >= 0 else { return }
        var buf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = read(pipeFd, &buf, buf.count)
            if n > 0 {
                pipeBuffer.append(contentsOf: buf[0..<n])
            } else {
                break
            }
        }
        while let nl = pipeBuffer.firstIndex(of: 0x0A) {
            let lineData = pipeBuffer.subdata(in: 0..<nl)
            pipeBuffer.removeSubrange(0...nl)
            if let line = String(data: lineData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !line.isEmpty {
                handleCommand(line)
            }
        }
    }

    // MARK: - CoreWLAN & SCDynamicStore

    private func setupCoreWLAN() {
        client.delegate = self
        let events: [CWEventType] = [
            .powerDidChange,
            .ssidDidChange,
            .linkDidChange,
            .linkQualityDidChange,
            .scanCacheUpdated
        ]
        for ev in events {
            try? client.startMonitoringEvent(with: ev)
        }
    }

    private func setupDynamicStore() {
        var ctx = SCDynamicStoreContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let callback: SCDynamicStoreCallBack = { _, _, info in
            guard let info = info else { return }
            let daemon = Unmanaged<WifiDaemon>.fromOpaque(info).takeUnretainedValue()
            DispatchQueue.main.async {
                daemon.refreshDynamicState()
            }
        }
        guard let store = SCDynamicStoreCreate(nil, "com.sketchybar.wifi_daemon" as CFString, callback, &ctx) else {
            return
        }
        let keys = [
            "State:/Network/Global/IPv4" as CFString,
            "State:/Network/Global/DNS" as CFString
        ] as CFArray
        let patterns = [
            "State:/Network/Service/.*/PPP" as CFString,
            "State:/Network/Interface/\(wifiDev)/Link" as CFString
        ] as CFArray
        SCDynamicStoreSetNotificationKeys(store, keys, patterns)
        if let rlSrc = SCDynamicStoreCreateRunLoopSource(nil, store, 0) {
            CFRunLoopAddSource(CFRunLoopGetMain(), rlSrc, .defaultMode)
        }
        dynamicStore = store
    }

    // MARK: - CWEventDelegate

    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.powerOn = self.client.interface(withName: wifiDev)?.powerOn()
                ?? self.client.interface()?.powerOn()
                ?? false
            if !self.powerOn {
                self.currentSSID = ""
                self.connectingSSID = nil
                self.activeScanNetworks = []
                self.cachedNetworks = []
                self.cwNetworksBySSID.removeAll()
                self.renderAll()
            } else {
                self.refreshPreferredAndCache()
                self.refreshDynamicState()
                if self.popupOpen {
                    self.triggerActiveScan(force: true)
                }
            }
        }
    }

    func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        DispatchQueue.main.async { [weak self] in
            self?.refreshDynamicState()
        }
    }

    func linkDidChangeForWiFiInterface(withName interfaceName: String) {
        DispatchQueue.main.async { [weak self] in
            self?.refreshDynamicState()
        }
    }

    func linkQualityDidChangeForWiFiInterface(withName interfaceName: String, rssi: Int, transmitRate: Double) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let now = Date()
            guard now.timeIntervalSince(self.lastLinkQualityUpdate) >= 2.0 else { return }
            self.lastLinkQualityUpdate = now
            self.refreshPreferredAndCache()
            self.renderPopup()
        }
    }

    func scanCacheUpdatedForWiFiInterface(withName interfaceName: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.refreshPreferredAndCache()
            self.renderPopup()
        }
    }

    // MARK: - State Refresh

    private func refreshDynamicState() {
        queryQueue.async { [weak self] in
            let ssid = queryCurrentSSID()
            let vpn = queryIsVPN()
            DispatchQueue.main.async {
                guard let self = self else { return }
                let iface = self.client.interface(withName: wifiDev) ?? self.client.interface()
                self.powerOn = iface?.powerOn() ?? (!ssid.isEmpty)
                let changed = (ssid != self.currentSSID) || (vpn != self.isVPN)
                self.currentSSID = ssid
                self.isVPN = vpn
                if !ssid.isEmpty && self.connectingSSID == ssid {
                    self.connectingSSID = nil
                }
                if changed || self.popupOpen {
                    self.refreshPreferredAndCache()
                    self.renderAll()
                }
            }
        }
    }

    private func refreshPreferredAndCache() {
        guard let iface = client.interface(withName: wifiDev) ?? client.interface() else { return }
        powerOn = iface.powerOn()
        if let profiles = iface.configuration()?.networkProfiles.array as? [CWNetworkProfile] {
            preferredSSIDs = Set(profiles.compactMap { $0.ssid }.filter { !$0.isEmpty })
        }
        if let nets = iface.cachedScanResults() {
            cachedNetworks = normalizeNetworks(nets)
        }
    }

    private func normalizeNetworks(_ nets: Set<CWNetwork>) -> [ScannedNetwork] {
        var best: [String: (Int, Bool)] = [:]
        for n in nets {
            guard let s = n.ssid, !s.isEmpty else { continue }
            let r = n.rssiValue
            if let existing = cwNetworksBySSID[s] {
                if r > existing.rssiValue { cwNetworksBySSID[s] = n }
            } else {
                cwNetworksBySSID[s] = n
            }
            guard r >= -86 && r < 0 else { continue }
            let o = n.supportsSecurity(.none)
            if best[s] == nil || r > best[s]!.0 {
                best[s] = (r, o)
            }
        }
        return best.map { ScannedNetwork(ssid: $0.key, rssi: $0.value.0, isOpen: $0.value.1) }
            .sorted { $0.rssi > $1.rssi }
    }

    private func mergedNetworks() -> [ScannedNetwork] {
        var best: [String: ScannedNetwork] = [:]
        for n in cachedNetworks {
            if let existing = best[n.ssid] {
                if n.rssi > existing.rssi { best[n.ssid] = n }
            } else {
                best[n.ssid] = n
            }
        }
        for n in activeScanNetworks {
            if let existing = best[n.ssid] {
                if n.rssi > existing.rssi { best[n.ssid] = n }
            } else {
                best[n.ssid] = n
            }
        }
        return best.values.sorted { $0.rssi > $1.rssi }
    }

    // MARK: - Active Background Scan

    private func triggerActiveScan(force: Bool = false) {
        guard powerOn else { return }
        if isScanning { return }
        if !force, let last = lastScanFinished, Date().timeIntervalSince(last) < 3.0 {
            return
        }
        isScanning = true
        renderPopup()
        scanQueue.async { [weak self] in
            let iface = CWWiFiClient.shared().interface(withName: wifiDev) ?? CWWiFiClient.shared().interface()
            let nets = try? iface?.scanForNetworks(withName: nil)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isScanning = false
                self.lastScanFinished = Date()
                if let nets = nets {
                    self.activeScanNetworks = self.normalizeNetworks(nets)
                }
                self.refreshPreferredAndCache()
                self.renderPopup()
                self.scheduleNextScanIfOpen()
            }
        }
    }

    private func scheduleNextScanIfOpen() {
        scheduledScanWork?.cancel()
        guard popupOpen && powerOn else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.popupOpen && self.powerOn else { return }
            self.triggerActiveScan(force: true)
        }
        scheduledScanWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: work)
    }

    // MARK: - Rendering

    private func renderAll(force: Bool = false) {
        if force {
            lastBarSig = ""
            lastPopupSig = ""
        }
        renderBar()
        renderPopup()
    }

    private func renderBar() {
        colors.reload()
        let stateStr = "\(isVPN ? 1 : 0)|\(currentSSID)"
        try? stateStr.write(toFile: barStatePath, atomically: true, encoding: .utf8)

        let icon: String
        let iconColor: String
        let drawLabel: Bool
        let iconPadRight: String
        let label = truncate(currentSSID, maxLen: maxBarChars, suffix: "...")

        if isVPN && currentSSID.contains("iPhone") {
            icon = "󰴳"
            iconColor = colors.green
            drawLabel = true
            iconPadRight = "4"
        } else if isVPN && !currentSSID.isEmpty {
            icon = "󰤪"
            iconColor = colors.green
            drawLabel = true
            iconPadRight = "4"
        } else if currentSSID.contains("iPhone") {
            icon = "󰌹"
            iconColor = colors.rosewater
            drawLabel = true
            iconPadRight = "4"
        } else if !currentSSID.isEmpty {
            icon = "󰤨"
            iconColor = colors.mauve
            drawLabel = true
            iconPadRight = "4"
        } else {
            icon = "󰤮"
            iconColor = colors.red
            drawLabel = false
            iconPadRight = "3"
        }

        var args: [String] = [
            "--set", parentItem,
            "icon=\(icon)",
            "icon.color=\(iconColor)",
            "icon.padding_right=\(iconPadRight)",
            "label.drawing=\(drawLabel ? "on" : "off")"
        ]
        if drawLabel {
            args.append("label=\(label)")
        }

        let sig = args.joined(separator: "\u{1f}")
        guard sig != lastBarSig else { return }
        lastBarSig = sig
        runSketchybar(args)
    }

    private func buildRows() -> [PopupRow] {
        colors.reload()
        guard powerOn else {
            return [
                PopupRow(
                    icon: "󰤮",
                    iconColor: colors.red,
                    label: "Wi-Fi is Off (click to turn on)",
                    labelColor: colors.text,
                    clickScript: "\(pluginDir)/click_wifi.sh toggle_power",
                    isActive: false
                )
            ]
        }

        var activeRows: [PopupRow] = []
        var savedRows: [PopupRow] = []
        var otherRows: [PopupRow] = []

        if !currentSSID.isEmpty {
            let safe = shellSingleQuote(currentSSID)
            let disp = truncate(currentSSID, maxLen: 26)
            activeRows.append(PopupRow(
                icon: "󰤨",
                iconColor: colors.green,
                label: disp,
                labelColor: colors.text,
                clickScript: "\(pluginDir)/click_wifi.sh connect \(safe) 1 0",
                isActive: true
            ))
        }

        for net in mergedNetworks() {
            if net.ssid == currentSSID { continue }
            let isSaved = preferredSSIDs.contains(net.ssid)
            let isConnecting = (connectingSSID == net.ssid)
            let safe = shellSingleQuote(net.ssid)
            let openFlag = net.isOpen ? "1" : "0"
            let icon = signalIcon(rssi: net.rssi)

            if isSaved {
                let rawLabel = isConnecting ? "\(net.ssid) (Connecting…)" : "\(net.ssid) (Saved)"
                let disp = truncate(rawLabel, maxLen: 26)
                savedRows.append(PopupRow(
                    icon: icon,
                    iconColor: isConnecting ? colors.yellow : colors.sapphire,
                    label: disp,
                    labelColor: colors.text,
                    clickScript: "\(pluginDir)/click_wifi.sh connect \(safe) 1 \(openFlag)",
                    isActive: false
                ))
            } else {
                let rawLabel = isConnecting ? "\(net.ssid) (Connecting…)" : net.ssid
                var disp = truncate(rawLabel, maxLen: isConnecting ? 26 : 23)
                if !isConnecting && !net.isOpen {
                    disp += "  "
                }
                otherRows.append(PopupRow(
                    icon: icon,
                    iconColor: isConnecting ? colors.yellow : colors.subtext,
                    label: disp,
                    labelColor: isConnecting ? colors.text : colors.subtext,
                    clickScript: "\(pluginDir)/click_wifi.sh connect \(safe) 0 \(openFlag)",
                    isActive: false
                ))
            }
        }

        return activeRows + savedRows + otherRows
    }

    private func renderPopup() {
        let rows = buildRows()
        lastRows = rows
        let total = rows.count

        let maxOffset = max(0, total - poolSize)
        if scrollOffset > maxOffset { scrollOffset = maxOffset }
        if scrollOffset < 0 { scrollOffset = 0 }

        var args: [String] = []
        var poolI = 0
        var idx = scrollOffset

        while idx < total && poolI < poolSize {
            let row = rows[idx]
            let child = "\(parentItem).pool.\(poolI)"
            args.append(contentsOf: [
                "--set", child,
                "drawing=on",
                "width=\(rowWidth)",
                "icon=\(row.icon)",
                "icon.color=\(row.iconColor)",
                "label=\(row.label)",
                "label.color=\(row.labelColor)",
                "click_script=\(row.clickScript) '\(child)'"
            ])
            poolI += 1
            idx += 1
        }

        if powerOn && isScanning && poolI < poolSize {
            let child = "\(parentItem).pool.\(poolI)"
            args.append(contentsOf: [
                "--set", child,
                "drawing=on",
                "width=\(rowWidth)",
                "icon=󰑐",
                "icon.color=\(colors.sapphire)",
                "label=Scanning networks…",
                "label.color=\(colors.subtext)",
                "click_script="
            ])
            poolI += 1
        }

        if powerOn && total > poolSize {
            let startN = scrollOffset + 1
            let endN = min(total, scrollOffset + poolI)
            args.append(contentsOf: ["--set", "\(parentItem).settings", "label=Wi-Fi Settings… (\(startN)–\(endN)/\(total) ↕)"])
        } else {
            args.append(contentsOf: ["--set", "\(parentItem).settings", "label=Open Wi-Fi Settings…"])
        }

        while poolI < poolSize {
            args.append(contentsOf: ["--set", "\(parentItem).pool.\(poolI)", "drawing=off"])
            poolI += 1
        }

        let sig = args.joined(separator: "\u{1f}")
        guard sig != lastPopupSig else { return }
        lastPopupSig = sig
        runSketchybar(args)
    }

    // MARK: - Command Dispatch

    private func readOpenTracker() -> String {
        return (try? String(contentsOfFile: openTrackerPath, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func handleCommand(_ line: String) {
        let parts = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard let cmd = parts.first else { return }

        switch cmd {
        case "show":
            handleShow()
        case "hide":
            handleHide()
        case "hover_enter":
            hoverGen &+= 1
            hideWork?.cancel()
            hideWork = nil
            let item = parts.count > 1 ? parts[1] : ""
            if !item.isEmpty {
                hoveredItems.insert(item)
                if isHoverableRow(item) {
                    hoveredItems.remove(parentItem)
                }
            }
            handleRowHoverEnter(item)
        case "hover_exit":
            let item = parts.count > 1 ? parts[1] : ""
            if !item.isEmpty {
                hoveredItems.remove(item)
            }
            handleRowHoverExit(item)
            if hoveredItems.isEmpty {
                scheduleHide()
            }
        case "scroll":
            let delta = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
            handleScroll(delta: delta)
        case "toggle_power":
            handleTogglePower()
        case "connect":
            guard parts.count >= 2,
                  let ssidData = Data(base64Encoded: parts[1]),
                  let ssid = String(data: ssidData, encoding: .utf8),
                  !ssid.isEmpty else { return }
            let isSaved = parts.count > 2 ? (parts[2] == "1") : false
            let isOpen = parts.count > 3 ? (parts[3] == "1") : false
            let rowItem = parts.count > 4 ? parts[4] : ""
            handleConnect(ssid: ssid, isSaved: isSaved, isOpen: isOpen, rowItem: rowItem)
        case "theme":
            colors.reload(force: true)
            renderAll(force: true)
        case "refresh":
            refreshPreferredAndCache()
            refreshDynamicState()
        default:
            break
        }
    }

    private func handleShow() {
        hoverGen &+= 1
        hideWork?.cancel()
        hideWork = nil

        let prevOpen = readOpenTracker()
        if prevOpen == parentItem && popupOpen {
            return
        }

        popupOpen = true
        scrollOffset = 0
        hoveredItems = [parentItem]
        try? parentItem.write(toFile: openTrackerPath, atomically: true, encoding: .utf8)

        // Ensure rows are up-to-date from fast in-process cache before showing
        refreshPreferredAndCache()
        renderPopup()

        var openArgs: [String] = []
        if !prevOpen.isEmpty && prevOpen != parentItem && prevOpen != "bluetooth" {
            openArgs.append(contentsOf: ["--set", prevOpen, "popup.drawing=off"])
        }
        openArgs.append(contentsOf: [
            "--set", "bluetooth", "popup.drawing=off",
            "--set", parentItem, "popup.y_offset=0", "popup.drawing=on",
            "--animate", "tanh", "8",
            "--set", parentItem, "popup.y_offset=5"
        ])
        runSketchybar(openArgs)

        if prevOpen == "bluetooth" {
            actionQueue.async {
                _ = runCommand("\(pluginDir)/click_bluetooth.sh", ["hide"], capture: false)
            }
        }

        refreshDynamicState()
        triggerActiveScan(force: false)
    }

    private func handleHide() {
        hideWork?.cancel()
        hideWork = nil
        scheduledScanWork?.cancel()
        scheduledScanWork = nil
        scrollWork?.cancel()
        scrollWork = nil
        pendingScrollDelta = 0
        popupOpen = false
        scrollOffset = 0
        hoveredItems.removeAll()

        if readOpenTracker() == parentItem {
            unlink(openTrackerPath)
        }
        var args = ["--set", parentItem, "popup.drawing=off"]
        if let h = hoveredItem {
            args.append(contentsOf: ["--set", h, "background.color=\(colors.transparent)"])
            hoveredItem = nil
        }
        runSketchybar(args)
    }

    private func isHoverableRow(_ item: String) -> Bool {
        return item == "\(parentItem).settings" || item.hasPrefix("\(parentItem).pool.")
    }

    private func handleRowHoverEnter(_ item: String) {
        guard isHoverableRow(item) else { return }
        if hoveredItem == item { return }
        colors.reload()
        var args: [String] = ["--animate", "tanh", "8"]
        if let prev = hoveredItem, prev != item {
            args.append(contentsOf: ["--set", prev, "background.color=\(colors.transparent)"])
        }
        args.append(contentsOf: ["--set", item, "background.color=\(colors.surface)"])
        hoveredItem = item
        runSketchybar(args)
    }

    private func handleRowHoverExit(_ item: String) {
        guard isHoverableRow(item), hoveredItem == item else { return }
        hoveredItem = nil
        runSketchybar([
            "--animate", "tanh", "8",
            "--set", item, "background.color=\(colors.transparent)"
        ])
    }

    private func scheduleHide() {
        let seen = hoverGen
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            if self.hoverGen == seen && self.hoveredItems.isEmpty {
                self.handleHide()
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func handleScroll(delta: Int) {
        hoverGen &+= 1
        hideWork?.cancel()
        hideWork = nil
        guard popupOpen && readOpenTracker() == parentItem else { return }
        guard delta != 0 else { return }

        pendingScrollDelta += delta
        if scrollWork != nil { return }

        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.scrollWork = nil
            let d = self.pendingScrollDelta
            self.pendingScrollDelta = 0
            guard d != 0 else { return }

            if d < 0 {
                let step = min(3, max(1, -d))
                self.scrollOffset += step
            } else {
                let step = min(3, max(1, d))
                self.scrollOffset = max(0, self.scrollOffset - step)
            }
            self.renderPopup()
        }
        scrollWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: work)
    }

    private func handleTogglePower() {
        handleHide()
        let turnOff = powerOn
        powerOn = !turnOff
        if turnOff {
            currentSSID = ""
            connectingSSID = nil
            activeScanNetworks = []
            cachedNetworks = []
            cwNetworksBySSID.removeAll()
        }
        renderAll()

        actionQueue.async { [weak self] in
            _ = runCommand("/usr/sbin/networksetup", ["-setairportpower", wifiDev, turnOff ? "off" : "on"], capture: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self?.refreshPreferredAndCache()
                self?.refreshDynamicState()
            }
        }
    }

    private func handleConnect(ssid: String, isSaved: Bool, isOpen: Bool, rowItem: String) {
        if ssid == currentSSID {
            handleHide()
            powerOn = false
            currentSSID = ""
            connectingSSID = nil
            renderAll()
            actionQueue.async {
                _ = runCommand("/usr/sbin/networksetup", ["-setairportpower", wifiDev, "off"], capture: false)
            }
            return
        }

        connectingSSID = ssid
        renderPopup()
        if !rowItem.isEmpty {
            runSketchybar(["--set", rowItem, "icon.color=\(colors.yellow)"])
        }

        let cachedNet = cwNetworksBySSID[ssid]

        actionQueue.async { [weak self] in
            let iface = CWWiFiClient.shared().interface(withName: wifiDev) ?? CWWiFiClient.shared().interface()
            var targetNet: CWNetwork? = cachedNet

            if isSaved || isOpen {
                if targetNet == nil {
                    targetNet = (try? iface?.scanForNetworks(withName: ssid))?
                        .max(by: { $0.rssiValue < $1.rssiValue })
                }

                var invalidPassword = false
                if let net = targetNet, let iface = iface {
                    do {
                        try iface.associate(to: net, password: nil)
                        DispatchQueue.main.async {
                            self?.connectingSSID = nil
                            self?.handleHide()
                            self?.refreshDynamicState()
                        }
                        return
                    } catch {
                        let code = (error as NSError).code
                        // kCWInvalidPasswordErr = -3906, kCWAuthenticationTimeoutErr = -3924
                        if code == -3906 {
                            invalidPassword = true
                        }
                    }
                }

                if queryCurrentSSID() == ssid {
                    DispatchQueue.main.async {
                        self?.connectingSSID = nil
                        self?.handleHide()
                        self?.refreshDynamicState()
                    }
                    return
                }

                let res = runCommand("/usr/sbin/networksetup", ["-setairportnetwork", wifiDev, ssid], capture: true)
                let lower = res.output.lowercased()
                let failed = lower.contains("failed to join") || lower.contains("could not find network") || lower.contains("error:")
                if !failed || queryCurrentSSID() == ssid {
                    DispatchQueue.main.async {
                        self?.connectingSSID = nil
                        self?.handleHide()
                        self?.refreshDynamicState()
                    }
                    return
                }

                // Never falsely prompt for a password on saved networks unless CoreWLAN
                // explicitly reported an invalid password (-3906).
                if isSaved && !invalidPassword {
                    DispatchQueue.main.async {
                        self?.connectingSSID = nil
                        self?.handleHide()
                        self?.renderPopup()
                    }
                    return
                }
            }

            DispatchQueue.main.async {
                self?.handleHide()
            }
            if let pass = promptPasswordDialog(ssid: ssid) {
                var connected = false
                if let net = targetNet, let iface = iface {
                    if (try? iface.associate(to: net, password: pass)) != nil {
                        connected = true
                    }
                }
                if !connected {
                    _ = runCommand("/usr/sbin/networksetup", ["-setairportnetwork", wifiDev, ssid, pass], capture: false)
                }
            }
            DispatchQueue.main.async {
                self?.connectingSSID = nil
                self?.refreshDynamicState()
            }
        }
    }
}

// MARK: - Main

let daemon = WifiDaemon()
daemon.start()
RunLoop.main.run()
