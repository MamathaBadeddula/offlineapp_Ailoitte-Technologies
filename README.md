# Offline-first Sync Queue (Flutter)

This app implements a mini offline-first notes feature with:

- local-first reads (Hive cache is shown immediately),
- offline writes (add note, like/save) queued durably in Hive,
- retry once with backoff for transient failures,
- idempotent sync (`actionId` prevents duplicate remote apply),
- last-write-wins conflict strategy (`updatedAt`),
- observability via counters and structured sync logs.

## Stack

- Flutter + Riverpod
- Hive (`notesBox`, `queueBox`, `syncStatsBox`)
- Firebase Firestore backend (`FirebaseRemoteApi`)

## Run

```bash
flutter pub get
flutter run
```

Before running, configure Firebase for this app:

```bash
flutterfire configure
```

and ensure generated Firebase options/platform config files are added.

## Feature map

- App entry: `lib/main.dart`, `lib/app.dart`
- Models: `lib/models/`
- Local persistence: `lib/repository/local_store.dart`
- Queue storage: `lib/repository/sync_queue_repository.dart`
- Remote adapter (Firestore): `lib/services/firebase_remote_api.dart`
- Sync logic: `lib/services/sync_engine.dart`
- Providers/state: `lib/features/notes/providers/notes_providers.dart`
- UI + observability: `lib/features/notes/ui/notes_screen.dart`, `sync_debug_panel.dart`

## Approach

This implementation follows an offline-first architecture with durable syncing:

- **Local-first reads:** Notes are rendered from Hive cache immediately on launch.
- **Background refresh:** When online, remote Firestore data is fetched and merged in background.
- **Offline writes:** Add note and like actions update local state instantly, then enqueue a `QueueAction` in `queueBox`.
- **Durability:** Queue is persisted in Hive, so pending actions survive app restarts.
- **Reliable sync:** A sync engine drains queue when online, retries transient failures once with 2s backoff, and keeps unresolved items pending.
- **Idempotency:** Every action has a unique `actionId`. Firestore stores processed action IDs and ignores duplicates.
- **Conflict handling:** Last-write-wins (LWW) by `updatedAt`.
- **Observability:** On-screen counters and logs show queue size, success/failure counts, and sync transitions.

## Conflict strategy

Last-write-wins (LWW) based on `updatedAt`.
Reason: predictable and easy to validate for this assignment while still being safe for note text/like toggles.

## Tradeoffs

- **LWW simplicity vs merge fidelity:** LWW is deterministic and easy to verify, but can overwrite concurrent edits.
- **Single retry policy:** One retry is straightforward and assignment-friendly, but less robust than multi-step exponential backoff.
- **Client-side queue only:** Good for small apps and demos, but production systems may need server-side reconciliation support.
- **Demo-first Firestore rules:** Useful for assignment verification, but not safe for production unless tightened.

## Limitations

- Real sync requires proper Firebase setup (`google-services.json`, Firestore enabled, rules configured).
- Authentication is not yet integrated; data is not user-isolated.
- Conflict resolution uses only LWW (no field-level merge).
- Queue coalescing is not implemented (multiple rapid actions are processed individually).
- Observability is in-app only; no external telemetry/monitoring pipeline.

## Next steps

1. Add Firebase Authentication and per-user note ownership.
2. Harden Firestore security rules for authenticated access only.
3. Extend retry logic to exponential backoff with capped attempts and dead-letter handling.
4. Add queue coalescing for repeated actions (e.g., multiple like toggles).
5. Add Firebase Emulator integration tests for end-to-end sync verification.
6. Add production observability via Crashlytics/custom analytics metrics.

## Verification scenarios

Automated tests are in `test/offline_sync_test.dart`.

Run:

```bash
flutter test
```

### Scenario 1: offline add note + later sync

- Network OFF -> add note -> local UI updates, queue size increases.
- Network ON -> sync succeeds, queue size decreases to zero.

Observed log excerpt:

`SUCCESS action=... pending=0`

### Scenario 2: offline like/save + restart durability

- Start with note, network OFF, toggle like -> queue keeps pending action.
- App restart while still offline -> queued action still present.
- Network ON -> action syncs successfully and queue drains.

Observed log excerpt:

`SUCCESS action=... pending=0`

### Scenario 3: retry with idempotency

- Queue one action, force next request to fail transiently.
- First attempt fails -> one retry scheduled after 2 seconds.
- Retry succeeds.
- Re-enqueue same `actionId` to simulate duplicate delivery -> remote applies once only.

Observed log excerpt:

- `retry scheduled: stable-action-id in 2s (Simulated transient failure)`
- `SUCCESS action=stable-action-id pending=0`

Idempotency assertion in tests:

- `processedActionCount == 1` even after duplicate `actionId` replay.
