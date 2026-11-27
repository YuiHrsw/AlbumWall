import AppKit

final class DesktopWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class DesktopWindowController {
    private var windows: [DesktopWindow] = []
    private var wallViews: [ArtworkWallView] = []
    private var currentArtworks: [CGImage] = []
    private(set) var isPaused = false

    init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        rebuildWindows()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func screensDidChange() {
        let screens = NSScreen.screens
        // Ignore spurious notifications (e.g. Space switches, Dock/menu bar changes,
        // window minimize/restore) when display count and frames haven't actually changed.
        if screens.count == windows.count {
            var allSameFrame = true
            for (index, screen) in screens.enumerated() {
                if windows[index].frame != screen.frame {
                    allSameFrame = false
                    break
                }
            }
            if allSameFrame {
                return
            }

            // Same number of displays, only frames changed: update in place without reshuffling tiles.
            for (index, screen) in screens.enumerated() {
                windows[index].setFrame(screen.frame, display: true)
            }
            return
        }

        rebuildWindows()
    }

    func rebuildWindows() {
        for win in windows {
            win.orderOut(nil)
            win.close()
        }
        windows.removeAll()
        wallViews.removeAll()

        let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)

        for screen in NSScreen.screens {
            let window = DesktopWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.setFrame(screen.frame, display: true)
            window.level = desktopLevel
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
            window.ignoresMouseEvents = true
            window.isOpaque = true
            window.backgroundColor = .black
            window.hasShadow = false
            window.isReleasedWhenClosed = false

            let wallView = ArtworkWallView(frame: NSRect(origin: .zero, size: screen.frame.size))
            wallView.autoresizingMask = [.width, .height]
            wallView.rowCount = AppPreferences.shared.rowCount
            wallView.flipInterval = AppPreferences.shared.flipInterval
            wallView.transitionStyle = AppPreferences.shared.transitionStyle
            wallView.dimOpacity = AppPreferences.shared.dimOpacity
            wallView.tileGap = AppPreferences.shared.tileGap
            wallView.setPaused(isPaused)

            if !currentArtworks.isEmpty {
                wallView.updateArtworks(currentArtworks)
            }

            window.contentView = wallView
            window.orderBack(nil)

            windows.append(window)
            wallViews.append(wallView)
        }
    }

    func updateArtworks(_ images: [CGImage]) {
        currentArtworks = images
        for view in wallViews {
            view.updateArtworks(images)
        }
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
        for view in wallViews {
            view.setPaused(paused)
        }
    }

    func setRowCount(_ rows: Int) {
        AppPreferences.shared.rowCount = rows
        for view in wallViews {
            view.rowCount = rows
        }
    }

    func setFlipInterval(_ interval: TimeInterval) {
        AppPreferences.shared.flipInterval = interval
        for view in wallViews {
            view.flipInterval = interval
        }
    }

    func setTransitionStyle(_ style: TransitionStyle) {
        AppPreferences.shared.transitionStyle = style
        for view in wallViews {
            view.transitionStyle = style
        }
    }

    func setDimOpacity(_ opacity: Double) {
        AppPreferences.shared.dimOpacity = opacity
        for view in wallViews {
            view.dimOpacity = opacity
        }
    }

    func setTileGap(_ gap: CGFloat) {
        AppPreferences.shared.tileGap = gap
        for view in wallViews {
            view.tileGap = gap
        }
    }

    func triggerShuffleBurst() {
        for view in wallViews {
            view.triggerShuffleBurst()
        }
    }
}
