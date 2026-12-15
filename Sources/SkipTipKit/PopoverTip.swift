// Copyright 2025–2026 Skip

import SwiftUI

#if SKIP || !canImport(TipKit)

#if SKIP
import android.content.Context
import android.os.Build
import android.view.WindowManager
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.ime
import androidx.compose.material3.MenuDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import kotlinx.coroutines.delay
#endif

// MARK: - Extension
public extension View {

    /// Shows an eligible tip in a non-modal popup attached to this view.
    ///
    /// - Parameters:
    ///   - tip: The tip to present.
    ///   - arrowEdge: The edge of the popup that points toward the modified view.
    ///   - isPresented: Indicates whether the tip is eligible for display.
    ///   - action: The handler for actions selected in the tip.
    /// - Returns: The modified view.
    func popoverTip<T: Tip>(
        _ tip: T,
        arrowEdge: Edge = .top,
        isPresented: Bool = true,
        action: @escaping (Tips.Action) -> Void = { _ in }
    ) -> some View {

        let modifier = PopoverTipModifier(
            tip: tip,
            arrowEdge: arrowEdge,
            isPresented: isPresented,
            action: action
        )

        #if SKIP_BRIDGE
        return tipComposeView(
            state: modifier.$isTipAvailable,
            environmentKeys: [modifier.$cornerRadius.key, modifier.$background.key]
        ) { environment in
            modifier.$cornerRadius.Java_syncEnvironmentSupport(environment[modifier.$cornerRadius.key])
            modifier.$background.Java_syncEnvironmentSupport(environment[modifier.$background.key])
            return modifier.tipBody(content: self)
        }
        #else
        return self.modifier(modifier)
        #endif
    }
}

// MARK: - View Modifier
struct PopoverTipModifier<T: Tip>: ViewModifier {

    // MARK: - Properties

    /// View Specific
    let tip: T
    let arrowEdge: Edge
    let isPresented: Bool
    let action: (Tips.Action) -> Void

    /// View States
    @State var isTipAvailable = false

    /// Environment
    @Environment(\.tipCornerRadius) var cornerRadius
    @Environment(\.tipBackground) var background

    private var showsTip: Bool {
        self.isPresented && self.isTipAvailable
    }

    // MARK: - View

    /// Returns the content with a popover anchored to it.
    ///
    /// - Parameter content: The content view to modify.
    /// - Returns: The modified view.
    func body(content: Content) -> some View {
        self.tipBody(content: content)
    }

    /// Adds the popup and observes the tip's eligibility.
    ///
    /// - Parameter content: The content to modify.
    /// - Returns: The modified view.
    func tipBody<V: View>(content: V) -> some View {
        content.overlay {
            if self.showsTip {
                let composer = TipPopupComposer(
                    content: TipView(self.tip, action: self.action).tipBackground(Color.clear),
                    above: self.arrowEdge == .bottom,
                    cornerRadius: self.cornerRadius,
                    background: self.background.style
                )

                #if SKIP
                ComposeView { context in
                    composer.Compose(context: context)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                #else
                ComposeView { composer }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                #endif
            }
        }
        .task(id: self.tip.id) {
            for await status in self.tip.statusUpdates {
                self.isTipAvailable = status == .available
            }
        }
    }
}

#if !SKIP_BRIDGE
#if SKIP
// MARK: - Popup Content
// SKIP @bridge
struct TipPopupComposer: ContentComposer {

    // MARK: - Properties
    let content: any View
    let above: Bool
    let cornerRadius: Double
    let background: Any?

    // MARK: - Initialization

    /// Initializes a popup anchored to a view.
    ///
    /// - Parameters:
    ///   - content: The view to display inside the bubble.
    ///   - above: Indicates whether the bubble is placed above the anchor.
    ///   - cornerRadius: The radius of the bubble's corners.
    ///   - background: The background style of the bubble.
    // SKIP @bridge
    init(content: any View, above: Bool, cornerRadius: Double, background: Any?) {
        self.content = content
        self.above = above
        self.cornerRadius = cornerRadius
        self.background = background
    }

