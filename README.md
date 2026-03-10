# GHOOMIIIIIII

# IMPORTANTTT NOTICEEEE FOR WORKING ON PROJECT AS A TEAM

## 1 make sure you have installed:

    Docker
    Supabase CLI
    Flutter

### get supabase CLI from:

    mac : https://supabase.com/docs/guides/local-development/cli/getting-started?queryGroups=platform&platform=macos
    windows :   scoop bucket add supabase https://github.com/supabase/scoop-bucket.git
                scoop install supabase

### you need to install scoop for downloading the CLI

## 2 Login to supabase in terminal

    supabase login

    supabase link --project-ref YOUR_PROJECT_REF

### Supabase Dashboard

    Settings → General → Project Reference

## 3 Sync the database

    supabase start
    supabase db reset

# Daily Development Workflow

From now on, development should follow this pattern.

When adding a table or schema change

## Developer A:

### supabase migration new add_route_tables

Edit migration SQL.

Run locally:

### supabase db reset

Then commit:

    git add .
    git commit -m "add route tables"
    git push

Developer B

Pull changes:

git pull
supabase db reset

Now their local DB matches.

1. Important Rule

Never edit tables in the dashboard.

Always modify schema through:

supabase/migrations

Otherwise the schema becomes inconsistent across machines.

# Edge Function Collaboration

Edge functions are already version-controlled.

Example:

supabase/functions/get_places/index.ts

When you push:

git push

your teammate gets the updated backend logic.

1.  Deploying Backend Functions

After writing an edge function:

supabase functions deploy get_places

Now the cloud backend updates.

# Normal Flow (Every Feature)

    Let’s say someone builds Flutter map.

## 1️⃣ Create feature branch (from dev)

    git checkout dev
    git pull
    git checkout -b feature/flutter-map

### Work… commit… push:

    git add .
    git commit -m "Add flutter map screen"
    git push origin feature/flutter-map

## 2️⃣ Open Pull Request (PR)

On GitHub:

    Compare: feature/flutter-map

    Base: dev

    Click:

    👉 Create Pull Request

    Review → Merge.

Now code is in dev.

🧪 dev branch = testing / integration

Everyone merges features into dev.

You test the app.

When dev is stable:

## 3️⃣ dev → main (release)

On GitHub:

    Go to Pull Requests

    New Pull Request

    Compare: dev

    Base: main

Click:

    ll Request

Now main has everything from dev.
