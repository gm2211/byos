# Model the Node built-in ban in AEL and mark modeled invariants

## Why

Specify 0.16.0 counts a passing test as coverage for ordinary requirements and reserves `Formal:`
links for requirements marked `Invariant: yes`. The browser-package Node built-in ban was enforced
only by an ESLint rule; the AEL model can check it too.

## What Changes

- `.ael/system.k` adds an external `node_builtins` component, forbids it from the six browser
  packages, and moves the Node build scripts beside those packages into a `package_build` component.
  The AEL property text of every `Formal: ael .ael` requirement changes with it.
- "Browser packages never import Node built-ins" gains `Invariant: yes`, `Formal: ael .ael` and an
  `Implementation: .ael/system.k` binding, and its text names the build-script exclusion.
- "Package boundaries follow the dependency direction" and "Command palette stays provider-free" are
  marked `Invariant: yes`; their links are unchanged.
