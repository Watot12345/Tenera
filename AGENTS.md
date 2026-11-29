# Tenera Engineering Rules

## Never Ship Static, Mock, or Hardcoded Data in Production
- **Production code (`lib/`, `android/`, `ios/`, `web/`) MUST NEVER contain static/hardcoded demo data, fake seed records, placeholder dates/amounts, or mock fallback objects.**
- **SQLite initialization** in [`lib/services/database_helper.dart`](lib/services/database_helper.dart) must start with an **empty schema** and let the UI show clean empty states when no user records exist. Never auto-seed sample properties, tenants, rooms, or payments in production builds.
- **Test-only fixtures:** All mock, fake, or seed data must live strictly under `test/` (or `integration_test/`) and be injected explicitly by tests — never imported or called by `lib/`.
- **Secrets, IDs, & environment config:** Never leave test/sample third-party IDs (e.g., AdMob test unit IDs, dev API keys) silently hardcoded as production defaults without explicit build-mode guards (`kDebugMode` / `--dart-define` / flavor config).
- **TDD enforcement:** Follow Test-Driven Development (RED → GREEN → REFACTOR) when removing hardcoded data or adding real data flows, and verify the full `flutter test` suite passes before completing work.
