import AppKit
import QuartzCore

final class ArtworkWallView: NSView {
    private let gridLayer = CALayer()
    private let dimLayer = CALayer()

    private var tiles: [ArtworkTileLayer] = []
    private var artworks: [CGImage] = []
    private var recentTileIndices: [Int] = []

    private var timer: Timer?
    private(set) var isPaused = false

    var rowCount: Int = AppPreferences.shared.rowCount {
        didSet { rebuildGrid() }
    }

    var flipInterval: TimeInterval = AppPreferences.shared.flipInterval {
        didSet { restartTimerIfNeeded() }
    }

    var transitionStyle: TransitionStyle = AppPreferences.shared.transitionStyle

    var dimOpacity: Double = AppPreferences.shared.dimOpacity {
        didSet { updateDimOpacity() }
    }

    var tileGap: CGFloat = AppPreferences.shared.tileGap {
        didSet { layoutTiles() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private func setupView() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.masksToBounds = true

        gridLayer.masksToBounds = true
        layer?.addSublayer(gridLayer)

        dimLayer.backgroundColor = NSColor.black.cgColor
        dimLayer.opacity = Float(dimOpacity)
        dimLayer.zPosition = 100
        layer?.addSublayer(dimLayer)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gridLayer.frame = bounds
        dimLayer.frame = bounds
        CATransaction.commit()
        layoutTiles()
    }

    func updateArtworks(_ newArtworks: [CGImage]) {
        artworks = newArtworks
        if tiles.isEmpty {
            rebuildGrid()
        } else {
            populateAllTilesImmediate()
        }
        restartTimerIfNeeded()
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
        if paused {
            timer?.invalidate()
            timer = nil
        } else {
            restartTimerIfNeeded()
        }
    }

    func triggerShuffleBurst() {
        guard !tiles.isEmpty, artworks.count > 1 else { return }
        let burstCount = max(3, min(tiles.count / 3, 10))
        let indices = Array(0..<tiles.count).shuffled().prefix(burstCount)
        for (i, tileIdx) in indices.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.08) { [weak self] in
                self?.flipTile(at: tileIdx)
            }
        }
    }

    private func updateDimOpacity() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.35)
        dimLayer.opacity = Float(dimOpacity)
        CATransaction.commit()
    }

    private func rebuildGrid() {
        for tile in tiles {
            tile.removeFromSuperlayer()
        }
        tiles.removeAll()
        recentTileIndices.removeAll()

        guard bounds.width > 0, bounds.height > 0 else { return }

        let rows = max(2, rowCount)
        let tileSize = ceil(bounds.height / CGFloat(rows))
        let cols = max(1, Int(ceil(bounds.width / tileSize)))
        let total = rows * cols

        for _ in 0..<total {
            let tile = ArtworkTileLayer()
            gridLayer.addSublayer(tile)
            tiles.append(tile)
        }

        layoutTiles()
        populateAllTilesImmediate()
    }

    private func layoutTiles() {
        guard bounds.width > 0, bounds.height > 0 else { return }

        let rows = max(2, rowCount)
        let tileSize = ceil(bounds.height / CGFloat(rows))
        let cols = max(1, Int(ceil(bounds.width / tileSize)))
        let expectedTotal = rows * cols

        if tiles.count != expectedTotal {
            rebuildGrid()
            return
        }

        // Center the full-bleed square grid so any slight overflow is symmetrical
        let totalW = CGFloat(cols) * tileSize
        let totalH = CGFloat(rows) * tileSize
        let offsetX = (bounds.width - totalW) * 0.5
        let offsetY = (bounds.height - totalH) * 0.5
        let inset = tileGap * 0.5

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for r in 0..<rows {
            for c in 0..<cols {
                let idx = r * cols + c
                let frame = CGRect(
                    x: offsetX + CGFloat(c) * tileSize + inset,
                    y: offsetY + CGFloat(r) * tileSize + inset,
                    width: tileSize - tileGap,
                    height: tileSize - tileGap
                )
                tiles[idx].frame = frame
            }
        }
        CATransaction.commit()
    }

    private func populateAllTilesImmediate() {
        guard !artworks.isEmpty, !tiles.isEmpty else { return }

        var pool = Array(0..<artworks.count).shuffled()
        for tile in tiles {
            if pool.isEmpty {
                pool = Array(0..<artworks.count).shuffled()
            }
            let imgIdx = pool.removeLast()
            tile.setImageImmediate(artworks[imgIdx], index: imgIdx)
        }
    }

    private func restartTimerIfNeeded() {
        timer?.invalidate()
        timer = nil
        guard !isPaused, artworks.count > 1 else { return }

        let interval = max(0.5, flipInterval)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.flipRandomTile()
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func flipRandomTile() {
        guard !tiles.isEmpty, artworks.count > 1 else { return }

        let maxRecent = max(1, min(tiles.count / 3, 8))
        let candidates = (0..<tiles.count).filter { idx in
            !tiles[idx].isAnimating && !recentTileIndices.contains(idx)
        }

        guard let chosenIdx = candidates.randomElement() ?? (0..<tiles.count).filter({ !tiles[$0].isAnimating }).randomElement() else {
            return
        }

        recentTileIndices.append(chosenIdx)
        if recentTileIndices.count > maxRecent {
            recentTileIndices.removeFirst()
        }

        flipTile(at: chosenIdx)
    }

    private func flipTile(at tileIndex: Int) {
        guard tileIndex < tiles.count, artworks.count > 1 else { return }
        let tile = tiles[tileIndex]
        guard !tile.isAnimating else { return }

        // Prefer an artwork not currently visible on screen; otherwise any artwork different from this tile's current one
        let visibleIndices = Set(tiles.map { $0.currentImageIndex })
        let unused = (0..<artworks.count).filter { !visibleIndices.contains($0) }

        let nextImgIdx: Int
        if let pick = unused.randomElement() {
            nextImgIdx = pick
        } else {
            let different = (0..<artworks.count).filter { $0 != tile.currentImageIndex }
            nextImgIdx = different.randomElement() ?? 0
        }

        tile.transition(to: artworks[nextImgIdx], index: nextImgIdx, style: transitionStyle)
    }

    deinit {
        timer?.invalidate()
    }
}
