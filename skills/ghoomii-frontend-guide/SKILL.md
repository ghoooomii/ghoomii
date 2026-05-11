---
name: ghoomii-frontend-guide
description: Frontend implementation guide for the Ghoomii Flutter app. Use when Codex needs to create or update screens, shared widgets, navigation, or service integration in `mobile/lib/`, especially for preserving the app's existing visual styling, API calling patterns, and user flow from discovery through trip completion.
---

# Ghoomii Frontend Guide

Use this skill to keep new frontend work aligned with the current Flutter app instead of introducing a new design system or architecture.

## Working Rules

1. Start from existing patterns in `mobile/lib/core/theme/`, `mobile/lib/shared/widgets/`, `mobile/lib/services/`, and `mobile/lib/features/`.
2. Preserve the current bright, travel-product visual language: white backgrounds, blue primary accents, coral secondary accents, rounded cards, and lightweight gradients.
3. Prefer shared building blocks before adding one-off UI primitives.
4. Keep route changes in `mobile/lib/core/router/app_router.dart` and use `go_router` consistently for named flow screens.
5. Keep service calls in `mobile/lib/services/` and let screens coordinate user input, loading state, and navigation.

## Implementation Checklist

1. Read [references/styling.md](references/styling.md) before changing layout, typography, spacing, cards, chips, buttons, or screen chrome.
2. Read [references/api-and-state.md](references/api-and-state.md) before adding or changing network calls, request payloads, or service methods.
3. Read [references/flow.md](references/flow.md) before changing route order, CTA targets, or any screen that sits inside the trip lifecycle.
4. Reuse theme tokens and shared widgets where possible. Only add new shared widgets when the same pattern is likely to appear in multiple screens.
5. Keep copy short and product-oriented. CTAs are brief and directional.

## Default Build Pattern

For a new screen:

1. Add or update the route in `mobile/lib/core/router/app_router.dart`.
2. Compose the screen from `Scaffold`, theme text styles, `AppSpacing`, `AppRadius`, and shared widgets.
3. Add service methods in `mobile/lib/services/` if the screen needs API data.
4. Trigger navigation with `context.push`, `context.pop`, or `context.go` depending on whether the screen advances, returns, or resets the flow.
5. Keep mock data and placeholders visually consistent with nearby screens until real backend wiring exists.

## Guardrails

- Do not introduce a separate color palette, typography scale, or spacing system.
- Do not bypass shared widgets for common controls unless the existing widget is clearly the wrong abstraction.
- Do not scatter raw endpoint strings across screens; centralize them in services and config.
- Do not mix unrelated navigation styles on the main trip flow without a reason.
- Do not add heavy state management patterns unless the existing direct-screen orchestration is no longer sufficient.
