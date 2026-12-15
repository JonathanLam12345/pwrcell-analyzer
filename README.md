# PWRlens (Flutter)

Flutter/Dart version of the PWRlens web app: landing page, search by customer
email, Overview of issues, one page per component, red error rows, copy buttons,
easter egg. Runs on Windows, macOS, web, Android and iOS.

> Written without a Flutter SDK available, so it has **not been compiled yet**.
> Run `flutter analyze` first and fix anything it reports (likely small).

## Run it

Needs Flutter 3.22 or newer (`flutter --version`).

```
flutter create . --project-name pwrlens --platforms=windows,web
flutter pub get
flutter test
flutter run -d windows      # or: -d chrome
```

`flutter create .` adds the platform folders (windows/, web/ …) around the
existing code; it doesn't overwrite `lib/`. If it asks, keep the existing files.

## Add the PWRfleet font (Nunito Sans)

1. Download Nunito Sans from Google Fonts. In the zip, open `static/`.
2. Copy `NunitoSans-Regular.ttf`, `-SemiBold.ttf`, `-Bold.ttf`, `-ExtraBold.ttf` into `assets/fonts/`.
3. Uncomment the `fonts:` block in `pubspec.yaml`, then `flutter pub get`.

Until then the app uses the platform's default font.

## Project layout

| File | What it does |
|---|---|
| `lib/main.dart` | App shell and state: loads data, which customer and page are open |
| `lib/theme.dart` | Brand colours, font, text styles |
| `lib/models/models.dart` | Data classes + `fromJson`. **This is the JSON contract with the scraper** |
| `lib/data/repository.dart` | Loads customers; `searchByEmail`; `loadFromJsonString` for scraper output |
| `lib/rules/rules.dart` | The checks and thresholds (phase voltage 240–248 V, stale data, dead PV Link, cold battery) |
| `lib/screens/landing_page.dart` | Landing page, easter egg, makers |
| `lib/screens/customer_view.dart` | Left menu, Overview, component pages |
| `lib/widgets/` | Top bar + search, data tables with copy buttons, logo drawn in code |
| `assets/data/customers.json` | Demo data (fake customer John Doe) |
| `test/rules_test.dart` | Tests for the checks |

## Connecting the PWRtools scraper

**Search → loading screen → customer view.** Pressing Search (or picking a
result) shows the loading screen while `CustomerSource.fetchByEmail` runs, and
opens the customer when it returns. To connect the scraper:

1. Fill in `ScraperCustomerSource.fetchByEmail` in `lib/data/customer_source.dart`.
   Call `onProgress('Reading the battery…')` between steps; those lines show under "Loading…".
2. In `lib/main.dart`, change `DemoCustomerSource(_repo)` to `ScraperCustomerSource()`.

Throw `CustomerNotFound(email)` when there's no system; any other error is shown
to the agent with Try again / Back to home. Cancel stops waiting for the result.


The scraper should produce JSON in the same shape as `assets/data/customers.json`
(either `{"customers": [...]}` or one customer object). Then:

```dart
repo.loadFromJsonString(jsonFromScraper);
```

Numbers can be sent as numbers or text (`126.2` or `"126.2 V"`). Errors are not
sent by the scraper: `rules.dart` works them out from the readings.

Real customer data should stay on the agent's machine. Don't upload it anywhere.
