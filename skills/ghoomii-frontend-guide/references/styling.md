# Styling Reference

## Core visual system

- Backgrounds are predominantly white with `AppColors.surface` used for cards, fields, and secondary containers.
- Primary accent is cobalt blue `0xFF3D6EFF`.
- Secondary accent is coral `0xFFFF6B3D`.
- Success accent is mint `0xFF1AC98E`.
- Borders are light gray and subtle; shadows are soft and low elevation.
- The app uses rounded geometry rather than sharp corners.

## Typography

- Base app font family is DM Sans.
- Headings and button titles lean on Sora.
- Monospaced numeric or metadata treatments use DM Mono through `bodyMedium`.
- Prefer the existing theme text roles from `AppTheme.lightTheme` instead of hard-coded font stacks.

Current roles:

- `displayLarge`: hero titles
- `headlineLarge`: major screen title
- `headlineMedium`: section headline or branded title
- `titleLarge`: section header
- `titleMedium`: card title and button label
- `bodyLarge`: standard body text
- `labelLarge`: metadata and secondary labels
- `bodyMedium`: compact mono metadata

## Spacing and radius

- Use `AppSpacing.screenMargin` for horizontal page padding.
- Use `AppSpacing.sectionGap` between major vertical sections.
- Reuse `AppSpacing.sm/md/lg/xl` for local layout spacing.
- Button and field corners typically use `AppRadius.btn`.
- Larger cards use `AppRadius.card`.
- Pills and chips use `AppRadius.pill`.

## Component patterns

### App bars

- Most flow screens use a white app bar with a back arrow and centered title.
- Hero detail screens may use a `SliverAppBar` with gradient imagery and overlaid text.
- Completion screens often remove the back arrow and shift emphasis to celebration or progress.

### Buttons

- Use `CustomButton` for primary bottom CTAs.
- `primary` is the default forward action.
- `secondary` is for alternate actions such as customize or back-to-home style actions.
- `success` is reserved for positive completion steps.
- Bottom CTAs usually sit inside a white container with a top border and `SafeArea`.

### Inputs

- Use `CustomTextField` for standard text inputs.
- Inputs are 52px tall, surface-colored, lightly bordered, and rounded.
- Search affordances should stay visually simple and match the current "Go" / arrow language when needed.

### Cards and map blocks

- Trip and location cards use white surfaces, soft shadows, and gradient image placeholders.
- Horizontal scrolling lists are common for recommendations, recents, and memories.
- Map areas are often represented with `SimulatedMap` and overlaid route or pin affordances.

## Motion and tone

- Motion is lightweight: `AnimatedScale`, simple expand/collapse, pulsing markers, or one focused celebration animation.
- Keep copy short, directional, and travel-product oriented.
- Prefer a polished MVP tone over enterprise or system-heavy language.
