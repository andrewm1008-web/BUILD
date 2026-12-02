# Native source verification

- 16 Swift files parsed without syntax-tree errors.
- Xcode project property list: validated with plutil.
- Privacy manifest: valid property list.
- Shared scheme: valid XML.
- All app Swift files referenced by the project.
- Asset manifests: valid JSON; RGB 1024x1024 app icon.
- Supplied plan: 84 entries, 61 distances, no inferred race date.
- No photographic content in native views.
- Swift compilation, package tests, simulator and device verification: NOT RUN — Xcode/iOS SDK unavailable.
- Existing website: unchanged.

Tree-sitter checks syntax only. It does not type-check Swift or SwiftUI, confirm iOS SDK availability, or prove runtime behaviour.
