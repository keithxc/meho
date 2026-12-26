import SwiftUI
import UIKit

/// Distinguishes full-height horizontal safe areas (landscape Face ID / notch iPhones)
/// from partial top-corner hardware islands (iPhone Duo folded outer cover camera + vertical
/// status bar spanning `y = 0..174`). Mirrors Silex's `SilexSideOcclusionGeometry`.
struct MehoSideOcclusionGeometry: Equatable {
    let fullHeightLeft: CGFloat
    let fullHeightRight: CGFloat
    let topCornerOcclusionRect: CGRect

    var hasTopCornerOnlySideOcclusion: Bool {
        !topCornerOcclusionRect.isNull && !topCornerOcclusionRect.isEmpty
    }

    static let none = MehoSideOcclusionGeometry(fullHeightLeft: 0, fullHeightRight: 0, topCornerOcclusionRect: .null)
}

/// Pure-public-API layout metrics covering:
/// - iPadOS 26/27 non-fullscreen window traffic lights (`.unified` / `.automatic` top-leading inset + drag bar)
/// - iPhone slab portrait & landscape
/// - iPhone Duo folded outer cover (`466×678` portrait / `678×466` landscape, top-corner occlusion reclaim)
/// - iPhone Duo unfolded inner display (`669×951` / `951×669`, 55pt R-corner clearance + regular 2-col layout)
struct MehoViewportMetrics: Equatable {
    let windowSize: CGSize
    let isPhoneIdiom: Bool
    let isCompactWidth: Bool
    let isTightHeader: Bool
    let isUltraCompact: Bool
    let hasWindowControls: Bool
    let headerTopPad: CGFloat
    let headerBottomPad: CGFloat
    let headerLeadingInset: CGFloat
    let headerTrailingInset: CGFloat
    let topCornerLeftInset: CGFloat
    let topCornerRightInset: CGFloat
    let bodyHorizontalInset: CGFloat
    let reclaimsDuoOuterLowerWidth: Bool
    let usesTwoColumnRules: Bool

    static let `default` = MehoViewportMetrics(
        windowSize: CGSize(width: 744, height: 1133),
        isPhoneIdiom: false,
        isCompactWidth: false,
        isTightHeader: false,
        isUltraCompact: false,
        hasWindowControls: false,
        headerTopPad: 0,
        headerBottomPad: 0,
        headerLeadingInset: 20,
        headerTrailingInset: 20,
        topCornerLeftInset: 0,
        topCornerRightInset: 0,
        bodyHorizontalInset: 20,
        reclaimsDuoOuterLowerWidth: false,
        usesTwoColumnRules: true
    )

    var headerContentHeight: CGFloat {
        hasWindowControls ? 38 : (isCompactWidth ? 36 : 40)
    }

    var heroLeadingInset: CGFloat {
        reclaimsDuoOuterLowerWidth ? max(bodyHorizontalInset, topCornerLeftInset + 10) : bodyHorizontalInset
    }

    var heroTrailingInset: CGFloat {
        reclaimsDuoOuterLowerWidth ? max(bodyHorizontalInset, topCornerRightInset + 10) : bodyHorizontalInset
    }

    /// Unfolded foldable-iPhone inner display (`669×951` / `951×669` with `.phone` idiom).
    static func isUnfoldedPhoneDisplay(isPhone: Bool, screenSize: CGSize) -> Bool {
        guard isPhone else { return false }
        return min(screenSize.width, screenSize.height) >= 580
    }

    /// Folded iPhone Duo outer cover display (`466×678` @3x, short wide passport ratio < 1.65).
    static func isFoldedDuoOuterDisplay(isPhone: Bool, screenSize: CGSize) -> Bool {
        guard isPhone else { return false }
        let lo = min(screenSize.width, screenSize.height)
        let hi = max(screenSize.width, screenSize.height)
        guard lo >= 445, lo < 580, hi < 760 else { return false }
        return (hi / max(1, lo)) < 1.65
    }

