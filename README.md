# GHOOMIIIIIII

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
