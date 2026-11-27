import Foundation

enum ArtworkSourceType: String, CaseIterable {
    case appleMusic = "appleMusic"
    case localFolder = "localFolder"
    case builtInDemo = "builtInDemo"

    var displayName: String {
        switch self {
        case .appleMusic: return "Apple Music 曲库"
        case .localFolder: return "本地文件夹"
        case .builtInDemo: return "内置艺术封面 (演示)"
        }
    }
}

enum TransitionStyle: String, CaseIterable {
    case flip3D = "flip3D"
    case crossfade = "crossfade"
    case zoomFade = "zoomFade"

    var displayName: String {
        switch self {
        case .flip3D: return "3D 翻转 (经典)"
        case .crossfade: return "平滑淡入淡出"
        case .zoomFade: return "缩放切换"
        }
    }
}

final class AppPreferences {
    static let shared = AppPreferences()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let sourceType = "AlbumWall.sourceType"
        static let folderPath = "AlbumWall.folderPath"
        static let rowCount = "AlbumWall.rowCount"
        static let flipInterval = "AlbumWall.flipInterval"
        static let transitionStyle = "AlbumWall.transitionStyle"
        static let dimOpacity = "AlbumWall.dimOpacity"
        static let tileGap = "AlbumWall.tileGap"
    }

    var sourceType: ArtworkSourceType {
        get {
            if let raw = defaults.string(forKey: Keys.sourceType),
               let value = ArtworkSourceType(rawValue: raw) {
                return value
            }
            return .appleMusic
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.sourceType) }
    }

    var folderPath: String? {
        get { defaults.string(forKey: Keys.folderPath) }
        set { defaults.set(newValue, forKey: Keys.folderPath) }
    }

    var rowCount: Int {
        get {
            let val = defaults.integer(forKey: Keys.rowCount)
            return val > 0 ? val : 5
        }
        set { defaults.set(newValue, forKey: Keys.rowCount) }
    }

    var flipInterval: TimeInterval {
        get {
            let val = defaults.double(forKey: Keys.flipInterval)
            return val > 0 ? val : 3.0
        }
        set { defaults.set(newValue, forKey: Keys.flipInterval) }
    }

    var transitionStyle: TransitionStyle {
        get {
            if let raw = defaults.string(forKey: Keys.transitionStyle),
               let value = TransitionStyle(rawValue: raw) {
                return value
            }
            return .flip3D
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.transitionStyle) }
    }

    var dimOpacity: Double {
        get {
            if defaults.object(forKey: Keys.dimOpacity) == nil {
                return 0.15
            }
            return defaults.double(forKey: Keys.dimOpacity)
        }
        set { defaults.set(newValue, forKey: Keys.dimOpacity) }
    }

    var tileGap: CGFloat {
        get {
            if defaults.object(forKey: Keys.tileGap) == nil {
                return 0.0
            }
            return CGFloat(defaults.double(forKey: Keys.tileGap))
        }
        set { defaults.set(Double(newValue), forKey: Keys.tileGap) }
    }
}
