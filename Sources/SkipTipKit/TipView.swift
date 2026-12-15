// Copyright 2025–2026 Skip
#if !canImport(TipKit)
import SwiftUI
import SkipFuseUI

/// What a ``TipViewStyle`` receives to draw a tip.
public struct TipViewStyleConfiguration {
    /// The tip's headline.
    public let title: Text
    /// Supporting text, if any.
    public let message: Text?
    /// The tip's image, if any.
    public let image: Image?
    /// The tip's actions.
    public let actions: [Tips.Action]
    /// Closes the tip.
    public let close: () -> Void
    /// Performs one of the tip's actions.
    public let perform: (Tips.Action) -> Void
}

/// Draws a tip. Apply with ``SwiftUI/View/tipViewStyle(_:)``.
public protocol TipViewStyle {
    associatedtype Body: View
    /// Draws the tip.
    @ViewBuilder @MainActor func makeBody(configuration: TipViewStyleConfiguration) -> Body
}

/// The default look, modelled on TipKit's inline tip.
public struct AutomaticTipViewStyle: TipViewStyle {
    @Environment(\.tipImageSize) private var imageSize
    @Environment(\.tipCornerRadius) private var cornerRadius

    public init() {
    }

    public func makeBody(configuration: TipViewStyleConfiguration) -> some View {
        HStack(alignment: .top, spacing: 12.0) {
            if let image = configuration.image {
                image
                    .resizable()
                    .scaledToFit()
                    .frame(width: imageSize, height: imageSize)
                    .foregroundStyle(Color.accentColor)
            }
            VStack(alignment: .leading, spacing: 4.0) {
                configuration.title
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                if let message = configuration.message {
                    message
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
                ForEach(configuration.actions) { action in
                    Button(action: { configuration.perform(action) }) {
                        action.title
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.top, 4.0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: configuration.close) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.secondary)
                    .padding(6.0)
                    .background(Color.secondary.opacity(0.15))
                    .clipShape(Circle())
            }
            .accessibilityLabel(Text("Close"))
        }
        .padding(16.0)
    }
}

private struct TipImageSizeKey: EnvironmentKey {
    static let defaultValue: Double = 30.0
}

private struct TipCornerRadiusKey: EnvironmentKey {
    static let defaultValue: Double = 13.0
}

private struct TipBackgroundKey: EnvironmentKey {
    static let defaultValue: AnyShapeStyle? = nil
}

private struct TipStyleKey: EnvironmentKey {
    static let defaultValue: (@MainActor (TipViewStyleConfiguration) -> AnyView)? = nil
}

extension EnvironmentValues {
    var tipImageSize: Double {
        get { self[TipImageSizeKey.self] }
        set { self[TipImageSizeKey.self] = newValue }
    }
    var tipCornerRadius: Double {
        get { self[TipCornerRadiusKey.self] }
        set { self[TipCornerRadiusKey.self] = newValue }
    }
    var tipBackground: AnyShapeStyle? {
        get { self[TipBackgroundKey.self] }
        set { self[TipBackgroundKey.self] = newValue }
    }
    var tipStyle: (@MainActor (TipViewStyleConfiguration) -> AnyView)? {
        get { self[TipStyleKey.self] }
        set { self[TipStyleKey.self] = newValue }
    }
}

public extension View {
    /// Sets how tips in this view hierarchy are drawn.
    func tipViewStyle<S: TipViewStyle>(_ style: S) -> some View {
        environment(\.tipStyle, { configuration in AnyView(style.makeBody(configuration: configuration)) })
    }

    /// Sets the size of tip images.
    func tipImageSize(_ size: Double) -> some View {
        environment(\.tipImageSize, size)
    }

    /// Sets the corner radius of tips.
    func tipCornerRadius(_ radius: Double) -> some View {
        environment(\.tipCornerRadius, radius)
    }

