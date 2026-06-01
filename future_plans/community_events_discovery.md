# Community & Events Discovery

## Core Idea

A location-anchored social layer inside Ghoomii — not tied to trip planning. When a user is in a city, they can discover what's happening nearby (carnivals, shows, local fairs, meetups) and find other travelers or locals to join them. Works independently of the trip planner.

---

## Why It Fits Ghoomii

- Travelers in a T1 city are already in "what do I do here" mode
- Google and Eventbrite cover India tier-2 cities poorly — real gap
- Complements the route-picker feature: before/after a day trip, what's on tonight?
- Doesn't require trip planning — standalone entry point that widens the user base

---

## Feature Breakdown

### 1. Event Discovery Feed
- Location-based feed of events in the current T1 city
- Categories: concerts, carnivals, local fairs, food festivals, markets, shows, nightlife
- Each event card: name, date/time, venue, distance, "who else is going" count
- Filter by: date, category, free vs paid

### 2. Event Creation (UGC)
- Any user can post an event
- Fields: title, description, location (map pin), date/time, category, ticket link (optional)
- Events expire automatically after end time
- Report/flag for moderation

### 3. "Who's Going" / Join Thread
- Each event has a lightweight join list + comment thread
- Users can mark "I'm going" — visible to others
- Optional: DM other attendees (requires auth + profile)

### 4. Community Hangout Requests
- Separate from events — more casual
- "Looking to explore Varanasi ghats tomorrow morning, anyone want to join?"
- Post: activity, time, max people, vibe tags (solo-friendly, group, family, etc.)
- Expires after the time passes

### 5. Groups (longer term)
- Persistent groups around interests: hiking, photography, backpacking on a budget
- Location-tagged or interest-tagged
- Group feed, group events, group chat

---

## Event Types

### A. External / Real-World Events (pulled in)
Events already happening that Ghoomii surfaces:
- Concerts, comedy shows, theatre — **BookMyShow API**, Insider.in, Paytm Insider
- Festivals, fairs, cultural events — **Google Events** + manual curation
- Social media posts — Instagram location tags, Facebook Events (public) parsed via their APIs or scraped
- LLM-assisted categorization to normalize event text from different sources into consistent categories
- Dedup logic needed: same event may appear across BookMyShow + Instagram + a user post

### B. User-Created Events & Parties
Events that users themselves create and host:
- **Private parties**: invite-only, host controls guest list, RSVP required
- **Open events**: anyone nearby can see and join (max capacity optional)
- **Casual hangouts**: low-friction, no RSVP — just "I'll be at X café at 7pm, join if you want"
- Fields: title, description, vibe (chill / party / adventure / cultural), location pin, date/time, max people, cover charge (optional), photos
- Host can promote their event — shows up in the Nearby feed for city users
- Host dashboard: see who's coming, send updates, cancel event

### C. Recurring & Local Business Events
- Weekly markets, open mic nights, rooftop sundowners that happen regularly
- Local businesses can claim and post their recurring events (future monetization angle)
- Auto-resurface: recurring events re-post themselves each cycle

---

## Data & Content Sourcing Strategy

### Phase 1 — Manual + UGC seed
- Manually curate major recurring events for top T1 cities (Manali, Jaipur, Varanasi, Goa, etc.)
- Allow users to post events and parties from day one
- Focus on cities where Ghoomii already has strong spoke data

### Phase 2 — External API ingestion
- BookMyShow API for ticketed events (concerts, shows, sports)
- Insider.in + Paytm Insider as secondary sources
- Google Events integration where available
- Instagram public location posts + Facebook Events via Graph API
- Edge Function pipeline: fetch → normalize → dedup → upsert into `events` table
- LLM categorization pass on raw event text

### Phase 3 — Community-verified
- Upvote/confirm system: "3 people confirmed this is happening"
- Recurring events auto-resurface (weekly market, monthly fair)
- Verified badge for manually curated or partner-sourced content

---

## Auth Dependency

This feature **requires auth**. Auth unlocks:
- Persistent "I'm going" state
- Join requests and DMs
- Event ownership and moderation
- User profiles for trust/safety

Auth should be built before this feature ships.

---

## Trust & Safety Considerations

- All hangout posts are public by default but pseudonymous until profile is set up
- Report button on every event and hangout post
- Auto-expire hangout requests after the time passes (no stale zombie posts)
- Rate-limit event creation per user to prevent spam
- Verified events badge for manually curated or partner-sourced content

---

## How It Surfaces in the App

- New bottom nav tab: "Nearby" or "Scene" — accessible without a trip open
- Also surfaced contextually: at the end of a day's itinerary, show "Tonight in [city]"
- Push notification opt-in: "Events near you this weekend"

---

## Tech Stack Fit

| Concern | Approach |
|---|---|
| Event storage | New `events` table in Supabase Postgres |
| Hangout requests | New `hangouts` table, expires_at column, auto-cleanup via pg_cron |
| Real-time "who's going" | Supabase Realtime subscriptions |
| Location query | PostGIS `ST_DWithin` on event coordinates |
| Push notifications | Supabase + FCM (Firebase Cloud Messaging) |
| Moderation | Flag table + manual review queue in Studio |

---

## Open Questions

- Do events show to non-logged-in users (browse only) or require auth to view?
- Is the primary audience travelers passing through, or locals too?
- Should hangout requests be city-scoped or coordinate-radius scoped?
- Monetization angle: promoted events from local businesses?

---

## Rough Build Order

1. **Auth** (hard blocker for everything below)
2. `events` table + migration + types — fields for `source` (user | bookmyshow | instagram | manual), `is_private`, `max_capacity`, `expires_at`
3. User event creation UI (open events + parties) + Edge Function
4. Location-based event feed (PostGIS `ST_DWithin` query)
5. "I'm going" join/RSVP state per event
6. External API ingestion pipeline — BookMyShow first, then Insider.in
7. Social media ingestion — Instagram location posts + Facebook Events
8. Dedup logic across sources (same event posted by user + pulled from BookMyShow)
9. Casual hangout request posts (lighter than events, no RSVP)
10. Comment/join threads on events
11. Host dashboard (manage RSVPs, send updates, cancel)
12. Recurring event auto-resurface logic
13. Groups (last, highest complexity)
