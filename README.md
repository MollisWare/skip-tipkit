# SkipTipKit

A [Skip](https://skip.dev) library that brings Apple's [TipKit](https://developer.apple.com/documentation/tipkit) to Android.

On Apple platforms `SkipTipKit` re-exports TipKit unchanged. On Android it provides the same API surface, so one set of tips works on both platforms.

> Status: early development. Nothing here is released yet.

## Setup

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

## License

Apache 2.0 with the Skip runtime library exception, see [LICENSE.txt](LICENSE.txt).
