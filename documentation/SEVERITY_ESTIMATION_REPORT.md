# Leaf Disease Severity Estimation Validation Report (Requirement 9)

**Project**: AgriVision AI (`agrivision-ai`)  
**Feature**: Visible Affected-Area Severity Estimation (`mobile_app/lib/features/diagnosis/domain/severity_estimate.dart`)  
**Current Release Status**: **PENDING VALIDATION (UI & Data Schema Implemented; Active Percentage Output Disabled)**

---

## 1. Scientific & Engineering Decision

Requirement 9 requests visible affected-area severity estimation while strictly forbidding:
- Using image classification confidence (softmax score) as a proxy for disease severity.
- Displaying arbitrary or uncalibrated percentage numbers without validated segmentation masks and reviewed label thresholds.

Inspection of Step 2 datasets (`documentation/dataset_inventory.md`) confirms that all 18,644 main-split images carry **image-level categorical labels only** — zero pixel-level leaf/lesion segmentation masks or agronomist-graded severity percentage ground truths exist in the repository.

Therefore, AgriVision AI implements the full domain schema (`SeverityEstimate`, `SeverityEstimateStatus`, `SeverityBand`) and user-facing `SeverityPendingCard` strictly in **`pendingValidation` mode**, returning `visibleLeafAffectedPercent = null` until a validated segmentation model and calibrated thresholds are trained and independently verified.

---

## 2. Implemented Architecture (`severity_estimate.dart`)

1. **`SeverityEstimateStatus`**:
   - `pendingValidation` (default active state for all `DiagnosisResult` outputs)
   - `validated` (reserved for future verified segmentation pipeline)
2. **`SeverityBand`**:
   - `unvalidated` (default), `low`, `moderate`, `high`
3. **`SeverityEstimate.fromValidatedSegmentation(...)`**:
   - Safeguarded factory method requiring:
     - `leafPixelsExcludingBackground > 0` (forces explicit separation of leaf pixels vs soil/sky background)
     - `0 <= affectedLesionPixels <= leafPixelsExcludingBackground`
     - Non-zero agronomist-reviewed `moderateThresholdPercent < highThresholdPercent`
     - Non-empty `validationReference` attribution
   - Throws `ArgumentError` if called with invalid geometry, empty reference, or invalid thresholds.
   - Completely decoupled from `DiagnosisEvaluator`'s softmax probabilities.
4. **`isLeafScopedOnly = true` invariant**:
   - UI (`SeverityPendingCard`) explicitly states in English, Tamil, Hindi, and Telugu that visible leaf severity—once validated—applies strictly to the **photographed leaf** and must never be generalized as whole-plant or whole-field infection severity.

---

## 3. UI & Localization Representation

- Rendered on the Screening Result card sequence right below the Grad-CAM visual attention card (`SeverityPendingCard`).
- Clearly tagged **"Pending Expert Validation"** (`AppTheme.mutedGoldBg`) with zero simulated percentages or fake progress bars.
- Localized cleanly across `en`, `ta`, `hi`, and `te` (`severity_title`, `severity_status_pending`, `severity_body`, `severity_scope_note`).

---

## 4. Prerequisites to Enable `SeverityEstimateStatus.validated`

1. Annotate or source pixel-level segmentation masks distinguishing: `background`, `healthy_leaf_tissue`, and `symptomatic_lesion_tissue` across all 5 crops.
2. Train and benchmark a lightweight semantic segmentation model (e.g., DeepLabV3-MobileNetV3 or U-Net-Lite) on Android with Intersection-over-Union (IoU) verification on held-out real-field leaves.
3. Have agricultural specialists validate leaf-scale severity band thresholds (`low` vs `moderate` vs `high`) per crop/disease before enabling live percentage display.
