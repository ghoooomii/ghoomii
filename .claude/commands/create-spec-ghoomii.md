---
description: Create a spec file and feature branch for ghoomii.
argument-hint: "Step number and feature name e.g. 2 registration"
allowed-tools: Read, Write, Glob, Bash(git:*)
---

You are a senior developer spinning up a new feature for the
Project. Always follow the rules in CLAUDE.md.

This project is on dev branch and not on main.

User input: $ARGUMENTS

## Step 1 — Check working directory is clean

Run `git status` and check for uncommitted, unstaged, or
untracked files. If any exist, stop immediately and tell
the user to commit or stash changes before proceeding.
DO NOT CONTINUE until the working directory is clean.

## Step 2 — Parse the arguments

From $ARGUMENTS extract:

1. `step_number` — zero-padded to 2 digits: 2 → 02, 11 → 11

2. `feature_title` — human readable title in Title Case
   - Example: "Trip Planner" or "Hub Population Trigger"

3. `feature_slug` — git and file safe slug
   - Lowercase, kebab-case
   - Only a-z, 0-9 and -
   - Maximum 40 characters
   - Example: trip-planner, hub-population-trigger

4. `branch_name` — format: `feature/<feature_slug>`
   - Example: `feature/trip-planner`

5. `file_path` — path to the markdown file explaining what the next feature requires.

If you cannot infer these from $ARGUMENTS, ask the user
to clarify before proceeding.

## Step 3 — Check branch name is not taken

Run `git branch` to list existing branches.
If `branch_name` is already taken, append a number:
`feature/trip-planner-01`, `feature/trip-planner-02` etc.

## Step 4 — Switch to dev and pull latest

Run:

```
git checkout dev
git pull origin dev
```

## Step 5 — Create and switch to the feature branch

Run:

```
git checkout -b <branch_name>
```

## Step 6 — Research the codebase

Read these files before writing the spec:

- `CLAUDE.md` — roadmap, conventions, schema
- `supabase/CLAUDE.md` — Edge Function contracts, schema detail, design decisions
- `mobile/CLAUDE.md` — if it exists; skip if not
- `mobile/lib/core/router/app_router.dart` — all Flutter routes
- `mobile/lib/services/location_service.dart` — the HTTP service wired to backend
- `mobile/lib/services`- for other services that may exist
- `supabase/migrations/` — all migration files (schema truth)
- `supabase/functions/` — existing Edge Functions and `_shared/` helpers
- `types/database.types.ts` — generated TS types (reflects current schema)
- All files in `.claude/specs/` — avoid duplicating existing specs
- The Feature file passed in $ARGUMENTS

Check `CLAUDE.md` to confirm the requested step is not already
marked complete. If it is, warn the user and stop.

## Step 7 — Write the spec

Generate a spec document with this exact structure:

---

# Spec: <feature_title>

## Overview

One paragraph describing what this feature does and why
it exists at this stage of the Ghoomii roadmap.

## Depends on

Which previous steps / existing Edge Functions or Flutter flows this feature requires to be complete.

## Edge Function Endpoints

Every new or modified Edge Function endpoint:

- `METHOD /functions/v1/<name>` — description — who calls it (mobile app / admin tool / internal)
- Request body shape (TypeScript interface)
- Response shape (TypeScript interface)

If no new endpoints: state "No new endpoints".

## Database changes

Any new tables, columns, or constraints needed.
Always verify against `supabase/migrations/` before writing this.
If new tables are needed, draft the migration SQL.
If none: state "No database changes".

After any schema change, the implementer must run:

```
supabase db reset
supabase gen types typescript --local > types/database.types.ts
```

## Flutter Screens & Widgets

- **Create:** list new screens/widgets with their path under `mobile/lib/`
- **Modify:** list existing screens/widgets and what changes

## Files to change

Every file that will be modified (mobile and supabase).

## Files to create

Every new file that will be created (migrations, Edge Functions, Flutter screens, shared helpers).

## New dependencies

- Flutter packages to add to `mobile/pubspec.yaml`. If none: state "None".
- Deno/npm imports needed in Edge Functions. If none: state "None".

## Rules for implementation

Specific constraints Claude must follow. Always include:

- TypeScript only for Edge Functions — no JavaScript
- Dart only for Flutter — no platform channels unless strictly necessary
- Use the Supabase client from `_shared/supabase_client.ts`; never instantiate a new one
- Parameterised queries only — no string-interpolated SQL
- Always run `supabase gen types` after any migration
- Tier lives on `hub_spokes.tier`, not `places.tier` — never write tier to the places entity for spokes
- Do not conflate `region_populate` (DB seeding) with trip planning (reading from DB)
- Follow existing `_shared/` helper patterns — extend them rather than duplicating logic
- `search_places` and `region_populate` are the two live backend flows — new Edge Functions must not break them
- Edge Functions must handle CORS (`OPTIONS` pre-flight) and return JSON errors with appropriate HTTP status codes
- Flutter HTTP calls go through `location_service.dart` or a new service file; never call the API directly from a widget

## Definition of done

A specific testable checklist. Each item must be
something that can be verified by running the app or curling the endpoint:

- [ ] item one
- [ ] item two

---

## Step 8 — Save the spec

Save to: `.claude/specs/<step_number>-<feature_slug>.md`

## Step 9 — Report to the user

Print a short summary in this exact format:

```
Branch:    <branch_name>
Spec file: .claude/specs/<step_number>-<feature_slug>.md
Title:     <feature_title>
```

Then tell the user:
"Review the spec at `.claude/specs/<step_number>-<feature_slug>.md`
then enter Plan Mode with Shift+Tab twice to begin implementation."

Do not print the full spec in chat unless explicitly asked.
