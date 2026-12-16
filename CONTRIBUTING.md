# Contributing to ZoneSnap

Thank you for your interest in contributing to **ZoneSnap**!

## Project Philosophy

1. **Zero external dependencies** where native macOS frameworks (`AppKit`, `SwiftUI`, `Carbon`, `ApplicationServices`, `ServiceManagement`) do the job cleanly.
2. **Keep `ZoneSnapCore` pure and testable**: Business logic (geometry, grid splitting, matching, memory persistence) belongs in `Sources/ZoneSnapCore` with unit tests in `Tests/ZoneSnapCoreTests`.
3. **Never require disabling SIP**: All core features must work on stock macOS with standard Accessibility permission.

## Development Workflow

```bash
swift test
./scripts/build-app.sh
open dist/ZoneSnap.app
```

## Contributing Virtual Desktops (macOS Spaces) Support

v0.1 intentionally focuses on single- and multi-monitor workflows on the active Space so the codebase remains predictable and public-API compliant. If you'd like to contribute optional Spaces support:
- Keep it opt-in behind a toggle in `AppSettings`.
- Isolate any Space-detection or cross-Space movement behind a dedicated protocol/service inside `Sources/ZoneSnapApp/System/` so the core `WindowMatcher` and `MemoryStore` stay clean.
- Document any macOS version caveats clearly in `README.md`.