    /// Pure geometry resolver (unit-testable across full-screen iPad, windowed iPad, iPhone, and Duo).
    static func resolve(
        isPhone: Bool,
        windowSize: CGSize,
        screenSize: CGSize,
        safeArea: UIEdgeInsets,
        isRTL: Bool,
        barRegion: NSDirectionalEdgeInsets?,
        barTopOverride: CGFloat? = nil,
        sideOcclusion: MehoSideOcclusionGeometry = .none
    ) -> MehoViewportMetrics {
        let w = windowSize.width > 0 ? windowSize.width : 393
        let h = windowSize.height > 0 ? windowSize.height : 852
        let safeLead = isRTL ? safeArea.right : safeArea.left

        let unfoldedDuo = isUnfoldedPhoneDisplay(isPhone: isPhone, screenSize: screenSize)
        let foldedDuoOuterPortrait = isFoldedDuoOuterDisplay(isPhone: isPhone, screenSize: screenSize) && h > w

        // Determine Duo outer top-corner hardware island occlusion
        var topCornerLeft: CGFloat = 0
        var topCornerRight: CGFloat = 0
        var reclaimLower = false
        if sideOcclusion.hasTopCornerOnlySideOcclusion {
            let r = sideOcclusion.topCornerOcclusionRect
            if r.minX <= 2 { topCornerLeft = ceil(r.width) }
            if r.maxX >= w - 2 { topCornerRight = ceil(r.width) }
            reclaimLower = (topCornerLeft > 16 || topCornerRight > 16)
        } else if foldedDuoOuterPortrait && safeArea.right > 20 && safeArea.left <= 2 {
            topCornerRight = ceil(safeArea.right)
            reclaimLower = true
        } else if foldedDuoOuterPortrait && safeArea.left > 20 && safeArea.right <= 2 {
            topCornerLeft = ceil(safeArea.left)
            reclaimLower = true
        }

        let effectiveBodyWidth: CGFloat = reclaimLower ? w : max(240, w - safeArea.left - safeArea.right)
        let bodyPad: CGFloat = effectiveBodyWidth < 560 ? 16 : 20

        // Resolve iPadOS 26/27 window controls (traffic lights) or Duo R-corners
        var hasTrafficLights = false
        var headerTopPad: CGFloat = 0
        var headerBottomPad: CGFloat = 0
        var headerLead: CGFloat = bodyPad
        var headerTrail: CGFloat = bodyPad

        if unfoldedDuo {
            // Unfolded iPhone Duo has 55pt curved top R-corners; give generous top & horizontal clearance.
            headerTopPad = max(0, 22 - safeArea.top)
            headerLead = 20
            headerTrail = 20
        } else if isPhone {
            if safeArea.top < 4 && (safeArea.left > 20 || safeArea.right > 20) {
                headerTopPad = 4
            }
            if reclaimLower {
                headerLead = max(bodyPad, (isRTL ? topCornerRight : topCornerLeft) + 10)
                headerTrail = max(bodyPad, (isRTL ? topCornerLeft : topCornerRight) + 10)
            }
        } else if let reg = barRegion {
            // iPadOS 26/27 `.unified` traffic lights report leading ~66pt vs full-screen R-corners ~9.5pt.
            let extraLead = max(0, reg.leading - safeLead)
            if extraLead > 24 {
                hasTrafficLights = true
                headerLead = max(bodyPad, ceil(reg.leading) + 4)
                headerTrail = max(bodyPad, ceil(reg.trailing) + 4)
                let rawTopDelta = max(0, (barTopOverride ?? reg.top) - safeArea.top)
                headerTopPad = max(2, min(10, ceil(rawTopDelta)))
                headerBottomPad = min(4, headerTopPad)
            }
        }

        let usableHeaderWidth = max(180, (reclaimLower ? w : (w - safeArea.left - safeArea.right)) - headerLead - headerTrail)
        let isCompact = effectiveBodyWidth < 560
        let isTight = usableHeaderWidth < 400
        let isUltra = usableHeaderWidth < 330 || effectiveBodyWidth < 370
        let twoColRules = effectiveBodyWidth >= 580

        return MehoViewportMetrics(
            windowSize: CGSize(width: w, height: h),
            isPhoneIdiom: isPhone,
            isCompactWidth: isCompact,
            isTightHeader: isTight,
            isUltraCompact: isUltra,
            hasWindowControls: hasTrafficLights,
            headerTopPad: headerTopPad,
            headerBottomPad: headerBottomPad,
            headerLeadingInset: headerLead,
            headerTrailingInset: headerTrail,
            topCornerLeftInset: topCornerLeft,
            topCornerRightInset: topCornerRight,
            bodyHorizontalInset: bodyPad,
            reclaimsDuoOuterLowerWidth: reclaimLower,
            usesTwoColumnRules: twoColRules
        )
    }

