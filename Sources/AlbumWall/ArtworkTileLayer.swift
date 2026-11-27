import AppKit
import QuartzCore

final class ArtworkTileLayer: CALayer {
    private let flipContainer = CATransformLayer()
    private let frontFace = CALayer()
    private let backFace = CALayer()

    private var showingFront = true
    private(set) var isAnimating = false
    private(set) var currentImageIndex: Int = -1

    override init() {
        super.init()
        setupLayers()
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupLayers()
    }

    private func setupLayers() {
        masksToBounds = false
        backgroundColor = NSColor.black.cgColor

        // Perspective on parent layer so 3D rotation looks authentic
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 900.0
        sublayerTransform = perspective

        flipContainer.masksToBounds = false
        addSublayer(flipContainer)

        for face in [frontFace, backFace] {
            face.contentsGravity = .resizeAspectFill
            face.masksToBounds = true
            face.isDoubleSided = false
            face.backgroundColor = NSColor(white: 0.08, alpha: 1.0).cgColor
            flipContainer.addSublayer(face)
        }

        // Back face starts rotated 180 degrees around Y
        backFace.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
    }

    override func layoutSublayers() {
        super.layoutSublayers()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        flipContainer.frame = bounds
        frontFace.frame = bounds
        backFace.frame = bounds
        CATransaction.commit()
    }

    func setImageImmediate(_ image: CGImage, index: Int) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        flipContainer.removeAllAnimations()
        frontFace.removeAllAnimations()
        backFace.removeAllAnimations()

        showingFront = true
        isAnimating = false
        currentImageIndex = index

        flipContainer.transform = CATransform3DIdentity
        frontFace.contents = image
        frontFace.opacity = 1.0
        frontFace.transform = CATransform3DIdentity
        backFace.contents = nil
        backFace.opacity = 1.0
        backFace.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
        CATransaction.commit()
    }

    func transition(to image: CGImage, index: Int, style: TransitionStyle) {
        guard !isAnimating else { return }
        isAnimating = true
        currentImageIndex = index

        switch style {
        case .flip3D:
            performFlip3D(to: image)
        case .crossfade:
            performCrossfade(to: image)
        case .zoomFade:
            performZoomFade(to: image)
        }
    }

    private func performFlip3D(to image: CGImage) {
        let horizontal = Bool.random()
        let direction: CGFloat = Bool.random() ? 1.0 : -1.0
        let duration: CFTimeInterval = 0.85

        // Ensure frontFace holds the currently visible image, backFace holds the incoming image
        let visibleImage = showingFront ? frontFace.contents : backFace.contents

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        flipContainer.transform = CATransform3DIdentity
        frontFace.contents = visibleImage
        frontFace.opacity = 1.0
        frontFace.transform = CATransform3DIdentity

        backFace.contents = image
        backFace.opacity = 1.0
        if horizontal {
            backFace.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
        } else {
            backFace.transform = CATransform3DMakeRotation(.pi, 1, 0, 0)
        }
        showingFront = true
        CATransaction.commit()

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.frontFace.contents = image
            self.frontFace.transform = CATransform3DIdentity
            self.backFace.contents = nil
            self.flipContainer.transform = CATransform3DIdentity
            self.flipContainer.removeAllAnimations()
            self.showingFront = true
            self.isAnimating = false
            CATransaction.commit()
        }

        let flipAnim = CABasicAnimation(keyPath: "transform")
        flipAnim.fromValue = CATransform3DIdentity
        if horizontal {
            flipAnim.toValue = CATransform3DMakeRotation(direction * .pi, 0, 1, 0)
        } else {
            flipAnim.toValue = CATransform3DMakeRotation(direction * .pi, 1, 0, 0)
        }
        flipAnim.duration = duration
        flipAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        flipAnim.fillMode = .forwards
        flipAnim.isRemovedOnCompletion = false

        // Bring tile slightly above neighbors during flip so 3D edges never clip behind adjacent tiles
        let oldZ = self.zPosition
        self.zPosition = 10

        flipContainer.add(flipAnim, forKey: "flip3D")
        CATransaction.commit()

        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { [weak self] in
            self?.zPosition = oldZ
        }
    }

    private func performCrossfade(to image: CGImage) {
        let duration: CFTimeInterval = 0.9

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.isAnimating = false
        }

        let anim = CABasicAnimation(keyPath: "contents")
        anim.fromValue = frontFace.contents
        anim.toValue = image
        anim.duration = duration
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        frontFace.contents = image
        frontFace.add(anim, forKey: "crossfade")
        CATransaction.commit()
    }

    private func performZoomFade(to image: CGImage) {
        let duration: CFTimeInterval = 0.75

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backFace.transform = CATransform3DIdentity
        backFace.contents = image
        backFace.opacity = 0.0
        backFace.zPosition = 2
        frontFace.zPosition = 1
        CATransaction.commit()

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.frontFace.contents = image
            self.frontFace.opacity = 1.0
            self.frontFace.transform = CATransform3DIdentity
            self.backFace.contents = nil
            self.backFace.opacity = 1.0
            self.backFace.zPosition = 0
            self.backFace.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
            self.backFace.removeAllAnimations()
            self.isAnimating = false
            CATransaction.commit()
        }

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.0
        fade.toValue = 1.0

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 1.08
        scale.toValue = 1.0

        let group = CAAnimationGroup()
        group.animations = [fade, scale]
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false

        backFace.add(group, forKey: "zoomFade")
        CATransaction.commit()
    }
}
