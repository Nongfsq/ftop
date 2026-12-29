import AppKit
import FtopCore
import FtopSensors
import FtopUI
import SwiftUI
import os

let log = Logger(subsystem: "dev.ftop", category: "lifecycle")

/// A panel that never takes focus from the app you are working in but still accepts
/// clicks, drags, and edge resizing.
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private enum SamplingMode { case off, menuBarOnly, full }
    /// Which edges stay put when the window snaps to its layout.
    private struct Anchor {
        var right: Bool
        var top: Bool
    }

    private let model = PanelModel()
    private let sampler = SystemSampler()
    private let updater = Updater()
    private var updateTimer: Timer?
    private var panel: FloatingPanel!
    private var statusItem: NSStatusItem?
    private var configWatcher: DispatchSourceFileSystemObject?
    private var snapWork: DispatchWorkItem?
    private var samplingMode = SamplingMode.off
    private var resizeStart: NSRect?
    /// True while ftop itself resizes the panel, from its band or the ring around it (`resize(from:)`).
    private var edgeResizing = false
    private var resizing: Bool { panel.inLiveResize || edgeResizing }
    /// True while the window is springing to its layout; nothing else may move it then.
    private var settling = false
    private let glide = FrameGlide()
    private let shield = CursorShield()
    private let halo = ResizeHalo()
    /// What the menu bar item shows now: the readings, and their figures once there are some.
    private var statusReadings: [StatusReading] = []
    private var statusTick = 0

    static let margin: CGFloat = 14
    static let defaultSize = NSSize(width: 300, height: 420)
    static let choiceKey = "layoutChoice"
    static let machineKey = "machineShape"
    static let startHiddenKey = "startHidden"

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.apply(ConfigStore.load())
        Pointer.setCursorInBackground(model.config.resizeEdges)
        if model.config.resizeEdges { shield.prepare() }
        restoreMachineShape()
        buildPanel()
        updateStatusItem()
        observeEnvironment()
        watchConfig()
        updateMotion()
        model.render()
        // An update that restarted a hidden panel leaves it hidden.
        if UserDefaults.standard.bool(forKey: Self.startHiddenKey) {
            UserDefaults.standard.removeObject(forKey: Self.startHiddenKey)
        } else {
            panel.orderFrontRegardless()
        }
        placeHalo()
        updateSampling()
        startUpdates()
    }

    // MARK: Updates

    private func startUpdates() {
        updater.mode = model.config.updates
        updater.onChange = { [weak self] in
            guard let self, self.control.isShown else { return }
            self.control.refresh(self.controlState)
        }
        updater.willRelaunch = { [weak self] in
            guard let self, !self.panel.isVisible else { return }
            UserDefaults.standard.set(true, forKey: Self.startHiddenKey)
        }
        // Not during launch; then whenever a day has passed, looked at once an hour.
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            MainActor.assumeIsolated { self?.updater.checkIfDue() }
        }
        let timer = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updater.checkIfDue() }
        }
        timer.tolerance = 600
        RunLoop.main.add(timer, forMode: .common)
        updateTimer = timer
    }

    /// One line for the settings window.
    private var updateStatus: String {
        let version = Updater.current.map { Strings.pick("Version \($0)", "版本 \($0)") } ?? Strings.pick("Not an installed app", "不是已安装的应用")
        let detail: String? =
            switch updater.state {
            case .idle: nil
            case .checking: Strings.pick("checking…", "正在检查…")
            case .upToDate: Strings.pick("up to date", "已是最新")
            case .available(let found): Strings.pick("\(found) available", "可更新到 \(found)")
            case .installing(let found): Strings.pick("installing \(found)…", "正在安装 \(found)…")
            case .failed: Strings.pick("could not check", "检查失败")
            }
        return detail.map { version + " · " + $0 } ?? version
    }

    /// The button beside it: install what was found, else look.
    private var updateAction: String {
        if case .available(let found) = updater.state, Updater.canInstall { return Strings.pick("Install \(found)", "安装 \(found)") }
        return Strings.pick("Check Now", "立即检查")
    }

    /// The settings button: installs only when asked to, or when that is the setting.
    private func updateButtonPressed() {
        if case .available = updater.state {
            updater.installFound()
        } else {
            Task { await updater.check(install: model.config.updates == .install) }
        }
    }

    /// `ftop update`: look now and install.
    @objc private func checkForUpdate() {
        Task { await updater.check(install: true) }
    }

    @objc private func installUpdate() { updater.installFound() }

    /// Layout sizes depend on the core counts, so they must be known before the window
    /// is sized. They are remembered between launches; the first launch reads them.
    private func restoreMachineShape() {
        if let data = UserDefaults.standard.data(forKey: Self.machineKey), let shape = try? JSONDecoder().decode(MachineShape.self, from: data) {
            model.setMachine(shape)
            return
        }
        _ = sampler.sampleNow()
        Thread.sleep(forTimeInterval: 0.08)
        if model.ingest(sampler.sampleNow()) { saveMachineShape() }
    }

    private func saveMachineShape() {
        UserDefaults.standard.set(try? JSONEncoder().encode(model.machine), forKey: Self.machineKey)
    }

    // MARK: Window

    private func buildPanel() {
        let frame = NSRect(origin: .zero, size: Self.defaultSize)
        panel = FloatingPanel(
            contentRect: frame,
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.isMovableByWindowBackground = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.delegate = self
        panel.isReleasedWhenClosed = false
        applyFloating()
        applyResizable()

        // The system material gives the translucent "glass" look and follows light and dark.
        let glass = NSVisualEffectView(frame: frame)
        glass.material = .popover
        glass.blendingMode = .behindWindow
        glass.state = .active
        let canvas = model.canvas
        canvas.frame = frame
        canvas.autoresizingMask = [.width, .height]
        canvas.onTogglePin = { [weak self] in self?.toggleFloating() }
        canvas.onHide = { [weak self] in self?.hidePanel() }
        canvas.onSort = { [weak self] sort in self?.setProcessSort(sort) }
        canvas.onContextMenu = { [weak self] point, key in self?.showControl(at: point, processKey: key) }
        canvas.onEdgeDrag = { [weak self] edges in self?.resize(from: edges) }
        halo.onEdgeDrag = { [weak self] edges in self?.resize(from: edges) }
        glass.addSubview(canvas)
        panel.contentView = glass
        applyMinimumSize()

        // First launch: top-right corner of the main screen. Later launches restore the saved frame.
        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: visible.maxX - frame.width - Self.margin, y: visible.maxY - frame.height - Self.margin))
        }
        panel.setFrameAutosaveName("FtopPanel")
        pullOnScreen()

        // Back to the layout it had, or the best one for the restored size.
        if let data = UserDefaults.standard.data(forKey: Self.choiceKey), let saved = try? JSONDecoder().decode(LayoutChoice.self, from: data),
            model.offers(saved.candidate), saved.scale >= LayoutLadder.minimumMicroScale, saved.scale <= LayoutLadder.maximumScale
        {
            model.setChoice(saved)
        } else {
            model.setChoice(PanelModel.firstChoice)
        }
        hug(keeping: nearestCorner(), animated: false)
    }

    private func applyMinimumSize() {
        panel.contentMinSize = model.size(of: LayoutChoice(candidate: LayoutCandidate(tier: .micro), scale: LayoutLadder.minimumMicroScale))
    }

    /// With the resize edges on, the panel resizes only from its own band inside the edge
    /// and the ring around it.
    /// The system's resize area along the border reaches a little inside the panel and
    /// takes presses there first, and while the system resizes the window it shows the
    /// arrow, which ftop cannot replace: measured, the cursor it reports during such a
    /// resize was the arrow from the start of the drag to its end. Off, the window resizes
    /// from its border, as before.
    private func applyResizable() {
        if model.config.resizeEdges { panel.styleMask.remove(.resizable) } else { panel.styleMask.insert(.resizable) }
        placeHalo()
    }

    /// The ring around the panel that resizes it, while the panel shows and the resize edges are on.
    private func placeHalo() {
        if model.config.resizeEdges, panel.isVisible { halo.attach(to: panel) } else { halo.detach() }
    }

    /// Unpinned, the panel is an ordinary window: other windows cover it and it lives on
    /// one desktop, coming to the current one when asked for. Pinned, it is on top on
    /// every desktop and in full-screen spaces. A panel that joins all spaces enters
    /// full-screen ones even without `.fullScreenAuxiliary`, so unpinned must not join them.
    private func applyFloating() {
        let pinned = model.config.floating
        panel.level = pinned ? .floating : .normal
        panel.collectionBehavior = pinned ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.moveToActiveSpace]
    }

    /// The window corner closest to a screen corner; snapping keeps it in place.
    private func nearestCorner() -> Anchor {
        guard let visible = (panel.screen ?? NSScreen.main)?.visibleFrame else { return Anchor(right: true, top: true) }
        return Anchor(right: panel.frame.midX > visible.midX, top: panel.frame.midY > visible.midY)
    }

    /// Sizes the window to exactly fit the chosen layout.
    private func hug(keeping anchor: Anchor, animated: Bool) {
        let size = model.hugSize
        let old = panel.frame
        let frame = NSRect(
            x: anchor.right ? old.maxX - size.width : old.minX, y: anchor.top ? old.maxY - size.height : old.minY,
            width: size.width, height: size.height)
        guard frame != old else { return }
        if animated, model.config.motion, model.motionAllowed, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            settling = true
            glide.run(panel, to: frame) { [weak self] in
                self?.settling = false
                self?.snapToMargins()
            }
        } else {
            glide.stop()
            panel.setFrame(frame, display: true)
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(model.choice), forKey: Self.choiceKey)
    }

    /// Picks the layout again after something that changes layout sizes, keeping the
    /// current one where it is still offered.
    private func relayout() {
        applyMinimumSize()
        if !model.offers(model.choice.candidate) { model.setChoice(model.choice(for: panel.frame.size)) }
        model.render()
        hug(keeping: nearestCorner(), animated: false)
    }

    func windowWillStartLiveResize(_ notification: Notification) { beginResize() }

    private func beginResize() {
        glide.stop()
        settling = false
        resizeStart = panel.frame
        model.canvas.dismissHover()
    }

    /// While an edge is dragged the panel shows the layout it will snap to.
    func windowDidResize(_ notification: Notification) {
        halo.fit(to: panel.frame)
        guard resizing else { return }
        let choice = model.choice(for: panel.frame.size, coarse: true)
        if choice != model.choice { model.setChoice(choice) }
    }

    func windowDidEndLiveResize(_ notification: Notification) { endResize() }

    private func endResize() {
        Typesetter.trim()
        model.setChoice(model.choice(for: panel.frame.size))
        // The edges the user did not drag stay where they are.
        var anchor = nearestCorner()
        if let start = resizeStart {
            let end = panel.frame
            if abs(end.minX - start.minX) > 0.5 { anchor.right = true } else if abs(end.maxX - start.maxX) > 0.5 { anchor.right = false }
            if abs(end.minY - start.minY) > 0.5 { anchor.top = true } else if abs(end.maxY - start.maxY) > 0.5 { anchor.top = false }
        }
        resizeStart = nil
        hug(keeping: anchor, animated: true)
    }

    /// A press near an edge or corner, on the panel or in the ring around it, resizes it as
    /// the window's own border does: the dragged edges follow the pointer and the others stay put.
    private func resize(from edges: PanelEdges) {
        beginResize()
        edgeResizing = true
        let start = panel.frame
        let grab = NSEvent.mouseLocation
        let least = panel.frameRect(forContentRect: NSRect(origin: .zero, size: panel.contentMinSize)).size
        shield.raise()
        // AppKit puts the arrow back as the window changes size; it does not manage the
        // cursor here while the drag lasts, and the resize cursor is set again every frame.
        panel.disableCursorRects()
        model.canvas.holdResizeCursor(edges)
        let keeper = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.canvas.keepResizeCursor() }
        }
        RunLoop.main.add(keeper, forMode: .common)
        panel.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: NSEvent.foreverDuration, mode: .eventTracking) { event, stop in
            guard event?.type == .leftMouseDragged else {
                stop.pointee = true
                return
            }
            let pointer = NSEvent.mouseLocation
            let dx = pointer.x - grab.x
            let dy = pointer.y - grab.y
            var frame = start
            if edges.contains(.left) {
                frame.origin.x = min(start.minX + dx, start.maxX - least.width)
                frame.size.width = start.maxX - frame.minX
            } else if edges.contains(.right) {
                frame.size.width = max(least.width, start.width + dx)
            }
            // The panel's top is the screen's larger y.
            if edges.contains(.bottom) {
                frame.origin.y = min(start.minY + dy, start.maxY - least.height)
                frame.size.height = start.maxY - frame.minY
            } else if edges.contains(.top) {
                frame.size.height = max(least.height, start.height + dy)
            }
            MainActor.assumeIsolated {
                self.panel.setFrame(frame, display: true)
                self.model.canvas.keepResizeCursor()
            }
        }
        keeper.invalidate()
        model.canvas.releaseResizeCursor()
        panel.enableCursorRects()
        shield.lower()
        edgeResizing = false
        endResize()
    }

    /// After a move settles, snap to the screen margins when close to them.
    func windowDidMove(_ notification: Notification) {
        snapWork?.cancel()
        // Resizing from the left or bottom edge also moves the window; that is not a drag.
        guard !settling, !resizing else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.snapToMargins() }
        }
        snapWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func snapToMargins() {
        guard NSEvent.pressedMouseButtons == 0, !resizing, !settling, let visible = panel.screen?.visibleFrame else { return }
        var frame = panel.frame
        let reach: CGFloat = 12
        let targets: [(CGFloat, WritableKeyPath<NSRect, CGFloat>)] = [
            (visible.minX + Self.margin, \.origin.x), (visible.maxX - Self.margin - frame.width, \.origin.x),
            (visible.minY + Self.margin, \.origin.y), (visible.maxY - Self.margin - frame.height, \.origin.y),
        ]
        for (target, keyPath) in targets where abs(frame[keyPath: keyPath] - target) < reach {
            frame[keyPath: keyPath] = target
        }
        guard frame != panel.frame else { return }
        // Not `setFrame(_:display:animate:)`: that blocks until the animation ends, which
        // stalls a drag begun in the meantime.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().setFrame(frame, display: true)
        }
    }

    private func pullOnScreen() {
        let screens = NSScreen.screens.map(\.visibleFrame)
        guard !screens.contains(where: { $0.intersects(panel.frame.insetBy(dx: 20, dy: 10)) }), let visible = NSScreen.main?.visibleFrame else { return }
        let frame = panel.frame
        panel.setFrameOrigin(NSPoint(x: visible.maxX - frame.width - Self.margin, y: visible.maxY - frame.height - Self.margin))
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        updateSampling()
    }

    // MARK: Sampling

    private var panelShowing: Bool { panel.isVisible && panel.occlusionState.contains(.visible) }

    /// Reads everything while the panel can be seen, only the menu bar's reading while
    /// just that shows, and nothing otherwise.
    private func updateSampling(restart: Bool = false) {
        // An item that is only the icon has nothing to read for.
        let readsForMenuBar = statusItem != nil && !model.config.menuBarShows.isEmpty
        let wanted: SamplingMode = panelShowing ? .full : (readsForMenuBar ? .menuBarOnly : .off)
        guard wanted != samplingMode || restart else { return }
        samplingMode = wanted
        log.info(
            "sampling \(String(describing: wanted), privacy: .public): window shown \(self.panel.isVisible), seen \(self.panel.occlusionState.contains(.visible)), on active space \(self.panel.isOnActiveSpace)"
        )
        guard wanted != .off else {
            sampler.stop()
            return
        }
        // The menu bar's readings are read even when the panel does not show their modules.
        let forMenuBar = statusItem == nil ? [] : ModuleID.allCases.filter { module in model.config.menuBarShows.contains { $0.module == module } }
        let modules = wanted == .full ? model.config.shown + forMenuBar.filter { !model.config.shown.contains($0) } : forMenuBar
        sampler.start(interval: model.config.interval, modules: modules, usageOnly: wanted == .menuBarOnly) { [weak self] snapshot in
            Task { @MainActor in self?.ingest(snapshot) }
        }
    }

    private func ingest(_ snapshot: Snapshot) {
        // A reading taken for the menu bar alone has no frequencies or processes.
        if samplingMode == .full {
            if model.ingest(snapshot.limited(to: model.config.shown)) {
                saveMachineShape()
                relayout()
            } else {
                model.render()
            }
        }
        // The menu bar redraws through the system's status item machinery, which costs
        // more than drawing the whole panel; every other sample is enough for one number.
        statusTick += 1
        if statusTick % 2 == 0, !statusReadings.isEmpty { setStatusFigures(from: snapshot) }
    }

    // MARK: Menu bar

    private func updateStatusItem() {
        guard model.config.menuBar else {
            if let item = statusItem { NSStatusBar.system.removeStatusItem(item) }
            statusItem = nil
            statusReadings = []
            return
        }
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.imagePosition = .imageOnly
            item.button?.target = self
            item.button?.action = #selector(statusItemClicked)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            statusItem = item
        }
        // Command-dragging the item off the bar makes the system remember it as hidden, and
        // a new item inherits that. The config is what decides, so a wanted item is shown.
        if statusItem?.isVisible == false { statusItem?.isVisible = true }
        // A glyph says what each number measures. Other readings have other widths and no figures yet.
        let metrics = model.config.menuBarShows
        guard metrics != statusReadings.map(\.metric) || statusItem?.button?.image == nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        statusReadings = metrics.map { StatusReading(metric: $0) }
        for index in statusReadings.indices { _ = statusReadings[index].take(nil, isReading: false, now: now) }
        drawStatusItem()
    }

    private func setStatusFigures(from snapshot: Snapshot) {
        let now = ProcessInfo.processInfo.systemUptime
        var changed = statusItem?.button?.image == nil
        for index in statusReadings.indices where statusReadings[index].take(statusReadings[index].metric.figure(in: snapshot), isReading: true, now: now) {
            changed = true
        }
        if changed { drawStatusItem() }
    }

    private func drawStatusItem() {
        guard let button = statusItem?.button else { return }
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        let entries = statusReadings.map { MenuBarPicture.Entry($0.metric, figure: $0.figure, room: $0.room) }
        statusItem?.length = MenuBarPicture.width(of: entries)
        button.image = MenuBarPicture.image(entries, height: NSStatusBar.system.thickness, scale: scale)
        let spoken = statusReadings.map { ControlPanel.name(of: $0.metric) + " " + ($0.figure.map { $0.number + $0.shortUnit } ?? "–") }
        button.setAccessibilityLabel(spoken.isEmpty ? "ftop" : spoken.joined(separator: ", "))
    }

    @objc private func statusItemClicked() {
        guard let event = NSApp.currentEvent, let button = statusItem?.button else { return }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            // Under the number, like the menu it replaces.
            let below = button.window?.convertToScreen(button.convert(button.bounds, to: nil)) ?? .zero
            showControl(at: NSPoint(x: below.minX, y: below.minY - 6))
        } else if panelShowing {
            hidePanel()
        } else {
            showPanel()
        }
    }

    // MARK: Settings

    /// The one block of settings, in place of a menu and a settings window.
    private lazy var control: ControlPanel = {
        let control = ControlPanel(state: controlState)
        control.onChange = { [weak self] config, key, value in
            ConfigStore.update(key: key, value: value)
            self?.apply(config)
        }
        control.onTogglePanel = { [weak self] in self?.togglePanel() }
        control.onQuit = { [weak self] in self?.quit() }
        control.onOpenFile = { [weak self] in self?.openConfig() }
        control.onUpdate = { [weak self] in self?.updateButtonPressed() }
        control.onLoginItem = { [weak self] in self?.loginItemPressed() }
        control.onEndProcess = { [weak self] force in self?.ending.end(force: force) }
        return control
    }()

    private var controlState: ControlPanel.State {
        // On, and the machine gives no reading for it: shown dimmed.
        var unreadable = Set<ModuleID>()
        if let snapshot = model.snapshot {
            let shown = Set(model.config.shown)
            if shown.contains(.gpu), snapshot.gpu.value == nil { unreadable.insert(.gpu) }
            if shown.contains(.power), snapshot.power.value == nil { unreadable.insert(.power) }
            if shown.contains(.network), snapshot.network.value == nil { unreadable.insert(.network) }
        }
        return ControlPanel.State(
            config: model.config, panelVisible: panel?.isVisible ?? true, unreadable: unreadable, updateStatus: updateStatus, updateAction: updateAction,
            loginItem: LoginItem.state)
    }

    /// Only this click registers or unregisters the app; nothing does it on its own. A
    /// registration that waits for the user's approval opens Login Items, where they give it.
    private func loginItemPressed() {
        let before = LoginItem.state
        let after: LoginItemState
        switch before {
        case .off, .on:
            let result = LoginItem.set(before == .off)
            after = result.state
            if let error = result.error {
                log.error("login item: \(before == .off ? "register" : "unregister", privacy: .public) failed: \(error, privacy: .public)")
            }
        case .needsApproval:
            after = before
        case .notInstalled, .unknown:
            return
        }
        log.info("login item: \(String(describing: before), privacy: .public) -> \(String(describing: after), privacy: .public)")
        if after == .needsApproval {
            control.dismiss()
            LoginItem.openSettings()
        } else {
            control.refresh(controlState)
        }
    }

    private let ending = ProcessEnding()

    /// Opened on a process row, the block starts with that process's End and Force End.
    private func showControl(at point: NSPoint, processKey: String? = nil) {
        var process: ControlPanel.ProcessContext?
        if let processKey, let list = model.snapshot?.processes.value, let sample = (list.top + list.byMemory).first(where: { $0.id == processKey }) {
            process = ending.context(for: sample)
        } else {
            ending.clear()
        }
        control.show(controlState, at: point, process: process)
    }

    private func apply(_ config: Config) {
        let old = model.config
        let needsRestart =
            config.interval != old.interval || config.shown != old.shown || config.menuBar != old.menuBar || config.menuBarShows != old.menuBarShows
        let layoutChanged = model.apply(config)
        if config.resizeEdges != old.resizeEdges {
            Pointer.setCursorInBackground(config.resizeEdges)
            if config.resizeEdges { shield.prepare() } else { shield.release() }
            applyResizable()
        }
        applyFloating()
        updateStatusItem()
        updater.mode = config.updates
        if control.isShown { control.refresh(controlState) }
        if layoutChanged { relayout() } else { model.render() }
        updateSampling(restart: needsRestart)
    }

    private func watchConfig() {
        ConfigStore.ensureFileExists()
        configWatcher?.cancel()
        let descriptor = Darwin.open(Config.fileURL.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Editors often replace the file; reload, then watch the new one.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    MainActor.assumeIsolated {
                        self.apply(ConfigStore.load(fallback: self.model.config))
                        self.watchConfig()
                    }
                }
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        configWatcher = source
    }

    private func updateMotion() {
        model.motionAllowed = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private func observeEnvironment() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(environmentChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(environmentChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
        center.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let remote = DistributedNotificationCenter.default()
        remote.addObserver(self, selector: #selector(showRequested(_:)), name: Notification.Name("dev.ftop.app.show"), object: nil)
        remote.addObserver(self, selector: #selector(togglePanel), name: Notification.Name("dev.ftop.app.toggle"), object: nil)
        remote.addObserver(self, selector: #selector(quit), name: Notification.Name("dev.ftop.app.quit"), object: nil)
        remote.addObserver(self, selector: #selector(resize(_:)), name: Notification.Name("dev.ftop.app.size"), object: nil)
        remote.addObserver(self, selector: #selector(checkForUpdate), name: Notification.Name("dev.ftop.app.update"), object: nil)
    }

    /// Foundation posts the power state on a queue of its own, not the main one; running
    /// main-actor code there stops the app, so the handler moves to the main actor first.
    @objc private nonisolated func environmentChanged() { Task { @MainActor in self.updateMotion() } }
    @objc private func screensChanged() {
        pullOnScreen()
        if model.config.resizeEdges { shield.prepare() }
    }
    /// Counters jump across sleep; restart so the first sample after wake is a clean baseline.
    @objc private func didWake() {
        updateSampling(restart: true)
        updater.checkIfDue()
    }

    // MARK: Commands

    /// `ftop`, or another copy of the app that was started and handed over. The log says
    /// which, so a hidden panel that came back can be traced to what asked for it.
    @objc private func showRequested(_ notification: Notification) {
        if let other = notification.object as? String {
            log.info(
                "show: asked by a second copy started from \(other, privacy: .public); this one runs from \(Bundle.main.bundlePath, privacy: .public), panel was \(self.panel.isVisible ? "shown" : "hidden", privacy: .public)"
            )
        } else {
            log.info("show: asked by the ftop command, panel was \(self.panel.isVisible ? "shown" : "hidden", privacy: .public)")
        }
        showPanel()
    }

    /// Opening the running copy again (Finder, Spotlight) brings the panel back, the same
    /// as opening another copy does.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        log.info("show: the app was opened again, panel was \(self.panel.isVisible ? "shown" : "hidden", privacy: .public)")
        showPanel()
        return false
    }

    @objc private func showPanel() {
        pullOnScreen()
        panel.orderFrontRegardless()
        placeHalo()
        updateSampling()
    }

    @objc private func hidePanel() {
        model.canvas.dismissHover()
        panel.orderOut(nil)
        placeHalo()
        updateSampling()
    }

    @objc private func togglePanel() {
        if panel.isVisible { hidePanel() } else { showPanel() }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    /// `ftop size 300x420`: the layout for that size, keeping the top-right corner in place.
    @objc private func resize(_ notification: Notification) {
        guard let parts = (notification.object as? String)?.split(separator: "x").compactMap({ Double($0) }), parts.count == 2 else { return }
        model.setChoice(model.choice(for: CGSize(width: parts[0], height: parts[1])))
        hug(keeping: Anchor(right: true, top: true), animated: false)
        pullOnScreen()
    }

    @objc private func choosePalette(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let palette = PaletteID(rawValue: raw) else { return }
        var config = model.config
        config.palette = palette
        ConfigStore.update(key: "palette", value: "\"\(palette.rawValue)\"")
        apply(config)
    }

    @objc private func toggleFloating() {
        var config = model.config
        config.floating.toggle()
        ConfigStore.update(key: "floating", value: config.floating ? "true" : "false")
        apply(config)
    }

    @objc private func toggleMenuBar() {
        var config = model.config
        config.menuBar.toggle()
        ConfigStore.update(key: "menuBar", value: config.menuBar ? "true" : "false")
        apply(config)
    }

    private func setProcessSort(_ sort: ProcessSort) {
        var config = model.config
        guard config.processSort != sort else { return }
        config.processSort = sort
        ConfigStore.update(key: "processSort", value: "\"\(sort.rawValue)\"")
        apply(config)
    }

    @objc private func toggleModule(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let module = ModuleID(rawValue: raw) else { return }
        var config = model.config
        let line = config.setShown(module, !config.shown.contains(module))
        ConfigStore.update(key: line.key, value: line.value)
        apply(config)
    }

    @objc private func openConfig() {
        ConfigStore.ensureFileExists()
        // No app claims `.json5` on a fresh Mac, and macOS would ask the user to pick one.
        if NSWorkspace.shared.urlForApplication(toOpen: Config.fileURL) != nil {
            NSWorkspace.shared.open(Config.fileURL)
        } else {
            let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
            NSWorkspace.shared.open([Config.fileURL], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

/// One reading in the menu bar item, and the width it keeps for its figure: when a
/// figure last needed all of it, and the widest figure since. The room grows at once and
/// narrows only after a figure that wide has stayed away for `hold`, so the items beside
/// it rarely move.
@MainActor
struct StatusReading {
    static let hold: TimeInterval = 60

    let metric: MenuBarMetric
    var figure: Format.Quantity?
    var room: CGFloat = 0
    private var roomUsed: TimeInterval = 0
    private var roomNeeded: CGFloat = 0

    init(metric: MenuBarMetric) { self.metric = metric }

    /// Takes a new figure; true when what is drawn changed.
    mutating func take(_ new: Format.Quantity?, isReading: Bool, now: TimeInterval) -> Bool {
        let needed = MenuBarPicture.figureWidth(new)
        var newRoom = room
        if needed >= room || !isReading {
            // The dash before the first reading does not hold the width.
            newRoom = needed
            roomUsed = isReading ? now : -Self.hold
            roomNeeded = 0
        } else {
            roomNeeded = max(roomNeeded, needed)
            if now - roomUsed > Self.hold {
                newRoom = roomNeeded
                roomUsed = now
                roomNeeded = 0
            }
        }
        guard new != figure || newRoom != room else { return false }
        figure = new
        room = newRoom
        return true
    }
}

/// Reads and edits the user's settings file.
enum ConfigStore {
    static func ensureFileExists() {
        let url = Config.fileURL
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(Config.template.utf8).write(to: url)
    }

    /// A missing file gives defaults; an invalid file keeps `fallback` and logs why.
    static func load(fallback: Config = Config()) -> Config {
        guard let data = try? Data(contentsOf: Config.fileURL) else { return Config() }
        do {
            return try Config.decode(data)
        } catch {
            Logger(subsystem: "dev.ftop", category: "config").error("config.json5 is invalid, keeping previous settings: \(String(describing: error), privacy: .public)")
            return fallback
        }
    }

    /// Rewrites one `key: value` line in place so the user's comments survive.
    static func update(key: String, value: String) {
        ensureFileExists()
        guard var text = try? String(contentsOf: Config.fileURL, encoding: .utf8) else { return }
        // The value is a bracketed list or everything up to the comma.
        let pattern = "(?m)^(\\s*\"?\(key)\"?\\s*:\\s*)(?:\\[[^\\]\\n]*\\]|[^,\\n]*)(,?)"
        if let range = text.range(of: pattern, options: .regularExpression) {
            let line = String(text[range])
            let prefix = line[..<(line.range(of: ":")!.upperBound)]
            text.replaceSubrange(range, with: "\(prefix) \(value)\(line.hasSuffix(",") ? "," : "")")
        } else if let brace = text.range(of: "}", options: .backwards) {
            text.replaceSubrange(brace, with: "  \(key): \(value),\n}")
        }
        try? Data(text.utf8).write(to: Config.fileURL)
    }
}

// A second launch hands over to the running panel instead of opening another, and says
// where it was started from: with several copies installed, any of them can be the one opened.
if let identifier = Bundle.main.bundleIdentifier,
    NSRunningApplication.runningApplications(withBundleIdentifier: identifier).count > 1
{
    DistributedNotificationCenter.default().postNotificationName(
        Notification.Name("dev.ftop.app.show"), object: Bundle.main.bundlePath, userInfo: nil, deliverImmediately: true)
    exit(0)
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()

/// Clear windows over every screen while an edge of the panel is dragged, so the pointer
/// is always over one of ftop's own windows. Otherwise a pointer that runs ahead of the
/// panel's edge passes over other apps' windows, and their cursors (a text field's
/// I-beam) replace the resize cursor. They are made ahead of time and kept: making them
/// at the press took long enough that a fast first move got out before they were up.
/// Measured on two 5K displays: about 2.4 MB for both, 27 ms to make, 12 ms to show.
@MainActor
final class CursorShield {
    private var windows: [NSWindow] = []

    /// Makes the windows for the screens there are now.
    func prepare() {
        release()
        windows = NSScreen.screens.map { screen in
            let window = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.setFrame(screen.frame, display: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            // Set explicitly, so the clear window still counts as under the pointer.
            window.ignoresMouseEvents = false
            window.level = .popUpMenu
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
            window.isReleasedWhenClosed = false
            return window
        }
    }

    func raise() {
        if windows.isEmpty { prepare() }
        windows.forEach { $0.orderFrontRegardless() }
    }

    func lower() {
        windows.forEach { $0.orderOut(nil) }
    }

    func release() {
        windows.forEach { $0.close() }
        windows = []
    }
}

/// Takes a window to a frame in step with the display.
///
/// AppKit's own window animation moves on a timer of its own, which shows as steps on a
/// fast display, and a curve that passes the target comes back one pixel at a time. This
/// sets one frame per refresh and slows into the target without passing it.
@MainActor
final class FrameGlide: NSObject {
    static let duration: Double = 0.26

    private var link: CADisplayLink?
    private weak var window: NSWindow?
    private var from = NSRect.zero
    private var to = NSRect.zero
    private var began: CFTimeInterval = 0
    private var done: (() -> Void)?

    func run(_ window: NSWindow, to frame: NSRect, done: @escaping () -> Void) {
        stop()
        guard let view = window.contentView else {
            window.setFrame(frame, display: true)
            done()
            return
        }
        self.window = window
        from = window.frame
        to = frame
        began = CACurrentMediaTime()
        self.done = done
        let link = view.displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Ends a glide where it is, without calling its completion.
    func stop() {
        link?.invalidate()
        link = nil
        done = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let window else { return stop() }
        let progress = min(1, max(0, (link.targetTimestamp - began) / Self.duration))
        guard progress < 1 else {
            window.setFrame(to, display: true)
            let done = self.done
            stop()
            done?()
            return
        }
        // Fast at first, since the hand has just let go, then slowing all the way in.
        let eased = 1 - pow(1 - progress, 4)
        let pixel = 1 / window.backingScaleFactor
        func between(_ a: CGFloat, _ b: CGFloat) -> CGFloat { ((a + (b - a) * eased) / pixel).rounded() * pixel }
        let minX = between(from.minX, to.minX)
        let minY = between(from.minY, to.minY)
        // Edges, not sizes, so an edge that stays put is not moved by rounding.
        window.setFrame(
            NSRect(x: minX, y: minY, width: between(from.maxX, to.maxX) - minX, height: between(from.maxY, to.maxY) - minY), display: true)
    }
}
