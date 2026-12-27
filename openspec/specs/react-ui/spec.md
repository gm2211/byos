# React UI Specification

## Purpose

`@byos/react` owns the reusable provider settings, sign-in and picker components. Consumers bind
provider metadata and actions through props; the components stay accessible and localizable.

## Requirements

### Requirement: Sign-in and settings components render only declared, controlled methods

The connect panel SHALL render only sign-in methods that are declared and have a controller, in
provider order, filter key and subscription forms by credential mode, and keep strings overridable.
Sign-in components SHALL label their controls and dialogs, keep pending actions visible, and offer
reconnect from the expired banner. Generated CSS SHALL stay current with its source, and every token
SHALL have a fallback.

- Implementation: packages/react/src/AiConnectPanel.tsx
- Implementation: packages/react/src/AiAccountSettings.tsx
- Implementation: packages/react/src/AiPill.tsx
- Implementation: packages/react/src/AiProviderPicker.tsx
- Implementation: packages/react/src/AiQuickSettingsPanel.tsx
- Implementation: packages/react/src/AnchoredMenu.tsx
- Implementation: packages/react/src/ChatGPTMark.tsx
- Implementation: packages/react/src/CommandPalette.tsx
- Implementation: packages/react/src/CredentialModePicker.tsx
- Implementation: packages/react/src/DeviceCodeSignIn.tsx
- Implementation: packages/react/src/DialogCloseButton.tsx
- Implementation: packages/react/src/ModelEffortPicker.tsx
- Implementation: packages/react/src/PasteCodeSignIn.tsx
- Implementation: packages/react/src/SearchableSelect.tsx
- Implementation: packages/react/src/SettingsList.tsx
- Implementation: packages/react/src/SignInWithChatGPT.tsx
- Implementation: packages/react/src/hooks.ts
- Implementation: packages/react/src/icons.tsx
- Implementation: packages/react/src/index.ts
- Implementation: packages/react/src/build-css.py
- Formal: none (rendering covered by native server-render tests)
- Verify: test AiConnectPanel never renders a declared method that has no controller
- Verify: test AiConnectPanel in subscription mode hides key forms and drops key-only services
- Verify: test PasteCodeSignIn awaiting-code has a labelled password input, a hint, and an alert for errors
- Verify: test PasteCodeSignIn list layout: icon Back, one button, lock note, switch and drill-in rows, no boxes or expanders
- Verify: test CommandPaletteProvider renders its children and a closed, labelled dialog
- Verify: test generated CSS is up to date with its source

#### Scenario: A declared method without a controller

- **WHEN** a provider declares a redirect method but the consumer binds no redirect controller
- **THEN** the panel does not render that method
