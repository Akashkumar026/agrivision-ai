# UI & UX Design System and Alignment Report (Phase 2)

**Project**: AgriVision AI (`agrivision-ai`)  
**Scope**: Shared design tokens, reusable UI components, cross-screen alignment, small-screen & regional language safety  
**Status**: **IMPLEMENTED & TESTED**

---

## 1. Visual Theme & Shared Design Tokens

All screens operate strictly on the light farmer-friendly theme (`AppTheme.lightTheme`):
- **Primary**: Forest Green (`#1B5E20`)
- **Secondary**: Pale Green (`#E8F5E9`)
- **Background**: Pure White (`#FFFFFF`) & Soft Surface (`#F7FBF7`)
- **Accent**: Muted Gold (`#C5A059`) & Muted Gold Tint (`#FBF7EE`) for cautious notices/pending badges
- **Body Text**: Dark Charcoal (`#1A1F1A`) & Muted Olive Gray (`#4F5B4F`)

### Shared Token Modules (`mobile_app/lib/core/theme/` & `widgets/`)
1. **`app_spacing.dart` (`AppSpacing`)**:
   - Spacing scale: `xs = 4`, `sm = 8`, `md = 12`, `lg = 16`, `xl = 24`.
   - Page horizontal/vertical margin: `AppSpacing.pagePadding` (`16.0` across all 5 tabs).
   - Card corner radius: `14.0`, input corner radius: `10.0`, chip radius: `8.0`, button min-height: `46.0`.
2. **`app_typography.dart` (`AppTypography`)**:
   - Normalized `pageTitle`, `sectionTitle`, `cardTitle`, `body`, `bodyMuted`, `caption`, and `heroDiagnosis` with readable line heights (`1.25 – 1.40`) tailored for longer Tamil, Hindi, and Telugu glyphs.
3. **`app_theme.dart` (`AppTheme`)**:
   - Unified `CardThemeData` (`margin: EdgeInsets.zero`, `14px` outline card), `InputDecorationTheme` (`filled: true`, `isDense: true`, `10px` radius), and uniform `minimumSize: Size(0, 46)` on both `ElevatedButtonThemeData` and `OutlinedButtonThemeData`.
4. **`agri_widgets.dart` (`AgriWidgets`)**:
   - `AgriSectionCard`, `AgriHeroBanner`, `AgriStatusChip`, `AgriNoticeBox`, `AgriPrimaryButton`, `AgriSecondaryButton`, `AgriEmptyState`.

---

## 2. Screen-by-Screen Alignment & Ordered Workflow

1. **Home Dashboard (`home_screen.dart`)**:
   - Clear top status header (`ONLINE` / `OFFLINE` / `SYNCING`, Last Sync timestamp, Model Ready status), 4 aligned module cards (collapsing vertically on `< 360px` screens), live weather advisory card, and model limitation notice (`AgriNoticeBox`).
2. **Leaf Screening (`diagnosis_screen.dart`)**:
   - Ordered workflow: Model Status -> Select or Create Field -> Select Crop -> Capture / Upload Leaf Image -> Image Preview -> Quality Validation -> Classification & Uncertainty Gate -> Interactive Grad-CAM Card (`Overlay`/`Original`/`Compare` + opacity slider + gradient legend + non-segmentation disclosure) -> Pending Severity Estimate Card -> Explanation & Crop Guide Action -> Save to Field History -> Team Photo Register (`0 / 30`) -> Field Limitation Notice.
3. **Field History & My Records (`my_records_screen.dart`)**:
   - `AgriHeroBanner`, category chips, Field / Crop / Status / Date filters, timeline cards with safe thumbnail rendering, 2-record Side-by-Side Comparison with mandatory non-progression disclaimer, and confirmation-protected delete.
4. **Farmer Assistance (`assistance_screen.dart`) & Cost Estimator (`cost_estimator_screen.dart`)**:
   - Shared `AppSpacing.pagePadding`, unified `InputDecorationTheme`, uniform 46px buttons, and `AppTypography` section headers.

---

## 3. Automated Layout & Multilingual Verification

- All screens verified cleanly via `flutter analyze` and `flutter test`:
  - `integration_journey_test.dart`: verifies all 5 tabs at both **`320x568` (small Android)** and **`412x915` (normal phone)** across **English, Tamil, Hindi, and Telugu** with zero `RenderFlex` overflow.
  - `gradcam_test.dart`: verifies Grad-CAM legend wrapping, slider, and comparison panels at **`320px`** across all 4 languages (caught & resolved a 44px legend overflow on initial test).
  - `field_history_test.dart`: verifies Field Timeline and Side-by-Side Comparison at **`320px`** across all 4 languages.
