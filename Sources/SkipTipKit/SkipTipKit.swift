// Copyright 2025–2026 Skip
#if canImport(TipKit)
// On Apple platforms SkipTipKit is Apple's TipKit, unchanged.
// Rules there are written with Apple's `#Rule` macro, which needs literal comparisons and
// cannot be wrapped in a helper. On Android use `Tips.Rule.donations(of:atLeast:)` and
// `Tips.Rule.parameter(_:equals:)` behind `#if os(Android)`.
@_exported import TipKit
#endif
