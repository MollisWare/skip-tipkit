// Copyright 2025–2026 Skip
import SwiftUI

#if SKIP_BRIDGE
import SkipBridge
import SkipFuseUI
#endif

#if SKIP || !canImport(TipKit)

/// What a ``TipViewStyle`` receives to draw a tip.
public struct TipViewStyleConfiguration {
    /// The tip's headline.
    public let title: Text
    /// Supporting text, if any.
    public let message: Text?
    /// The tip's image, if any.
    public let image: Image?
    /// The size of the image.
    public let imageSize: Double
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
    public init() {
    }

    public func makeBody(configuration: TipViewStyleConfiguration) -> some View {
        HStack(alignment: .top, spacing: 12.0) {
            if let image = configuration.image {
                image
                    .resizable()
                    .scaledToFit()
                    .frame(width: configuration.imageSize, height: configuration.imageSize)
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

struct TipBackgroundValue {
    let style: AnyShapeStyle?
}

struct TipStyleValue {
    let makeBody: (@MainActor (TipViewStyleConfiguration) -> AnyView)?
}

private struct TipBackgroundKey: EnvironmentKey {
    static let defaultValue = TipBackgroundValue(style: nil)
}

private struct TipStyleKey: EnvironmentKey {
    static let defaultValue = TipStyleValue(makeBody: nil)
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
    var tipBackground: TipBackgroundValue {
        get { self[TipBackgroundKey.self] }
        set { self[TipBackgroundKey.self] = newValue }
    }

    fileprivate var tipStyle: TipStyleValue {
        get { self[TipStyleKey.self] }
        set { self[TipStyleKey.self] = newValue }
    }
}

public extension View {

    /// Sets how tips in this view hierarchy are drawn.
    func tipViewStyle<S: TipViewStyle>(_ style: S) -> some View {
        let makeBody: @MainActor (TipViewStyleConfiguration) -> AnyView = { configuration in
            AnyView(style.makeBody(configuration: configuration))
        }
        return environment(\.tipStyle, TipStyleValue(makeBody: makeBody))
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
        environment(\.tipBackground, TipBackgroundValue(style: AnyShapeStyle(style)))
    }
}

/// An inline tip. Shows nothing while the tip is not eligible.
public struct TipView<T: Tip>: View {
    private let tip: T
    private let action: (Tips.Action) -> Void
    @State var isTipAvailable = false
    @Environment(\.tipImageSize) var imageSize
    @Environment(\.tipCornerRadius) var cornerRadius
    @Environment(\.tipBackground) var background
    @Environment(\.tipStyle) var customStyle

    /// Creates a view for `tip`. `action` is called when one of the tip's actions is tapped.
    public init(_ tip: T, action: @escaping (Tips.Action) -> Void = { _ in }) {
        self.tip = tip
        self.action = action
    }

    public var body: some View {
        Group {
            if self.isTipAvailable {
                tipContent
            }
        }
        .task(id: self.tip.id) {
            for await status in self.tip.statusUpdates {
                self.isTipAvailable = status == .available
            }
        }
    }

    private var tipContent: some View {
        let runtime = TipsRuntime.shared
        let configuration = TipViewStyleConfiguration(
            title: tip.title,
            message: tip.message,
            image: tip.image,
            imageSize: imageSize,
            actions: tip.actions,
            close: { runtime.invalidate(tip) },
            perform: { chosen in
                action(chosen)
                runtime.invalidate(tip, reason: .actionPerformed)
            })
        return Group {
            if let customStyle = customStyle.makeBody {
                customStyle(configuration)
            } else {
                AutomaticTipViewStyle().makeBody(configuration: configuration)
            }
        }
        .background(background.style ?? AnyShapeStyle(Color.secondary.opacity(0.12)))
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .onAppear { runtime.didDisplay(tip) }
        .onDisappear { runtime.didHide(tip) }
    }
}

#if SKIP_BRIDGE
extension TipView: SkipUIBridging {
    nonisolated public var Java_view: any SkipUI.View {
        SkipBridge.assumeMainActorUnchecked {
            tipComposeView(
                state: self.$isTipAvailable,
                environmentKeys: [
                    self.$imageSize.key,
                    self.$cornerRadius.key,
                    self.$background.key,
                    self.$customStyle.key
                ]
            ) { environment in
                self.$imageSize.Java_syncEnvironmentSupport(environment[self.$imageSize.key])
                self.$cornerRadius.Java_syncEnvironmentSupport(environment[self.$cornerRadius.key])
                self.$background.Java_syncEnvironmentSupport(environment[self.$background.key])
                self.$customStyle.Java_syncEnvironmentSupport(environment[self.$customStyle.key])
                return self.body
            }
            .Java_viewOrEmpty
        }
    }
}
#endif
#endif