    // MARK: - ContentComposer

    /// Anchors the popup to the bounds of the modified view.
    ///
    /// - Parameter context: The Compose context of the anchor.
    @Composable
    override func Compose(context: ComposeContext) {
        let presenter = self
        let anchorBounds = remember { mutableStateOf<Rect?>(nil) }
        let isAnchorReady = remember { mutableStateOf(false) }
        let windowFocused = LocalWindowInfo.current.isWindowFocused
        let keyboardVisible = WindowInsets.ime.getBottom(LocalDensity.current) > 0

        LaunchedEffect(anchorBounds.value, windowFocused, keyboardVisible) {
            if !isAnchorReady.value, let bounds = anchorBounds.value,
                bounds.width > 0, bounds.height > 0, windowFocused, !keyboardVisible {
                // Wait for the anchor and window to settle after a tab, sheet, or keyboard transition.
                delay(120)
                isAnchorReady.value = true
            }
        }

        Box(modifier: context.modifier.fillMaxSize().onGloballyPositioned { coordinates in
            anchorBounds.value = coordinates.boundsInWindow()
        }) {
            if isAnchorReady.value {
                presenter.popup(context: context)
            }
        }
    }

    /// Presents the tip in an Android popup.
    ///
    /// - Parameter context: The Compose context of the anchor.
    @Composable
    private func popup(context: ComposeContext) {
        let presenter = self
        let density = LocalDensity.current
        let inset = with(density) { 8.dp.roundToPx() }
        let arrowInset = with(density) { 28.dp.roundToPx() }
        let above = self.above

        let positionProvider = remember(above, inset, arrowInset) {
            TipPositionProvider(above: above, inset: inset, arrowInset: arrowInset)
        }

        Popup(
            popupPositionProvider: positionProvider,
            properties: PopupProperties(
                focusable: false,
                dismissOnBackPress: false,
                dismissOnClickOutside: false
            )
        ) {
            let window = LocalView.current.rootView
            let isWindowReady = remember(window) { mutableStateOf(false) }
            SideEffect {
                if !isWindowReady.value {
                    if let parameters = window.layoutParams as? WindowManager.LayoutParams,
                        let manager = window.context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager {
                        // Let Compose animate the bubble after the window reaches its anchor.
                        parameters.windowAnimations = android.R.style.Animation
                        if Build.VERSION.SDK_INT >= 34 {
                            parameters.setCanPlayMoveAnimation(false)
                        }
                        manager.updateViewLayout(window, parameters)
                    }
                    isWindowReady.value = true
                }
            }

            let progress = animateFloatAsState(
                targetValue: isWindowReady.value && positionProvider.isPositioned.value ? Float(1.0) : Float(0.0),
                animationSpec: tween(durationMillis: 160)
            )
            let arrowOffset = Double(positionProvider.arrowOffset.value) / Double(density.density)
            let shape = TipBubbleShape(
                above: above,
                arrowOffset: arrowOffset,
                cornerRadius: self.cornerRadius
            )
            let background: any ShapeStyle = (self.background as? any ShapeStyle) ?? Color(colorImpl: {
                MenuDefaults.containerColor
            })

            Box(modifier: Modifier.graphicsLayer {
                let fraction = progress.value
                let scale = Float(0.94) + Float(0.06) * fraction
                alpha = fraction
                scaleX = scale
                scaleY = scale
                let pivotX = size.width > 0
                    ? Float(0.5) + Float(positionProvider.arrowOffset.value) / size.width
                    : Float(0.5)
                transformOrigin = TransformOrigin(pivotFractionX: pivotX, pivotFractionY: above ? Float(1.0) : Float(0.0))
            }) {
                presenter.content
                    .frame(width: 280.0)
                    .padding(above ? Edge.Set.bottom : Edge.Set.top, TipBubbleShape.arrowHeight)
                    .background {
                        shape.fill(background)
                            .shadow(radius: 8.0, y: 3.0)
                    }
                    .padding(8.0)
                    .Compose(context: context.content())
            }
        }
    }
}

// MARK: - Bubble Shape
private struct TipBubbleShape: Shape {

