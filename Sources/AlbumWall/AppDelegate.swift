import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var windowController: DesktopWindowController?
    private var statusSummaryText = "正在加载封面..."
    private var userPaused = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        windowController = DesktopWindowController()
        setupStatusItem()
        observeSystemSleepAndLock()
        reloadArtworks()
    }

    // MARK: - Menu Bar

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            if let img = NSImage(systemSymbolName: "square.grid.3x3.fill", accessibilityDescription: "AlbumWall") {
                img.isTemplate = true
                button.image = img
            } else {
                button.title = "AW"
            }
            button.toolTip = "AlbumWall 动态专辑桌面"
        }
        statusItem = item
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        let prefs = AppPreferences.shared

        let header = NSMenuItem(title: "AlbumWall · \(statusSummaryText)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let pauseTitle = userPaused ? "继续轮换" : "暂停轮换"
        let pauseItem = NSMenuItem(title: pauseTitle, action: #selector(togglePause), keyEquivalent: "p")
        pauseItem.target = self
        menu.addItem(pauseItem)

        let shuffleItem = NSMenuItem(title: "立即换一批", action: #selector(shuffleNow), keyEquivalent: "r")
        shuffleItem.target = self
        menu.addItem(shuffleItem)

        menu.addItem(.separator())

        // Artwork Source Submenu
        let sourceMenu = NSMenu()
        let musicItem = NSMenuItem(title: "Apple Music 曲库", action: #selector(selectAppleMusic), keyEquivalent: "")
        musicItem.target = self
        musicItem.state = prefs.sourceType == .appleMusic ? .on : .off
        sourceMenu.addItem(musicItem)

        let folderTitle: String
        if let path = prefs.folderPath {
            let name = URL(fileURLWithPath: path).lastPathComponent
            folderTitle = "选择本地文件夹… (当前: \(name))"
        } else {
            folderTitle = "选择本地文件夹…"
        }
        let folderItem = NSMenuItem(title: folderTitle, action: #selector(chooseLocalFolder), keyEquivalent: "")
        folderItem.target = self
        folderItem.state = prefs.sourceType == .localFolder ? .on : .off
        sourceMenu.addItem(folderItem)

        let demoItem = NSMenuItem(title: "内置艺术封面 (演示)", action: #selector(selectBuiltInDemo), keyEquivalent: "")
        demoItem.target = self
        demoItem.state = prefs.sourceType == .builtInDemo ? .on : .off
        sourceMenu.addItem(demoItem)

        sourceMenu.addItem(.separator())
        let reloadItem = NSMenuItem(title: "重新扫描封面", action: #selector(reloadArtworksAction), keyEquivalent: "")
        reloadItem.target = self
        sourceMenu.addItem(reloadItem)

        let sourceParent = NSMenuItem(title: "图片来源", action: nil, keyEquivalent: "")
        sourceParent.submenu = sourceMenu
        menu.addItem(sourceParent)

        // Row Count Submenu
        let rowsMenu = NSMenu()
        for rows in [3, 4, 5, 6, 8] {
            let item = NSMenuItem(title: "\(rows) 行", action: #selector(selectRowCount(_:)), keyEquivalent: "")
            item.target = self
            item.tag = rows
            item.state = prefs.rowCount == rows ? .on : .off
            rowsMenu.addItem(item)
        }
        let rowsParent = NSMenuItem(title: "网格密度", action: nil, keyEquivalent: "")
        rowsParent.submenu = rowsMenu
        menu.addItem(rowsParent)

        // Flip Speed Submenu
        let speedMenu = NSMenu()
        let speeds: [(String, Double)] = [
            ("较快 (1.5 秒)", 1.5),
            ("适中 (3 秒)", 3.0),
            ("舒缓 (6 秒)", 6.0),
            ("极慢 (12 秒)", 12.0)
        ]
        for (title, sec) in speeds {
            let item = NSMenuItem(title: title, action: #selector(selectFlipSpeed(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = sec
            item.state = abs(prefs.flipInterval - sec) < 0.1 ? .on : .off
            speedMenu.addItem(item)
        }
        let speedParent = NSMenuItem(title: "轮换频率", action: nil, keyEquivalent: "")
        speedParent.submenu = speedMenu
        menu.addItem(speedParent)

        // Animation Style Submenu
        let styleMenu = NSMenu()
        for style in TransitionStyle.allCases {
            let item = NSMenuItem(title: style.displayName, action: #selector(selectTransitionStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style.rawValue
            item.state = prefs.transitionStyle == style ? .on : .off
            styleMenu.addItem(item)
        }
        let styleParent = NSMenuItem(title: "切换动画", action: nil, keyEquivalent: "")
        styleParent.submenu = styleMenu
        menu.addItem(styleParent)

        // Tile Gap Submenu
        let gapMenu = NSMenu()
        let gaps: [(String, Double)] = [
            ("无缝拼接 (0 px)", 0.0),
            ("极细缝隙 (2 px)", 2.0),
            ("卡片间距 (6 px)", 6.0)
        ]
        for (title, gap) in gaps {
            let item = NSMenuItem(title: title, action: #selector(selectTileGap(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = gap
            item.state = abs(Double(prefs.tileGap) - gap) < 0.1 ? .on : .off
            gapMenu.addItem(item)
        }
        let gapParent = NSMenuItem(title: "网格间距", action: nil, keyEquivalent: "")
        gapParent.submenu = gapMenu
        menu.addItem(gapParent)

        // Dim Overlay Submenu
        let dimMenu = NSMenu()
        let dims: [(String, Double)] = [
            ("无压暗 (0%)", 0.0),
            ("轻微压暗 (15%)", 0.15),
            ("适中压暗 (30%)", 0.30),
            ("深色压暗 (45%)", 0.45)
        ]
        for (title, val) in dims {
            let item = NSMenuItem(title: title, action: #selector(selectDimOpacity(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = val
            item.state = abs(prefs.dimOpacity - val) < 0.01 ? .on : .off
            dimMenu.addItem(item)
        }
        let dimParent = NSMenuItem(title: "背景压暗", action: nil, keyEquivalent: "")
        dimParent.submenu = dimMenu
        menu.addItem(dimParent)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 AlbumWall", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    // MARK: - Actions

    @objc private func togglePause() {
        userPaused.toggle()
        windowController?.setPaused(userPaused)
        rebuildMenu()
    }

    @objc private func shuffleNow() {
        windowController?.triggerShuffleBurst()
    }

    @objc private func selectAppleMusic() {
        AppPreferences.shared.sourceType = .appleMusic
        reloadArtworks()
    }

    @objc private func selectBuiltInDemo() {
        AppPreferences.shared.sourceType = .builtInDemo
        reloadArtworks()
    }

    @objc private func chooseLocalFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "选择包含专辑封面图片或音乐文件的文件夹"
        panel.prompt = "选择"

        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            AppPreferences.shared.folderPath = url.path
            AppPreferences.shared.sourceType = .localFolder
            reloadArtworks()
        }
    }

    @objc private func reloadArtworksAction() {
        reloadArtworks()
    }

    @objc private func selectRowCount(_ sender: NSMenuItem) {
        windowController?.setRowCount(sender.tag)
        rebuildMenu()
    }

    @objc private func selectFlipSpeed(_ sender: NSMenuItem) {
        if let sec = sender.representedObject as? Double {
            windowController?.setFlipInterval(sec)
            rebuildMenu()
        }
    }

    @objc private func selectTransitionStyle(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String,
           let style = TransitionStyle(rawValue: raw) {
            windowController?.setTransitionStyle(style)
            rebuildMenu()
        }
    }

    @objc private func selectTileGap(_ sender: NSMenuItem) {
        if let gap = sender.representedObject as? Double {
            windowController?.setTileGap(CGFloat(gap))
            rebuildMenu()
        }
    }

    @objc private func selectDimOpacity(_ sender: NSMenuItem) {
        if let val = sender.representedObject as? Double {
            windowController?.setDimOpacity(val)
            rebuildMenu()
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    private func reloadArtworks() {
        statusSummaryText = "正在加载封面..."
        rebuildMenu()

        let prefs = AppPreferences.shared
        ArtworkProvider.loadArtworks(source: prefs.sourceType, folderPath: prefs.folderPath) { [weak self] result in
            guard let self else { return }
            self.statusSummaryText = result.statusMessage
            self.windowController?.updateArtworks(result.images)
            self.rebuildMenu()
        }
    }

    // MARK: - Power Saving (Sleep / Screen Lock)

    private func observeSystemSleepAndLock() {
        let wsnc = NSWorkspace.shared.notificationCenter
        wsnc.addObserver(self, selector: #selector(systemDidSleep), name: NSWorkspace.willSleepNotification, object: nil)
        wsnc.addObserver(self, selector: #selector(systemDidSleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        wsnc.addObserver(self, selector: #selector(systemDidWake), name: NSWorkspace.didWakeNotification, object: nil)
        wsnc.addObserver(self, selector: #selector(systemDidWake), name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    @objc private func systemDidSleep() {
        windowController?.setPaused(true)
    }

    @objc private func systemDidWake() {
        if !userPaused {
            windowController?.setPaused(false)
        }
    }
}
