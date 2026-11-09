# PasscodeKit - AGENTS.md

## Project Overview
PasscodeKit is a lightweight, easy-to-use in-app passcode framework for iOS. It provides complete passcode management (create, change, remove, authenticate) with biometric authentication support (Face ID, Touch ID, Optic ID), both at the app level and per-view-controller level.

## Guides (MANDATORY)
Read `~/Agents/Guides/xcode-project-guide.md` in full before planning or editing anything.

Read these in full before touching the matching code:
- Swift style (`.swift`): `~/Agents/Style/swift-swiftui-style-guide.md`
- Accessibility (UI code, XIBs, storyboards): `~/Agents/Guides/accessibility-guide.md`

## Localization (MANDATORY)
- All user-facing strings must be localized into every language the project supports
- Load localized strings through the framework's provided resource bundle accessor, never the main bundle

## Testing (MANDATORY)
No test targets exist in this project.
