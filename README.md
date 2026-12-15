# SkipTipKit

A [Skip](https://skip.dev) library that brings Apple's [TipKit](https://developer.apple.com/documentation/tipkit) to Android.

On Apple platforms `SkipTipKit` re-exports TipKit unchanged. On Android it provides the same API surface, so one set of tips, written once in Swift, works on both platforms.

> Status: early development. Nothing here is released yet.

## Setup

Add the package and the product to the target that shows tips. Nothing else is needed: no Android resources, no manifest entries, no Gradle changes, no `skip.yml` changes in your app.

```swift
dependencies: [
    .package(url: "https://github.com/MollisWare/skip-tipkit.git", from: "0.1.0"),
],
targets: [
    .target(name: "MyTarget", dependencies: [
        .product(name: "SkipTipKit", package: "skip-tipkit")
    ])
]
```

`SkipTipKit` is a native (Fuse) Skip module, because tips are Swift types that your app conforms to. Your app module must therefore also be a native Skip module.

Then, in every file that uses tips, `import SkipTipKit` instead of `import TipKit`. Call `Tips.configure` once at launch, exactly as on iOS:

```swift
import SkipTipKit

@main struct MyApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
    init() {
        try? Tips.configure([.displayFrequency(.hourly)])
    }
}
```

## Use

The code is the same as with TipKit:

```swift
struct FavoritesTip: Tip {
    var title: Text { Text("Save your favorites") }
    var message: Text? { Text("Tap the heart to find this again.") }
    var image: Image? { Image(systemName: "heart") }
}

struct ContentView: View {
    private let tip = FavoritesTip()

    var body: some View {
        VStack {
            TipView(tip)              // an inline tip
            HeartButton()
                .popoverTip(tip)      // or a popover next to a view
        }
    }
}
```

Supported: `Tip` (title, message, image, actions, rules, options), `TipView`, `.popoverTip`, `Tips.Action`, `Tips.MaxDisplayCount`, `Tips.IgnoresDisplayFrequency`, `Tips.configure` with `.displayFrequency`, `Tips.resetDatastore`, the testing helpers `showAllTipsForTesting`, `hideAllTipsForTesting` and `showTipsForTesting`, `tip.invalidate(reason:)`, `tip.status` and `tip.statusUpdates`, and the look modifiers `.tipBackground`, `.tipCornerRadius`, `.tipImageSize` and `.tipViewStyle`.

Tip state is kept in `UserDefaults`, so it survives launches without any setup.

## Actions

Write tip actions with the closure form, which exists on both platforms:

```swift
var actions: [Tips.Action] {
    [Tips.Action(id: "open") { Text("Open settings") }]
}
...
TipView(tip) { action in
    if action.id == "open" { showSettings = true }
}
```

Handle the tap in the `action` closure of `TipView` or `.popoverTip`. A `perform:` closure on `Tips.Action` itself is accepted for source compatibility but only runs on Apple platforms.

## Rules

Apple writes rules with the `#Rule` macro, which cannot be wrapped or re-implemented outside Apple's toolchain. Android has `Tips.Rule.parameter(_:equals:)` and `Tips.Rule.donations(of:atLeast:)` instead. To keep one code base, either keep each tip's condition in your own code and pass it in (the simplest option, and what works the same everywhere), for example:

```swift
if isEligible { TipView(tip) }
```

or put the platform-specific rule behind `#if os(Android)`.

## Differences on Android

- **Popovers are an overlay.** SkipUI has no SwiftUI popover, so `.popoverTip` draws a bubble with an arrow as an overlay of the view it is attached to. It takes no layout space and floats over what follows. Attach it to a view in the page content, not to a toolbar item, and not inside a container that clips its children, which would clip the bubble too. `arrowEdge: .bottom` puts the bubble above the view; any other value puts it below.
- **No `#Rule` macro**, see Rules above.
- **Look.** The default look matches TipKit's. Use `.tipBackground`, `.tipCornerRadius` and `.tipViewStyle` to restyle tips; they behave the same on both platforms.

## Testing

`Tips.showAllTipsForTesting()` and `Tips.hideAllTipsForTesting()` force tips on or off in a test or a preview, and `Tips.resetDatastore()` forgets all tip state. Call them before `Tips.configure`.

## License

Apache 2.0 with the Skip runtime library exception, see [LICENSE.txt](LICENSE.txt).