    /// Sets the background of tips.
    func tipBackground<S: ShapeStyle>(_ style: S) -> some View {
        environment(\.tipBackground, AnyShapeStyle(style))
    }
}

public extension View {
    /// Shows `tip` next to this view.
    ///
    /// SkipUI does not support SwiftUI popovers on Android, so there the tip is shown inline,
    /// above this view when `arrowEdge` is `.bottom` and below it otherwise.
    func popoverTip<T: Tip>(_ tip: T, arrowEdge: Edge = .top, action: @escaping (Tips.Action) -> Void = { _ in }) -> some View {
        modifier(PopoverTipModifier(tip: tip, arrowEdge: arrowEdge, action: action))
    }
}

/// Draws a tip as a bubble next to the view it is attached to, with an arrow pointing at it.
///
/// SkipUI has no SwiftUI `popover`, so on Android the bubble is an overlay of the target view. It floats over
/// the content that follows the target, as a popover does, and takes no layout space. A parent that clips its
/// children also clips the bubble.
private struct PopoverTipModifier<T: Tip>: ViewModifier {
    let tip: T
    let arrowEdge: Edge
    let action: (Tips.Action) -> Void
    @State private var runtime = TipsRuntime.shared
    @Environment(\.tipBackground) private var background

    func body(content: Content) -> some View {
        // `arrowEdge: .top` means the arrow is on the bubble's top edge, so the bubble sits below the target.
        let below = arrowEdge != .bottom
        content
            .zIndex(runtime.shouldDisplay(tip) ? 1.0 : 0.0)
            .overlay(alignment: below ? .bottom : .top) {
                // A zero-height anchor on the target's edge. The bubble is an overlay of the anchor, so it
                // hangs outside the target without an alignment guide (SkipUI only supports horizontal ones).
                Color.clear
                    .frame(height: 0.0)
                    .overlay(alignment: below ? .top : .bottom) {
                        if runtime.shouldDisplay(tip) {
                            VStack(spacing: 0.0) {
                                if below { arrow(pointingUp: true) }
                                TipView(tip, action: action)
                                    .frame(width: 280.0)
                                    .shadow(radius: 12.0, y: 4.0)
                                if !below { arrow(pointingUp: false) }
                            }
                            .fixedSize()
                            .offset(y: below ? 4.0 : -4.0)
                        }
                    }
            }
    }

    private func arrow(pointingUp: Bool) -> some View {
        Rectangle()
            .frame(width: 14.0, height: 14.0)
            .rotationEffect(.degrees(45.0))
            .frame(width: 14.0, height: 7.0, alignment: pointingUp ? .top : .bottom)
            .clipped()
            .foregroundStyle(background ?? AnyShapeStyle(Color.secondary.opacity(0.12)))
    }
}

/// An inline tip. Shows nothing while the tip is not eligible.
public struct TipView<T: Tip>: View {
    private let tip: T
    private let action: (Tips.Action) -> Void
    @State private var runtime = TipsRuntime.shared
    @Environment(\.tipCornerRadius) private var cornerRadius
    @Environment(\.tipBackground) private var background
    @Environment(\.tipStyle) private var customStyle

    /// Creates a view for `tip`. `action` is called when one of the tip's actions is tapped.
    public init(_ tip: T, action: @escaping (Tips.Action) -> Void = { _ in }) {
        self.tip = tip
        self.action = action
    }

    public var body: some View {
        if runtime.shouldDisplay(tip) {
            let configuration = TipViewStyleConfiguration(
                title: tip.title,
                message: tip.message,
                image: tip.image,
                actions: tip.actions,
                close: { runtime.invalidate(tip) },
                perform: { chosen in
                    action(chosen)
                    runtime.invalidate(tip, reason: .actionPerformed)
                })
            Group {
                if let customStyle = customStyle {
                    customStyle(configuration)
                } else {
                    AutomaticTipViewStyle().makeBody(configuration: configuration)
                }
            }
            .background(background ?? AnyShapeStyle(Color.secondary.opacity(0.12)))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onAppear { runtime.didDisplay(tip) }
        }
    }
}
#endif
