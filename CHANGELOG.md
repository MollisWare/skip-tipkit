## 0.0.0

Unreleased.

- `TipView` and `.popoverTip` take a non-optional `action` closure with a default, as Apple's TipKit does, so the same call compiles on both platforms.
- `Tips.Action(id:perform:_:)` with a label closure, as Apple's TipKit has.
- The Android popover is placed with a zero-height anchor overlay, because SkipUI only supports horizontal alignment guides.
