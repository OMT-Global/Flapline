import ScreenSaver
import QuartzCore
import AppKit

// The principal class loaded by macOS's screensaver engine.
// Registered via NSPrincipalClass in Info.plist.
@objc(SplitFlapView)
final class SplitFlapView: ScreenSaverView {

    private static var activeConfigureSheetController: SplitFlapConfigureSheetController?

    private var grid: CharacterGrid?
    private var clock: DisplayClock?
    private var rootLayer: CALayer!
    private var observedWindow: NSWindow?
    private var windowObservers: [NSObjectProtocol] = []
    private var isClockRunning = false
    private var isPreviewInstance = false
    private var configuration = SplitFlapConfigurationStore.load()
    private var motionObserver: NSObjectProtocol?
    private var profilesObserver: NSObjectProtocol?
    private static let profilesChanged = Notification.Name("app.flapline.profilesChanged")
    private var configureSheetController: SplitFlapConfigureSheetController?
    private let messageFeedLoader = SplitFlapMessageFeedLoader()
    private var messageFeedRefreshTimer: Timer?
    private var feedStatus = "" {
        didSet { configureSheetController?.showFeedStatus(feedStatus) }
    }

    // MARK: - Init

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        setup(isPreview: isPreview)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup(isPreview: false)
    }

    private func setup(isPreview: Bool) {
        isPreviewInstance = isPreview
        configuration = effectiveConfiguration()
        motionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in self?.reloadConfiguration() }
        profilesObserver = NotificationCenter.default.addObserver(
            forName: Self.profilesChanged, object: nil, queue: .main
        ) { [weak self] _ in self?.reloadConfiguration() }

        // CALayer-backed view is required for all CAAnimation to work.
        wantsLayer = true

        rootLayer = CALayer()
        rootLayer.frame = bounds
        rootLayer.backgroundColor = configuration.palette.screenBg
        layer = rootLayer

        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0

        let g = CharacterGrid(
            bounds: bounds,
            isPreview: isPreview,
            scale: scale,
            configuration: configuration
        )
        rootLayer.addSublayer(g.containerLayer)
        grid = g

        clock = DisplayClock(grid: g, configuration: configuration, isPreview: isPreview)
        clock?.showImmediateFrame()

        // Do NOT use animateOneFrame() timer — animation is scheduled by
        // DisplayClock and played by Core Animation.
        animationTimeInterval = 60.0  // keep ScreenSaverView's empty framework timer cold
    }

    deinit {
        if let motionObserver { NSWorkspace.shared.notificationCenter.removeObserver(motionObserver) }
        if let profilesObserver { NotificationCenter.default.removeObserver(profilesObserver) }
        removeWindowObservers()
        stopMessageFeedRefresh()
        clock?.stop()
    }

    // MARK: - Lifecycle

    override func startAnimation() {
        super.startAnimation()
        updateClockForVisibility()
        DispatchQueue.main.async { [weak self] in
            self?.updateClockForVisibility()
        }
    }

    override func stopAnimation() {
        super.stopAnimation()
        stopClock()
    }

    // animateOneFrame is called by ScreenSaverView's built-in timer. DisplayClock
    // schedules coarse updates separately, so we have nothing to do here.
    override func animateOneFrame() {}

    // MARK: - Layout

    override func resize(withOldSuperviewSize oldSize: NSSize) {
        super.resize(withOldSuperviewSize: oldSize)
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        rootLayer.frame = bounds
        grid?.rebuild(
            bounds: bounds,
            isPreview: isPreviewInstance,
            scale: scale,
            configuration: configuration
        )
        clock?.showImmediateFrame()
        updateClockForVisibility(restartIfRunning: true)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observeCurrentWindow()
        if window != nil { reloadConfiguration() }
        updateClockForVisibility()
        DispatchQueue.main.async { [weak self] in
            self?.updateClockForVisibility()
        }
    }

    override func viewDidHide() {
        super.viewDidHide()
        stopClock()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateClockForVisibility()
    }

    // MARK: - Misc

    override var isOpaque: Bool { true }

    override var hasConfigureSheet: Bool { true }
    override var configureSheet: NSWindow? {
        if let controller = Self.activeConfigureSheetController {
            return controller.window
        }

        let controller = SplitFlapConfigureSheetController(profiles: SplitFlapConfigurationStore.profiles()) { profiles in
            SplitFlapConfigurationStore.saveProfiles(profiles)
            NotificationCenter.default.post(name: Self.profilesChanged, object: nil)
        }
        controller.onClose = {
            Self.activeConfigureSheetController = nil
        }
        controller.showFeedStatus(feedStatus)
        configureSheetController = controller
        Self.activeConfigureSheetController = controller
        return controller.window
    }

    private func effectiveConfiguration() -> SplitFlapConfiguration {
        let identifier = isPreviewInstance ? nil : window?.screen?.layoutIdentifier
        var result = SplitFlapConfigurationStore.profiles().resolved(for: identifier)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            result.layout.reducedMotion = true
        }
        return result
    }

    private func reloadConfiguration() {
        guard rootLayer != nil else { return }
        stopClock()
        feedStatus = ""
        let updated = effectiveConfiguration()
        configuration = updated
        rootLayer.backgroundColor = updated.palette.screenBg

        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        grid?.rebuild(
            bounds: bounds,
            isPreview: isPreviewInstance,
            scale: scale,
            configuration: updated
        )
        clock?.update(configuration: updated)
        clock?.showImmediateFrame()
        updateClockForVisibility(restartIfRunning: true)
    }

    private func observeCurrentWindow() {
        guard observedWindow !== window else { return }
        removeWindowObservers()
        observedWindow = window

        guard let window else { return }
        let center = NotificationCenter.default
        let notifications: [NSNotification.Name] = [
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didMiniaturizeNotification,
            NSWindow.didDeminiaturizeNotification
        ]

        windowObservers = notifications.map { name in
            center.addObserver(
                forName: name,
                object: window,
                queue: .main
            ) { [weak self] _ in
                self?.updateClockForVisibility()
            }
        }
        for name in [NSWindow.didChangeScreenNotification, NSWindow.didChangeBackingPropertiesNotification] {
            windowObservers.append(center.addObserver(forName: name, object: window, queue: .main) {
                [weak self] _ in self?.reloadConfiguration()
            })
        }
    }

    private func removeWindowObservers() {
        let center = NotificationCenter.default
        windowObservers.forEach { center.removeObserver($0) }
        windowObservers = []
        observedWindow = nil
    }

    private var shouldRunClock: Bool {
        guard isAnimating, let window else { return false }
        guard !isHiddenOrHasHiddenAncestor else { return false }
        guard window.isVisible && !window.isMiniaturized else { return false }
        return isPreviewInstance
            || window.occlusionState.contains(.visible)
    }

    private func updateClockForVisibility(restartIfRunning: Bool = false) {
        guard shouldRunClock else {
            stopClock()
            return
        }

        if restartIfRunning || !isClockRunning {
            clock?.start(screen: window?.screen ?? NSScreen.main)
            isClockRunning = true
            if messageFeedRefreshTimer == nil { refreshMessageFeedIfNeeded() }
        }
    }

    private func stopClock() {
        guard isClockRunning else { return }
        clock?.stop()
        isClockRunning = false
        stopMessageFeedRefresh()
    }

    private func refreshMessageFeedIfNeeded() {
        let privateSource = configuration.messageSource == .localFile || configuration.messageSource == .weather
        guard !(isPreviewInstance && privateSource), configuration.displayMode == .messages,
              configuration.messageSource != .manual
        else {
            stopMessageFeedRefresh()
            return
        }

        messageFeedLoader.load(configuration: configuration, status: { [weak self] feedback in
            self?.feedStatus = feedback
        }) { [weak self] messages in
            self?.applyFetchedMessages(messages)
        }
        scheduleMessageFeedRefresh()
    }

    private func scheduleMessageFeedRefresh() {
        messageFeedRefreshTimer?.invalidate()
        let minimum = configuration.messageSource == .weather ? WeatherBoard.refreshInterval : 60
        let interval = max(minimum, configuration.contentRefreshSeconds)
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.refreshMessageFeedIfNeeded()
        }
        RunLoop.main.add(timer, forMode: .common)
        messageFeedRefreshTimer = timer
    }

    private func stopMessageFeedRefresh() {
        messageFeedRefreshTimer?.invalidate()
        messageFeedRefreshTimer = nil
        messageFeedLoader.cancel()
    }

    private func applyFetchedMessages(_ messages: [String]) {
        guard isClockRunning else { return }
        let text = messages.joined(separator: "\n")
        guard configuration.fetchedMessageText != text else { return }
        configuration.fetchedMessageText = text
        clock?.update(configuration: configuration)
        clock?.showImmediateFrame()
    }
}
