// Copyright 2025–2026 Skip
// SPDX-License-Identifier: MPL-2.0

import SwiftUI

#if !SKIP_BRIDGE
#if SKIP
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember

// SKIP @bridge
final class TipViewComposer: ContentComposer {
    private let createState: () -> StateSupport
    private let environmentKeys: [String]
    private let body: (StateSupport, [String: EnvironmentSupport]) -> any View

    /// Initializes a composer for a Swift view with state and environment properties.
    ///
    /// - Parameters:
    ///   - createState: The factory for the view's state.
    ///   - environmentKeys: The keys of the environment properties the view reads.
    ///   - body: The closure that builds the view from its state and environment.
    // SKIP @bridge
    init(
        createState: @escaping () -> StateSupport,
        environmentKeys: [String],
        body: @escaping (StateSupport, [String: EnvironmentSupport]) -> any View
    ) {
        self.createState = createState
        self.environmentKeys = environmentKeys
        self.body = body
    }

    /// Composes the view using the current environment and remembered state.
    ///
    /// - Parameter context: The context in which to compose the view.
    @Composable
    override func Compose(context: ComposeContext) {
        let state = remember { self.createState() }
        state.access()

        var environment: [String: EnvironmentSupport] = [:]
        for key in self.environmentKeys {
            if let value = EnvironmentValues.shared.bridged(key: key) {
                environment[key] = value
            }
        }

        self.body(state, environment).Compose(context: context)
    }
}
#endif
#endif

#if SKIP_BRIDGE
import SkipBridge
import SkipFuseUI

/// Composes a Swift view while retaining its state across Compose recompositions.
///
/// - Parameters:
///   - state: The view's state binding.
///   - environmentKeys: The keys of the environment properties the view reads.
///   - body: The closure that builds the Swift view using the current environment.
/// - Returns: The composable Swift view.
@MainActor
func tipComposeView(
    state: Binding<Bool>,
    environmentKeys: [String],
    body: @escaping @MainActor ([String: EnvironmentSupport]) -> any View
) -> ComposeView {

    let composer = TipViewComposer(
        createState: { state.valueBox!.Java_initStateSupport() },
        environmentKeys: environmentKeys,
        body: { support, environment in
            SkipBridge.assumeMainActorUnchecked {
                state.valueBox!.Java_syncStateSupport(support)
                return body(environment)
            }
        }
    )

    return ComposeView { composer }
}
#endif
