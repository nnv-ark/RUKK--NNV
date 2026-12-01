# RUKK: pointers

- Terms (use them exactly in code and prose): `GLOSSARY.md`
- Build & test: `swift build && swift test` (SwiftPM library); app target: `xcodebuild -project RUKK.xcodeproj -scheme RUKK -destination 'platform=macOS' build CODE_SIGNING_ALLOWED=NO`
- Translations: every UI string needs `en` in `App/Localizable.xcstrings`; after an app build run `scripts/check-translations.py <derivedDataPath>` (CI does). Known gaps: `scripts/untranslated-baseline.json`, which may only shrink.
- Rules for contributors: `CONTRIBUTING.md` (Decimal money, derived totals, no `try!`/`try?` in production paths)
- Release history and App Store steps: `docs/appstore-*.md`
- Shared company registry and Sameign live in FyrirtaekiKit (github.com/nnv-ark/FyrirtaekiKit, by tag); the wire format with Bill To Book is `Sources/RUKK/Link/RukkEnvelope.swift` and must change in both apps together.