    // MARK: - Properties
    static let arrowHeight: CGFloat = 8.0

    let above: Bool
    let arrowOffset: CGFloat
    let cornerRadius: CGFloat

    // MARK: - Shape

    /// Creates a single outline for the bubble and its arrow.
    ///
    /// - Parameter rect: The bounds of the bubble including its arrow.
    /// - Returns: The path used to draw the bubble and its shadow.
    func path(in rect: CGRect) -> Path {
        let arrowHeight = Self.arrowHeight
        let bubbleBounds = CGRect(
            x: rect.minX,
            y: self.above ? rect.minY : rect.minY + arrowHeight,
            width: rect.width,
            height: max(0.0, rect.height - arrowHeight)
        )

        // Overlap the arrow with the bubble so both share one outline.
        let centerX = rect.midX + self.arrowOffset
        let tipY = self.above ? rect.maxY : rect.minY
        let baseY = self.above ? bubbleBounds.maxY - 1.0 : bubbleBounds.minY + 1.0
        let arrow = Path { path in
            path.move(to: CGPoint(x: centerX - 9.0, y: baseY))
            path.addLine(to: CGPoint(x: centerX, y: tipY))
            path.addLine(to: CGPoint(x: centerX + 9.0, y: baseY))
            path.closeSubpath()
        }

        return RoundedRectangle(cornerRadius: self.cornerRadius, style: .continuous)
            .path(in: bubbleBounds)
            .union(arrow)
    }
}

// MARK: - Popup Positioning
private final class TipPositionProvider: PopupPositionProvider {

    // MARK: - Properties
    private let above: Bool
    private let inset: Int
    private let arrowInset: Int

    let arrowOffset = mutableStateOf(0)
    let isPositioned = mutableStateOf(false)

    // MARK: - Initialization

    /// Initializes a position provider for the tip popup.
    ///
    /// - Parameters:
    ///   - above: Indicates whether the popup appears above the anchor.
    ///   - inset: The popup padding in pixels.
    ///   - arrowInset: The minimum horizontal distance between the arrow center and a popup edge in pixels.
    init(above: Bool, inset: Int, arrowInset: Int) {
        self.above = above
        self.inset = inset
        self.arrowInset = arrowInset
    }

    // MARK: - PopupPositionProvider

    /// Positions the popup within the window and aligns its arrow with the anchor.
    ///
    /// - Parameters:
    ///   - anchorBounds: The bounds of the anchor in window coordinates.
    ///   - windowSize: The available window size in pixels.
    ///   - layoutDirection: The layout direction provided by Compose.
    ///   - popupContentSize: The measured popup size in pixels.
    /// - Returns: The popup origin in window coordinates.
    override func calculatePosition(
        anchorBounds: IntRect,
        windowSize: IntSize,
        layoutDirection: LayoutDirection,
        popupContentSize: IntSize
    ) -> IntOffset {

        let anchorCenterX = anchorBounds.left + anchorBounds.width / 2
        let popupHalfWidth = popupContentSize.width / 2
        let maxX = max(0, windowSize.width - popupContentSize.width)
        let x = min(max(0, anchorCenterX - popupHalfWidth), maxX)

        // Keep the arrow aimed at the anchor even when the popup shifts at a screen edge.
        let maxArrowOffset = max(0, popupHalfWidth - self.arrowInset)
        let centeredArrowOffset = anchorCenterX - x - popupHalfWidth
        self.arrowOffset.value = min(max(centeredArrowOffset, -maxArrowOffset), maxArrowOffset)

        let y = self.above
            ? anchorBounds.top - popupContentSize.height + self.inset
            : anchorBounds.bottom - self.inset
        let maxY = max(0, windowSize.height - popupContentSize.height)

        self.isPositioned.value = popupContentSize.width > 0 && popupContentSize.height > 0
        return IntOffset(x: x, y: min(max(0, y), maxY))
    }
}
#endif
#endif
#endif
