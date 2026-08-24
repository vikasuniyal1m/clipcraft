# Repository Guidelines

## Project Structure

Feature-first Flutter app. Shared code lives under `lib/core/` (api, theme, widgets, router, services). Product features live under `lib/features/<name>/` with `data/` (interface + repository), `providers/`, `models/`, and `screens/`. Copy `features/home/` when adding a module. Auth is email/password + phone OTP only (no Google Sign-In).

## Build & commands

```bash
flutter pub get
flutter analyze --fatal-infos
flutter test
flutter run
```

Firebase configs and `.env` are gitignored — use `flutterfire configure` and copy `.env.example`.

## Conventions

- Repositories return `Result` (`Success` / `Failure`); providers map failures to `FailureException`.
- Expose repository **interfaces** from Riverpod providers (`IHomeRepository`, etc.).
- Prefer core widgets (`CustomButton`, `ErrorStateWidget`, …) over one-off UI.
- New protected routes: `AppRoutes` + `app_router.dart` (+ `main_shell.dart` if a tab).
- Doc comments on public APIs; keep `prefer_const_*` lints clean.

## Testing

CI runs `flutter analyze --fatal-infos` and `flutter test`. Add unit tests next to core utilities; widget tests under `test/`.

## Cross-repo map

See `../BOILERPLATE_GUIDE.md` and `../CURSOR_PROMPTS.md` (audit + add-feature prompts).