    static func resolve(for view: UIView) -> MehoViewportMetrics {
        let isPhone = view.traitCollection.userInterfaceIdiom == .phone
        let winSize = view.window?.bounds.size ?? view.bounds.size
        let screenSize = view.window?.windowScene?.screen.bounds.size ?? winSize
        let safe = view.safeAreaInsets
        let isRTL = view.effectiveUserInterfaceLayoutDirection == .rightToLeft

        var barRegion: NSDirectionalEdgeInsets? = nil
        var barTopOverride: CGFloat? = nil
        #if compiler(>=6.0)
        if !isPhone, view.window != nil, view.bounds.width > 40 {
            if #available(iOS 27.1, *) {
                let r = view.directionalEdgeInsets(for: .bar(onEdge: NSDirectionalRectEdge.top, extent: 44))
                barRegion = r
                barTopOverride = r.top
            } else if #available(iOS 26.0, *) {
                barRegion = view.directionalEdgeInsets(for: .safeArea(cornerAdaptation: .horizontal))
            }
        }
        #endif

        let occlusion = resolveSideOcclusion(for: view, isPhone: isPhone, screenSize: screenSize)
        return resolve(
            isPhone: isPhone,
            windowSize: winSize,
            screenSize: screenSize,
            safeArea: safe,
            isRTL: isRTL,
            barRegion: barRegion,
            barTopOverride: barTopOverride,
            sideOcclusion: occlusion
        )
    }

    private static func resolveSideOcclusion(for view: UIView, isPhone: Bool, screenSize: CGSize) -> MehoSideOcclusionGeometry {
        let bounds = view.bounds
        let safe = view.safeAreaInsets
        guard bounds.width > 80, bounds.height > 80 else {
            return MehoSideOcclusionGeometry(fullHeightLeft: safe.left, fullHeightRight: safe.right, topCornerOcclusionRect: .null)
        }

        var topCornerRect = CGRect.null
        #if compiler(>=6.0)
        if #available(iOS 27.1, *) {
            let maxEdgeBand = bounds.width * 0.35
            for region in view.reservedRegions(kind: .occlusion) where region.isActive {
                let r = region.frame
                guard !r.isNull, !r.isEmpty, r.width < maxEdgeBand else { continue }
                let flushSide = (r.minX <= 2) || (r.maxX >= bounds.width - 2)
                let isTopPartial = r.minY <= 12 && r.maxY > 0 && r.maxY <= bounds.height * 0.45
                if flushSide && isTopPartial {
                    topCornerRect = topCornerRect.isNull ? r : topCornerRect.union(r)
                }
            }
        }
        #endif

        if !topCornerRect.isNull {
            let rightIsTopOnly = topCornerRect.maxX >= bounds.width - 2
            let leftIsTopOnly = topCornerRect.minX <= 2
            return MehoSideOcclusionGeometry(
                fullHeightLeft: leftIsTopOnly ? 0 : safe.left,
                fullHeightRight: rightIsTopOnly ? 0 : safe.right,
                topCornerOcclusionRect: topCornerRect
            )
        }

        let isDuoOuterPortrait = isFoldedDuoOuterDisplay(isPhone: isPhone, screenSize: screenSize) && bounds.height > bounds.width
        if isDuoOuterPortrait && safe.right > 20 && safe.left <= 2 {
            let fallback = CGRect(x: bounds.width - safe.right, y: 0, width: safe.right, height: 174)
            return MehoSideOcclusionGeometry(fullHeightLeft: 0, fullHeightRight: 0, topCornerOcclusionRect: fallback)
        }

        return MehoSideOcclusionGeometry(fullHeightLeft: safe.left, fullHeightRight: safe.right, topCornerOcclusionRect: .null)
    }
}

private struct MehoViewportMetricsKey: EnvironmentKey {
    static let defaultValue = MehoViewportMetrics.default
}

extension EnvironmentValues {
    var mehoMetrics: MehoViewportMetrics {
        get { self[MehoViewportMetricsKey.self] }
        set { self[MehoViewportMetricsKey.self] = newValue }
    }
}

/// Invisible UIKit probe placed in the root background to read iPadOS 26/27 window control insets,
/// iOS 27.1+ Duo occlusion regions, and `UIHingeInteraction` fold/unfold transitions.
struct MehoWindowMetricsReader: UIViewRepresentable {
    let onChange: (MehoViewportMetrics) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
        view.refreshMetrics()
    }

    final class ProbeView: UIView {
        var onChange: ((MehoViewportMetrics) -> Void)?
        private var lastMetrics: MehoViewportMetrics?
        private var hingeToken: AnyObject?

        override init(frame: CGRect) {
            super.init(frame: frame)
            attachHingeIfAvailable()
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

        private func attachHingeIfAvailable() {
            #if compiler(>=6.0)
            if #available(iOS 27.1, *) {
                var lastStatus: UIHinge.Status?
                let interaction = UIHingeInteraction { [weak self] _, update in
                    let next = update.hinge?.status
                    if next != lastStatus {
                        lastStatus = next
                        self?.setNeedsLayout()
                        self?.refreshMetrics()
                    }
                }
                addInteraction(interaction)
                hingeToken = interaction
            }
            #endif
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            refreshMetrics()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            refreshMetrics()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            refreshMetrics()
        }

        func refreshMetrics() {
            guard bounds.width > 20, bounds.height > 20 else { return }
            let next = MehoViewportMetrics.resolve(for: self)
            guard next != lastMetrics else { return }
            lastMetrics = next
            DispatchQueue.main.async { [weak self] in
                guard let self, self.lastMetrics == next else { return }
                self.onChange?(next)
            }
        }
    }
}

/// Attaches `UIWindowSceneDragInteraction` on iPad idiom so empty regions of Meho's custom
/// top header bar drag floating iPadOS windows naturally, matching Silex's `SilexDocHeaderBar`.
struct MehoWindowDragArea: UIViewRepresentable {
    func makeUIView(context: Context) -> DragView {
        DragView()
    }

    func updateUIView(_ uiView: DragView, context: Context) {}

    final class DragView: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            if UIDevice.current.userInterfaceIdiom != .phone {
                addInteraction(UIWindowSceneDragInteraction())
            }
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }
    }
}
