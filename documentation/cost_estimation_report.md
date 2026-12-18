# AgriVision AI — Smart Agricultural Cost Estimation Report (Step 6)

## 1. Features Implemented
- **Offline Smart Cost Estimator (`CostEstimatorScreen`)** integrated as the third bottom-navigation tab (`Cost Estimator`) in `AgriVisionApp`:
  - Supports all 5 target crops (`Rice`, `Tomato`, `Groundnut`, `Chilli`, `Radish`).
  - Dual calculation modes: **Per Acre** and **Per Plant**.
  - Editable expense fields in Indian Rupees (`₹`) formatted to two decimal places (`₹X,XXX.XX`), with Calculate and Clear/Reset actions.
  - Displays Total Estimated Cost, Cost Per Acre or Cost Per Plant, Highest Expense Category, and itemized Expense Breakdown with percentage shares.
  - Offline local persistence (`LocalCostEstimateRepository`) to save, view, delete, and compare two saved estimates side-by-side.
  - Explicit **"User-entered estimate using your local prices (not live market rates)"** notice; no invented or pre-filled market prices.

---

## 2. Calculation Formulas & Validation
### Per-Acre Mode
- `Per-Acre Cost = Seeds + Fertilizers + Organic Inputs + Biological Inputs + Labour + Irrigation + Machinery + Transportation + Other Expenses`
- `Total Cultivation Cost = Per-Acre Cost × Land Area (acres)`
- *Example*: Land area `2.5` acres; per-acre expenses Seeds `₹1,000.00` + Labour `₹3,000.00` → Cost Per Acre = `₹4,000.00`, Total Estimated Cost = `₹10,000.00` (Highest category: `Labour`).

### Per-Plant Mode
- `Total Estimated Cost = Seedling/Seed + Fertilizers + Organic Inputs + Biological Inputs + Labour + Other Expenses`
- `Cost Per Plant = Total Estimated Cost / Number of Plants`
- *Example*: `500` plants; Seedling/Seed `₹1,250.00` + Labour `₹750.50` → Total Estimated Cost = `₹2,000.50`, Cost Per Plant = `₹4.00` (Highest category: `Seedling or seed cost`).

### Input Validation Rules
- Empty expense inputs default safely to `₹0.00`.
- Negative numbers, non-numeric text, empty area/plant count, and `0` acres or `0` plants are rejected with localized validation messages (preventing division by zero).

---

## 3. Supported Expense Categories
- **Per-Acre (`9`)**: Seeds, Fertilizers, Organic inputs, Biological inputs, Labour, Irrigation, Machinery, Transportation, Other expenses.
- **Per-Plant (`6`)**: Seedling or seed cost, Fertilizers, Organic inputs, Biological inputs, Labour, Other expenses.

---

## 4. Local Storage & Price Reference Handling
- **Offline Storage**: `LocalCostEstimateRepository` (`shared_preferences: ^2.5.6`) stores serialized JSON records locally under key `agrivision_saved_cost_estimates_v1` (crop, timestamp, mode, area/plant count, expense map, total, per-acre/per-plant cost, highest category, and `price_source_type: "user_entered"`).
- **Resilience**: Malformed or incomplete stored records are ignored safely during `loadAll()` without crashing.
- **Future Price Reference Extensibility**: `CostEstimateRecord` includes optional `priceSourceType`, `priceLocation`, and `priceLastUpdated` metadata fields.

---

## 5. Localization Status
All Cost Estimator navigation labels, title, user-entered price notice, mode labels, crop names, all 10 expense field labels, validation messages, result summary labels, comparison labels, and saved estimate actions are translated in:
- **English (`en`)** — Complete
- **Tamil (`ta`, தமிழ்)** — Complete
- **Hindi (`hi`, हिन्दी)** — Complete
- **Telugu (`te`, తెలుగు)** — Complete

*(Note: As documented in Step 5, detailed per-disease technical paragraphs in the Farmer Guide remain in English pending agronomic translation review.)*

---

## 6. Verification Results & APK
- **`flutter pub get`**: Succeeded (`shared_preferences: ^2.5.6`).
- **`flutter analyze`**: **`No issues found!`** (`14.9s`).
- **`flutter test`**: **`21 / 21` tests passed** (including `test/cost_estimator_test.dart`, `test/assistance_and_l10n_test.dart`, `test/preprocessing_and_mapping_test.dart`, and `test/widget_test.dart`).
- **`flutter build apk --debug`**:
  - Output Path: `D:\vit 2\agrivision-ai\mobile_app\build\app\outputs\flutter-apk\app-debug.apk`
  - Size: `224,117,897` bytes (`213.73 MB`).

---

## 7. Files Created or Modified
- `mobile_app/pubspec.yaml`, `mobile_app/pubspec.lock`
- `mobile_app/lib/app.dart`
- `mobile_app/lib/core/l10n/app_localizations.dart`
- `mobile_app/lib/features/cost_estimator/domain/cost_models.dart`
- `mobile_app/lib/features/cost_estimator/domain/cost_calculator.dart`
- `mobile_app/lib/features/cost_estimator/data/cost_estimate_repository.dart`
- `mobile_app/lib/features/cost_estimator/presentation/cost_estimator_screen.dart`
- `mobile_app/test/cost_estimator_test.dart`
- `documentation/cost_estimation_report.md`

---

## 8. Known Limitations
1. **No Live Regional Market Prices**: Farmers enter their own local input costs; no external mandi/input price API is integrated.
2. **Physical Device Testing Pending**: Live UI/keyboard testing on a connected Android phone remains pending until a handset is connected.
3. **Prior Step Limitations Unchanged**: ML model domain gap (`0.00%` supported accuracy on wide-angle DigiGreen field photos) and English-only detailed disease paragraphs remain unchanged.
