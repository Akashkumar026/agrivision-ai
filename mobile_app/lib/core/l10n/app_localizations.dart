import 'package:flutter/material.dart';

import '../../features/diagnosis/data/image_preprocessor.dart';
import '../../features/diagnosis/domain/crop_type.dart';
import '../../features/diagnosis/domain/prediction_result.dart';
import '../../features/weather/domain/weather_models.dart';

/// Complete UI localization for English (en), Tamil (ta), Hindi (hi), and Telugu (te).
class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const List<Locale> supportedLocales = [
    Locale('en'),
    Locale('ta'),
    Locale('hi'),
    Locale('te'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('en'));
  }

  String get langCode =>
      _strings.containsKey(locale.languageCode) ? locale.languageCode : 'en';

  String t(String key) =>
      _strings[langCode]?[key] ?? _strings['en']![key] ?? key;

  String tArgs(String key, Map<String, String> args) {
    var out = t(key);
    for (final entry in args.entries) {
      out = out.replaceAll('{${entry.key}}', entry.value);
    }
    return out;
  }

  String cropName(CropType crop) => t('crop_${crop.id}');

  String expenseCategoryName(String categoryId) => t('cost_cat_$categoryId');

  String diseaseLabel(String rawLabel) {
    final normalizedKey =
        'cls_${rawLabel.trim().toLowerCase().replaceAll('/', '_')}';
    final localized = _strings[langCode]?[normalizedKey] ??
        _strings['en']?[normalizedKey];
    return localized ?? CropType.formatDiseaseName(rawLabel);
  }

  String invalidImageError(InvalidImageException e) {
    switch (e.reason) {
      case InvalidImageReason.empty:
        return t('err_img_empty');
      case InvalidImageReason.corrupt:
        return t('err_img_corrupt');
      case InvalidImageReason.tooSmall:
        return tArgs('err_img_too_small', {
          'w': '${e.width ?? 0}',
          'h': '${e.height ?? 0}',
        });
    }
  }

  String qualityIssueText(QualityIssue issue) {
    switch (issue.code) {
      case QualityIssueCode.blurred:
        return tArgs('qi_blurred', {
          'val': (issue.numericValue ?? 0.0).toStringAsFixed(1),
        });
      case QualityIssueCode.tooDark:
        return t('qi_too_dark');
      case QualityIssueCode.overexposed:
        return t('qi_overexposed');
      case QualityIssueCode.lowFoliage:
        return t('qi_low_foliage');
    }
  }

  String uncertaintyReasonText(UncertaintyReason reason) {
    switch (reason.code) {
      case UncertaintyReasonCode.qualityIssue:
        if (reason.qualityIssue != null) {
          return qualityIssueText(reason.qualityIssue!);
        }
        return t('qi_low_foliage');
      case UncertaintyReasonCode.cropMismatch:
        final globalLabel = reason.globalTopLabel ?? '';
        final globalCrop = CropType.fromClassLabel(globalLabel);
        return tArgs('ur_crop_mismatch', {
          'globalCrop': globalCrop != null
              ? cropName(globalCrop)
              : t('another_crop_label'),
          'globalDisease': diseaseLabel(globalLabel),
          'selectedCrop': reason.selectedCrop != null
              ? cropName(reason.selectedCrop!)
              : t('another_crop_label'),
        });
      case UncertaintyReasonCode.narrowWithinCropMargin:
        final topLabel = reason.topWithinLabel ?? '';
        final secondLabel = reason.secondWithinLabel;
        return tArgs('ur_narrow_margin', {
          'topDisease': diseaseLabel(topLabel),
          'secondDisease': secondLabel != null
              ? diseaseLabel(secondLabel)
              : t('other_classes_label'),
        });
      case UncertaintyReasonCode.lowGlobalSeparation:
        return t('ur_low_global');
    }
  }

  String modelScoreSummary(DiagnosisResult r) {
    final denom = r.withinCropShare > 1e-6 ? r.withinCropShare : 1.0;
    final condScore = (r.topWithinCrop.softmaxScore / denom) * 100;
    return tArgs('model_score_line', {
      'score': condScore.toStringAsFixed(1),
      'margin': (r.withinCropMargin * 100).toStringAsFixed(1),
      'ms': '${r.inferenceMs}',
    });
  }

  String calibratedScoreSummary(DiagnosisResult r) {
    final cal = ((r.calibratedConfidence ?? r.topWithinCrop.softmaxScore) * 100)
        .toStringAsFixed(1);
    final raw = (r.topWithinCrop.softmaxScore * 100).toStringAsFixed(1);
    final temp = (r.temperatureUsed ?? 1.0).toStringAsFixed(2);
    return tArgs('calibrated_score_line', {
      'cal': cal,
      'temp': temp,
      'raw': raw,
    });
  }

  String nextCandidateSummary(CropType selectedCrop, ClassScore second) {
    return tArgs('next_candidate_line', {
      'crop': cropName(selectedCrop),
      'disease': diseaseLabel(second.rawLabel),
      'score': (second.softmaxScore * 100).toStringAsFixed(1),
    });
  }

  String latencySummary(DiagnosisResult r) {
    return tArgs('inference_latency_line', {
      'ms': '${r.inferenceMs}',
      'margin': (r.withinCropMargin * 100).toStringAsFixed(1),
    });
  }

  String advisoryTitle(AdvisoryCode code) {
    switch (code) {
      case AdvisoryCode.highHumidityScouting:
        return t('adv_high_humidity_title');
      case AdvisoryCode.rainfallSprayDelay:
        return t('adv_rain_title');
      case AdvisoryCode.highWindCaution:
        return t('adv_wind_title');
      case AdvisoryCode.heatIrrigationStress:
        return t('adv_heat_title');
      case AdvisoryCode.moderateConditions:
        return t('adv_moderate_title');
    }
  }

  String advisoryBody(WeatherAdvisoryNote note) {
    final val = (note.metricValue ?? 0).toStringAsFixed(1);
    switch (note.code) {
      case AdvisoryCode.highHumidityScouting:
        return tArgs('adv_high_humidity_body', {'val': val});
      case AdvisoryCode.rainfallSprayDelay:
        return tArgs('adv_rain_body', {'val': val});
      case AdvisoryCode.highWindCaution:
        return tArgs('adv_wind_body', {'val': val});
      case AdvisoryCode.heatIrrigationStress:
        return tArgs('adv_heat_body', {'val': val});
      case AdvisoryCode.moderateConditions:
        return t('adv_moderate_body');
    }
  }

  static String languageDisplayName(String code) {
    switch (code) {
      case 'ta':
        return 'தமிழ்';
      case 'hi':
        return 'हिन्दी';
      case 'te':
        return 'తెలుగు';
      default:
        return 'English';
    }
  }

  static const Map<String, Map<String, String>> _strings = {
    'en': {
      'app_name': 'AgriVision AI',
      'offline_badge': 'OFFLINE',
      'nav_screening': 'Leaf Screening',
      'nav_assistance': 'Farmer Guide',
      'language_label': 'Language',
      'model_loading': 'Loading offline AI model...',
      'model_unavailable': 'Offline Model Unavailable',
      'retry_load': 'Retry Load',
      'model_ready': 'On-device model ready',
      'select_crop_title': '1. Select Crop (User-Provided)',
      'select_crop_hint':
          'Crop selection is user-provided information used to filter the verified 24-class model outputs. The app does not automatically guarantee the image matches this crop.',
      'capture_title': '2. Capture or Choose Leaf Photo',
      'capture_guide':
          'Capture a clear, well-lit close-up of a single leaf. Avoid distant whole-plant shots, heavy shadows, or multiple overlapping leaves.',
      'camera_btn': 'Camera',
      'gallery_btn': 'Gallery',
      'selected_image': 'Selected Image',
      'retake_btn': 'Retake',
      'quality_title': 'Local Image Quality Check',
      'screening_result_title': 'Screening Result',
      'softmax_caution':
          'Note: Softmax scores are un-calibrated model outputs and do not guarantee accuracy on field photos. Never apply treatment solely from a model score; verify with an agricultural expert.',
      'uncertain_title': 'Uncertain Prediction — Safe Fallback',
      'uncertainty_fallback':
          'Unable to identify the disease reliably. Please capture a clear close-up image or consult an agricultural expert.',
      'retake_other_btn': 'Retake / Choose Another Image',
      'open_crop_guide_btn': 'Open General Crop Education',
      'consult_expert_btn': 'Consult Agricultural Expert',
      'field_limitation_notice':
          'Research model trained primarily on close-up and laboratory leaf images. Wide-angle field photos showed 0% accuracy in validation due to domain shift; scores are un-calibrated model outputs, not confirmed diagnoses.',
      'kb_title': 'Offline Farmer Assistance & Crop Guide',
      'kb_subtitle':
          'Verified educational guidance stored offline. Select a crop to review prevention, symptoms, and safe management.',
      'kb_offline_badge': 'Stored Offline',
      'kb_educational_banner':
          'Educational Reference Only: This guide is separate from automated camera screening and does not replace confirmation by a local agronomist or KVK.',
      'kb_translation_notice_partial':
          'Translation notice: Navigation, crop summaries, and safety warnings are translated; detailed technical disease notes remain in English pending agronomic translation review.',
      'kb_overview': 'Crop Overview',
      'kb_prevention': 'Prevention Practices',
      'kb_farming_tips': 'General Farming Tips',
      'kb_diseases_header': 'Common Diseases & Educational Management',
      'kb_procedures_header': 'Field & Photo Procedures',
      'kb_symptoms': 'Symptoms',
      'kb_cause': 'Cause',
      'kb_natural_mgmt': 'Natural & Cultural Management',
      'kb_biological_mgmt': 'Biological Management',
      'kb_chemical_mgmt': 'Chemical Guidance',
      'kb_chemical_safety':
          'Chemical recommendation requires verification from an agricultural expert or approved product label.',
      'kb_sources': 'Verified Sources',
      'kb_status_verified': 'Verified Source',
      'kb_status_pending': 'Pending Expert Verification',
      'kb_last_reviewed': 'Last reviewed',
      'kb_error_title': 'Knowledge Base Unavailable',
      'expert_dialog_title': 'Consult an Agricultural Expert',
      'expert_dialog_body':
          'Share clear close-up and whole-plant photos with your nearest Krishi Vigyan Kendra (KVK), State Agricultural University helpline, or licensed agronomist before applying any chemical treatment.',
      'close_btn': 'Close',
      'crop_rice': 'Rice',
      'crop_tomato': 'Tomato',
      'crop_groundnut': 'Groundnut',
      'crop_chilli': 'Chilli',
      'crop_radish': 'Radish',
      'nav_cost': 'Cost Estimator',
      'cost_title': 'Smart Cultivation Cost Estimator',
      'cost_user_entered_notice':
          'User-entered estimate using your local prices (not live market rates). Works 100% offline.',
      'cost_mode_label': 'Estimation Mode',
      'cost_mode_per_acre': 'Per Acre',
      'cost_mode_per_plant': 'Per Plant',
      'cost_acres_label': 'Land area (acres)',
      'cost_plants_label': 'Number of plants',
      'cost_per_acre_hint': 'Enter per-acre expenses (₹). Leave empty for ₹0.00.',
      'cost_per_plant_hint': 'Enter total expenses across all plants (₹). Leave empty for ₹0.00.',
      'cost_cat_seeds': 'Seeds (₹)',
      'cost_cat_seedling_or_seed': 'Seedling or seed cost (₹)',
      'cost_cat_fertilizers': 'Fertilizers (₹)',
      'cost_cat_organic_inputs': 'Organic inputs (₹)',
      'cost_cat_biological_inputs': 'Biological inputs (₹)',
      'cost_cat_labour': 'Labour (₹)',
      'cost_cat_irrigation': 'Irrigation (₹)',
      'cost_cat_machinery': 'Machinery (₹)',
      'cost_cat_transportation': 'Transportation (₹)',
      'cost_cat_other': 'Other expenses (₹)',
      'cost_calculate_btn': 'Calculate',
      'cost_clear_btn': 'Clear',
      'cost_save_btn': 'Save Estimate',
      'cost_saved_toast': 'Estimate saved offline.',
      'cost_result_title': 'Estimate Summary (User-Entered Rates)',
      'cost_total_label': 'Total Estimated Cost',
      'cost_per_acre_label': 'Cost Per Acre',
      'cost_per_plant_label': 'Cost Per Plant',
      'cost_highest_label': 'Highest Expense Category',
      'cost_breakdown_label': 'Expense Breakdown',
      'cost_saved_header': 'Saved Offline Estimates',
      'cost_no_saved': 'No saved estimates yet.',
      'cost_compare_btn': 'Compare Selected (2)',
      'cost_compare_title': 'Estimate Comparison',
      'cost_compare_diff': 'Difference (Estimate B - Estimate A)',
      'cost_delete_btn': 'Delete',
      'cost_err_invalid_number': 'Please enter a valid number.',
      'cost_err_negative': 'Negative values are not allowed.',
      'cost_err_acres_required': 'Please enter land area in acres.',
      'cost_err_plants_required': 'Please enter number of plants.',
      'cost_err_acres_zero': 'Land area must be greater than zero.',
      'cost_err_plants_zero': 'Number of plants must be greater than zero.',
      'classes_unit': 'classes',
      'model_still_loading': 'Offline model is still loading.',
      'cam_perm_permanent':
          'Camera permission is permanently denied. Enable it in Android App Settings or use Gallery.',
      'cam_perm_denied':
          'Camera permission denied. Please grant camera access or choose an image from Gallery.',
      'analyze_failed': 'Failed to analyze image',
      'reeval_failed': 'Re-evaluation failed',
      'err_img_empty': 'Selected image file is empty.',
      'err_img_corrupt':
          'Unable to decode image. Please select a valid JPEG or PNG file.',
      'err_img_too_small':
          'Image resolution ({w}x{h}) is too small. Please use a clearer close-up photo.',
      'metric_resolution': 'Resolution',
      'metric_sharpness': 'Sharpness',
      'metric_brightness': 'Brightness',
      'metric_leaf_area': 'Leaf area',
      'qi_blurred':
          'Image appears blurred (sharpness score {val}). Hold the camera steady and focus on the leaf.',
      'qi_too_dark': 'Lighting is too dark. Move to brighter natural light.',
      'qi_overexposed':
          'Image is overexposed or washed out. Avoid harsh direct glare.',
      'qi_low_foliage':
          'Leaf not clearly visible or camera is too far away. Fill the frame with a single close-up leaf.',
      'model_score_line':
          'Model score (un-calibrated softmax): {score}%  |  Top-2 margin: {margin}%  |  {ms} ms',
      'next_candidate_line': 'Next candidate in {crop}: {disease} ({score}%)',
      'inference_latency_line':
          'Inference latency: {ms} ms (within-crop margin: {margin}%)',
      'ur_crop_mismatch':
          'Model features align more strongly with {globalCrop} ({globalDisease}) than with {selectedCrop}. This can happen with wide-angle backgrounds or mismatched crop selection.',
      'ur_narrow_margin':
          'Ambiguous signal between {topDisease} and {secondDisease} (narrow top-1/top-2 margin).',
      'ur_low_global': 'Low separation between top two global model outputs.',
      'other_classes_label': 'other classes',
      'another_crop_label': 'another crop',
      'history_header': 'Recent Offline Screenings',
      'history_empty': 'No offline screening records yet.',
      'history_reliable_tag': 'Supported Screening',
      'history_uncertain_tag': 'Uncertain Fallback',
      'history_score_prefix': 'Score',
      'delete_confirm_title': 'Delete Saved Record?',
      'delete_confirm_cost_body':
          'This offline cost estimate will be permanently removed.',
      'delete_confirm_history_body':
          'This offline leaf screening record will be permanently removed.',
      'cancel_btn': 'Cancel',
      'kb_description': 'Description',
      'kb_translation_notice_complete':
          'Complete crop, disease, remedy, and procedure guidance is available offline in this language; Latin pathogen names are kept for scientific accuracy.',
      'cls_chilli_cercospora_leaf_spot': 'Cercospora Leaf Spot',
      'cls_chilli_healthy': 'Healthy',
      'cls_chilli_mites_and_thrips': 'Mites And Thrips',
      'cls_chilli_nutritional_deficiency': 'Nutritional Deficiency',
      'cls_chilli_powdery_mildew': 'Powdery Mildew',
      'cls_groundnut_early_leaf_spot': 'Early Leaf Spot',
      'cls_groundnut_healthy': 'Healthy',
      'cls_groundnut_late_leaf_spot': 'Late Leaf Spot',
      'cls_groundnut_nutrition_deficiency': 'Nutrition Deficiency',
      'cls_groundnut_rust': 'Rust',
      'cls_radish_black_leaf_spot': 'Black Leaf Spot',
      'cls_radish_downy_mildew': 'Downy Mildew',
      'cls_radish_flea_beetle': 'Flea Beetle',
      'cls_radish_healthy': 'Healthy',
      'cls_radish_mosaic_virus': 'Mosaic Virus',
      'cls_rice_brown_spot': 'Brown Spot',
      'cls_rice_healthy': 'Healthy',
      'cls_rice_leaf_blast': 'Leaf Blast',
      'cls_rice_neck_blast': 'Neck Blast',
      'cls_tomato_bacterial_spot': 'Bacterial Spot',
      'cls_tomato_early_blight': 'Early Blight',
      'cls_tomato_healthy': 'Healthy',
      'cls_tomato_late_blight': 'Late Blight',
      'cls_tomato_septoria_leaf_spot': 'Septoria Leaf Spot',
      'nav_home': 'Home',
      'nav_records': 'My Records',
      'status_online': 'ONLINE',
      'status_checking': 'SYNCING',
      'last_sync_label': 'Last sync',
      'last_sync_never': 'Bundled offline baseline (not synced)',
      'sync_refresh_btn': 'Sync Updates',
      'sync_in_progress': 'Synchronizing verified online data...',
      'sync_queued_msg': 'Offline sync queued for connection recovery.',
      'model_status_label': 'On-device AI model',
      'model_status_ready_short': 'Ready (24 classes)',
      'model_status_loading_short': 'Loading...',
      'model_status_error_short': 'Unavailable',
      'home_welcome_title': 'AgriVision AI Dashboard',
      'home_welcome_subtitle':
          'Offline-first crop screening, farmer education, cost calculation, and saved farm records.',
      'home_card_detect': 'Detect Crop Disease',
      'home_card_detect_desc': 'On-device leaf screening across 5 supported crops',
      'home_card_guide': 'Farmer Assistance',
      'home_card_guide_desc': 'Verified symptoms, prevention & safe management',
      'home_card_cost': 'Crop Cost Estimator',
      'home_card_cost_desc': 'Per-acre & per-plant INR budgeting + market refs',
      'home_card_records': 'My Records',
      'home_card_records_desc': 'Saved leaf screenings and cost estimates offline',
      'wx_title': 'Weather & Crop Advisory',
      'wx_region_label': 'Region',
      'wx_temp': 'Temp',
      'wx_humidity': 'Humidity',
      'wx_precip': 'Rain',
      'wx_wind': 'Wind',
      'wx_soil_temp': 'Soil 0cm',
      'wx_expired_banner':
          'Cached weather snapshot is expired. Connect online to refresh.',
      'wx_cached_label': 'Cached snapshot',
      'wx_live_label': 'Updated online',
      'wx_offline_unavailable':
          'Weather forecast unavailable offline without a prior cached snapshot.',
      'wx_source_label': 'Source',
      'adv_high_humidity_title': 'High Humidity — Increase Field Scouting',
      'adv_high_humidity_body':
          'Relative humidity is elevated ({val}%). Inspect lower leaves for early fungal or blight spots.',
      'adv_rain_title': 'Active Rain — Avoid Foliar Spraying',
      'adv_rain_body':
          'Observed rainfall is {val} mm. Avoid spraying in wet foliage to prevent wash-off or bacterial spread.',
      'adv_wind_title': 'Windy Conditions — Drift Risk',
      'adv_wind_body':
          'Wind speed is {val} km/h. Wait for calmer wind before any foliar application.',
      'adv_heat_title': 'High Temperature — Monitor Soil Moisture',
      'adv_heat_body':
          'Temperature is {val} °C. Irrigate during cool morning or evening hours.',
      'adv_moderate_title': 'Moderate Field Conditions',
      'adv_moderate_body':
          'No acute rain or wind restrictions observed. Continue routine crop scouting.',
      'kb_refresh_btn': 'Refresh Guide',
      'kb_provenance_bundled': 'Bundled offline baseline',
      'kb_provenance_synced': 'Updated online',
      'kb_provenance_cached': 'Cached online update',
      'kb_updated_toast': 'Knowledge base synchronized.',
      'kb_queued_toast': 'Offline: knowledge check queued for reconnect.',
      'kb_clear_cache_btn': 'Clear Cache',
      'kb_cache_cleared_toast': 'Online cache cleared (saved user records kept intact).',
      'mkt_title': 'AGMARKNET Reference Prices (Optional)',
      'mkt_disclaimer':
          'Reference wholesale commodity prices only (INR/Quintal). Never mixed into or substituted for your cultivation input costs.',
      'mkt_refresh_btn': 'Refresh Prices',
      'mkt_unconfigured':
          'AGMARKNET proxy API key not configured on backend. Continue entering your local mandi rate.',
      'mkt_offline': 'Offline: live market prices require internet connectivity.',
      'mkt_expired':
          'Previous market price cache expired (>30 min). Connect online to refresh.',
      'mkt_unavailable': 'Live market service temporarily unavailable.',
      'mkt_modal_price': 'Modal',
      'mkt_range_price': 'Range',
      'mkt_arrival_date': 'Reported',
      'rec_title': 'My Saved Farm Records',
      'rec_subtitle':
          'Stored locally offline and protected from online cache cleanup.',
      'rec_filter_all': 'All',
      'rec_filter_screenings': 'Screenings',
      'rec_filter_costs': 'Cost Estimates',
      'rec_empty_all': 'No saved screenings or cost estimates yet.',
      'rec_experimental_note':
          'Experimental close-up model record — verify with an expert.',
      'diag_saved_badge': 'Screening saved to My Records.',
      'diag_view_records_btn': 'View in My Records',
      'gradcam_title': 'Model Attention Heat Map (Grad-CAM)',
      'gradcam_mode_overlay': 'Overlay',
      'gradcam_mode_original': 'Original',
      'gradcam_mode_split': 'Compare',
      'gradcam_opacity_label': 'Heat-map opacity',
      'gradcam_legend_low': 'Low influence',
      'gradcam_legend_high': 'High influence',
      'gradcam_disclaimer':
          'Grad-CAM highlights regions that influenced the classifier prediction. It does not perform pixel-accurate lesion segmentation.',
      'calibrated_score_line':
          'Calibrated score: {cal}% (T={temp}) | Raw softmax: {raw}%',
      'healthy_status_badge': 'Healthy Leaf Class — General Crop Care Only',
      'diseased_status_badge': 'Suspected Condition — Verify With Guide/Expert',
      'field_collect_title': 'Field Photo Collection Log (Target: 30+)',
      'field_collect_subtitle':
          'Log real team-captured camera photos (crop, lighting, region, consent) without fabricating synthetic samples.',
      'field_collect_progress': 'Real Photos Logged: {count} / 30 ({remaining} remaining)',
      'field_collect_btn': 'Log This Photo to Register',
      'field_collect_export_btn': 'Copy CSV Register',
      'field_collect_saved_toast': 'Field photo entry recorded offline.',
      'field_collect_copied_toast': 'Field collection CSV copied to clipboard.',
      'field_collect_condition_hint': 'Suspected field condition (e.g. Early blight / Healthy)',
      'field_collect_location_hint': 'District / Village (non-identifying)',
      'field_collect_empty':
          '0 self-taken team photos logged yet (30 remaining for external validation).',
      'severity_title': 'Visible Leaf Severity Estimate',
      'severity_status_pending': 'Pending Expert Validation',
      'severity_body':
          'Severity estimation is currently pending a validated leaf/lesion segmentation model and agronomist-reviewed threshold calibration. Classification confidence is never used as disease severity.',
      'severity_scope_note':
          'When enabled after validation, estimates refer strictly to visible area on the photographed leaf, not the whole plant or field.',
      'field_select_title': 'Select or Create Field',
      'field_create_btn': 'New Field',
      'field_name_label': 'Field Name',
      'field_name_hint': 'e.g. North Plot / East Paddy',
      'field_default_name': 'General Farm Plot',
      'field_notes_label': 'Field Notes (optional)',
      'field_timeline_title': 'Field Screening Timeline',
      'field_compare_btn': 'Compare',
      'field_compare_title': 'Side-by-Side Record Comparison',
      'field_compare_select_hint': 'Select 2 records in the same field to compare.',
      'field_compare_disclaimer':
          'Comparison shows two separate leaf captures. Unrelated leaf photos cannot confirm disease progression across the whole field.',
      'filter_all_fields': 'All Fields',
      'filter_status_all': 'All Statuses',
      'filter_status_supported': 'Supported Match',
      'filter_status_uncertain': 'Uncertain Fallback',
      'save_to_field_btn': 'Save to Field History',
      'saved_to_field_toast': 'Saved to selected field history.',
      'save_btn': 'Save',
      'model_version_label': 'Model',
      'gal_perm_denied':
          'Gallery/photo access permission was denied. Allow photo access in Android settings to choose leaf photos.',
      'gal_perm_permanent':
          'Gallery/photo permission is permanently denied. Enable Photos/Media access in Android settings.',
      'soil_bg_caution':
          'Outdoor soil or wide foliage background detected; showing within-{crop} comparison cautiously. Verify with crop guide or expert.',
    },
    'ta': {
      'app_name': 'அக்ரிவிஷன் AI',
      'offline_badge': 'ஆஃப்லைன்',
      'nav_screening': 'இலை சோதனை',
      'nav_assistance': 'உழவர் வழிகாட்டி',
      'language_label': 'மொழி',
      'model_loading': 'ஆஃப்லைன் AI மாதிரி ஏற்றப்படுகிறது...',
      'model_unavailable': 'ஆஃப்லைன் மாதிரி கிடைக்கவில்லை',
      'retry_load': 'மீண்டும் முயற்சிக்கவும்',
      'model_ready': 'சாதனத்தில் மாதிரி தயார்',
      'select_crop_title': '1. பயிரைத் தேர்ந்தெடுக்கவும் (பயனர் தகவல்)',
      'select_crop_hint':
          'பயிர் தேர்வு பயனர் வழங்கும் தகவலாகும்; இது சரிபார்க்கப்பட்ட 24 வகுப்பு முடிவுகளை வடிகட்டப் பயன்படுகிறது.',
      'capture_title': '2. இலைப் புகைப்படம் எடுக்கவும் அல்லது தேர்வு செய்யவும்',
      'capture_guide':
          'ஒற்றை இலையின் தெளிவான, நல்ல வெளிச்சத்தில் எடுக்கப்பட்ட நெருக்கப் புகைப்படத்தைப் பயன்படுத்தவும்.',
      'camera_btn': 'கேமரா',
      'gallery_btn': 'கேலரி',
      'selected_image': 'தேர்ந்தெடுக்கப்பட்ட படம்',
      'retake_btn': 'மீண்டும் எடு',
      'quality_title': 'உள்ளூர் படத் தர சோதனை',
      'screening_result_title': 'திரையிடல் முடிவு',
      'softmax_caution':
          'குறிப்பு: இந்த மதிப்பெண்கள் அளவீடு செய்யப்படாத மாதிரி வெளியீடுகள் ஆகும். வேளாண் நிபுணரிடம் உறுதிப்படுத்தாமல் சிகிச்சை அளிக்க வேண்டாம்.',
      'uncertain_title': 'உறுதியற்ற கணிப்பு — பாதுகாப்பு எச்சரிக்கை',
      'uncertainty_fallback':
          'நோயை நம்பகமாகக் கண்டறிய முடியவில்லை. தெளிவான நெருக்கப் புகைப்படம் எடுக்கவும் அல்லது வேளாண் நிபுணரை அணுகவும்.',
      'retake_other_btn': 'மீண்டும் படம் எடுக்கவும்',
      'open_crop_guide_btn': 'பொது பயிர் வழிகாட்டியைத் திற',
      'consult_expert_btn': 'வேளாண் நிபுணரை அணுகவும்',
      'field_limitation_notice':
          'இந்த மாதிரி முக்கியமாக நெருக்கமான இலைப் படங்களில் பயிற்சி பெற்றது. அகலமான வயல் படங்களில் 0% துல்லியம் பதிவாகியுள்ளது; எனவே இது உறுதிப்படுத்தப்பட்ட நோயறிதல் அல்ல.',
      'kb_title': 'ஆஃப்லைன் உழவர் வழிகாட்டி',
      'kb_subtitle':
          'இணையம் இல்லாமல் செயல்படும் கல்வித் தகவல். தடுப்பு மற்றும் பாதுகாப்பான மேலாண்மையைப் பார்க்க பயிரைத் தேர்ந்தெடுக்கவும்.',
      'kb_offline_badge': 'ஆஃப்லைன் சேமிப்பு',
      'kb_educational_banner':
          'கல்வித் தகவல் மட்டுமே: இது தானியங்கி சோதனையிலிருந்து தனிப்பட்டது மற்றும் வேளாண் நிபுணரின் பரிசோதனைக்கு மாற்றல்ல.',
      'kb_translation_notice_partial':
          'மொழிபெயர்ப்பு குறிப்பு: வழிசெலுத்தல், பயிர் சுருக்கம் மற்றும் பாதுகாப்பு எச்சரிக்கைகள் தமிழில் உள்ளன; விரிவான நோய் குறிப்புகள் நிபுணர் சரிபார்ப்புக்காக ஆங்கிலத்தில் உள்ளன.',
      'kb_overview': 'பயிர் அறிமுகம்',
      'kb_prevention': 'தடுப்பு முறைகள்',
      'kb_farming_tips': 'பொது சாகுபடி குறிப்புகள்',
      'kb_diseases_header': 'பொதுவான நோய்கள் & கல்வி மேலாண்மை',
      'kb_procedures_header': 'வயல் & புகைப்பட வழிகாட்டுதல்',
      'kb_symptoms': 'அறிகுறிகள்',
      'kb_cause': 'காரணம்',
      'kb_natural_mgmt': 'இயற்கை & சாகுபடி மேலாண்மை',
      'kb_biological_mgmt': 'உயிரியல் மேலாண்மை',
      'kb_chemical_mgmt': 'ரசாயன வழிகாட்டுதல்',
      'kb_chemical_safety':
          'ரசாயனப் பரிந்துரைக்கு வேளாண் நிபுணர் அல்லது அங்கீகரிக்கப்பட்ட தயாரிப்பு லேபிள் சரிபார்ப்பு அவசியம்.',
      'kb_sources': 'சரிபார்க்கப்பட்ட ஆதாரங்கள்',
      'kb_status_verified': 'சரிபார்க்கப்பட்ட ஆதாரம்',
      'kb_status_pending': 'நிபுணர் சரிபார்ப்பு நிலுவையில்',
      'kb_last_reviewed': 'கடைசி மதிப்பாய்வு',
      'kb_error_title': 'அறிவுத் தளம் கிடைக்கவில்லை',
      'expert_dialog_title': 'வேளாண் நிபுணரை அணுகவும்',
      'expert_dialog_body':
          'எந்த ரசாயன மருந்தையும் தெளிப்பதற்கு முன் உங்கள் அருகிலுள்ள வேளாண் அறிவியல் நிலையம் (KVK) அல்லது வேளாண் அதிகாரியிடம் தெளிவான புகைப்படங்களுடன் ஆலோசனை பெறவும்.',
      'close_btn': 'மூடு',
      'crop_rice': 'நெல்',
      'crop_tomato': 'தக்காளி',
      'crop_groundnut': 'நிலக்கடலை',
      'crop_chilli': 'மிளகாய்',
      'crop_radish': 'முள்ளங்கி',
      'nav_cost': 'செலவு கணக்கீடு',
      'cost_title': 'சாகுபடி செலவு மதிப்பீட்டாளர்',
      'cost_user_entered_notice':
          'உங்கள் உள்ளூர் விலைகளைப் பயன்படுத்திய பயனர் மதிப்பீடு (நேரடி சந்தை விலை அல்ல). இணையம் இல்லாமல் செயல்படும்.',
      'cost_mode_label': 'மதிப்பீட்டு முறை',
      'cost_mode_per_acre': 'ஏக்கருக்கு',
      'cost_mode_per_plant': 'செடிக்கு',
      'cost_acres_label': 'நில அளவு (ஏக்கர்)',
      'cost_plants_label': 'செடிகளின் எண்ணிக்கை',
      'cost_per_acre_hint': 'ஒரு ஏக்கருக்கான செலவுகளை (₹) உள்ளிடவும். காலியாக விட்டால் ₹0.00.',
      'cost_per_plant_hint': 'மொத்தச் செடிகளுக்கான செலவுகளை (₹) உள்ளிடவும். காலியாக விட்டால் ₹0.00.',
      'cost_cat_seeds': 'விதைகள் (₹)',
      'cost_cat_seedling_or_seed': 'நாற்று அல்லது விதை செலவு (₹)',
      'cost_cat_fertilizers': 'உரங்கள் (₹)',
      'cost_cat_organic_inputs': 'இயற்கை இடுபொருட்கள் (₹)',
      'cost_cat_biological_inputs': 'உயிரியல் இடுபொருட்கள் (₹)',
      'cost_cat_labour': 'கூலி ஆட்கள் (₹)',
      'cost_cat_irrigation': 'நீர்ப்பாசனம் (₹)',
      'cost_cat_machinery': 'இயந்திர வாடகை (₹)',
      'cost_cat_transportation': 'போக்குவரத்து (₹)',
      'cost_cat_other': 'மற்ற செலவுகள் (₹)',
      'cost_calculate_btn': 'கணக்கிடு',
      'cost_clear_btn': 'அழி',
      'cost_save_btn': 'மதிப்பீட்டை சேமி',
      'cost_saved_toast': 'மதிப்பீடு ஆஃப்லைனில் சேமிக்கப்பட்டது.',
      'cost_result_title': 'செலவு சுருக்கம் (பயனர் உள்ளிட்ட விலைகள்)',
      'cost_total_label': 'மொத்த மதிப்பீட்டு செலவு',
      'cost_per_acre_label': 'ஒரு ஏக்கர் செலவு',
      'cost_per_plant_label': 'ஒரு செடி செலவு',
      'cost_highest_label': 'அதிக செலவுப் பிரிவு',
      'cost_breakdown_label': 'செலவு விவரம்',
      'cost_saved_header': 'சேமிக்கப்பட்ட ஆஃப்லைன் மதிப்பீடுகள்',
      'cost_no_saved': 'சேமிக்கப்பட்ட மதிப்பீடுகள் இல்லை.',
      'cost_compare_btn': 'தேர்ந்தெடுத்த இரண்டை ஒப்பிடு',
      'cost_compare_title': 'மதிப்பீடுகள் ஒப்பீடு',
      'cost_compare_diff': 'வேறுபாடு (B - A)',
      'cost_delete_btn': 'நீக்கு',
      'cost_err_invalid_number': 'சரியான எண்ணை உள்ளிடவும்.',
      'cost_err_negative': 'எதிர்மறை மதிப்புகள் அனுமதிக்கப்படாது.',
      'cost_err_acres_required': 'நில அளவை ஏக்கரில் உள்ளிடவும்.',
      'cost_err_plants_required': 'செடிகளின் எண்ணிக்கையை உள்ளிடவும்.',
      'cost_err_acres_zero': 'நில அளவு பூஜ்யத்தை விட அதிகமாக இருக்க வேண்டும்.',
      'cost_err_plants_zero': 'செடிகளின் எண்ணிக்கை பூஜ்யத்தை விட அதிகமாக இருக்க வேண்டும்.',
      'classes_unit': 'வகைகள்',
      'model_still_loading': 'ஆஃப்லைன் மாதிரி இன்னும் ஏற்றப்படுகிறது.',
      'cam_perm_permanent':
          'கேமரா அனுமதி நிரந்தரமாக மறுக்கப்பட்டுள்ளது. Android அமைப்புகளில் அனுமதிக்கவும் அல்லது கேலரியைப் பயன்படுத்தவும்.',
      'cam_perm_denied':
          'கேமரா அனுமதி மறுக்கப்பட்டது. கேமரா அனுமதியை வழங்கவும் அல்லது கேலரியிலிருந்து படத்தைத் தேர்ந்தெடுக்கவும்.',
      'analyze_failed': 'படத்தை பகுப்பாய்வு செய்ய முடியவில்லை',
      'reeval_failed': 'மறுமதிப்பீடு தோல்வியடைந்தது',
      'err_img_empty': 'தேர்ந்தெடுக்கப்பட்ட படக் கோப்பு காலியாக உள்ளது.',
      'err_img_corrupt':
          'படத்தைத் திறக்க முடியவில்லை. சரியான JPEG அல்லது PNG கோப்பைத் தேர்ந்தெடுக்கவும்.',
      'err_img_too_small':
          'படத்தின் தெளிவுத்திறன் ({w}x{h}) மிகவும் சிறியது. தெளிவான நெருக்கப் படத்தைப் பயன்படுத்தவும்.',
      'metric_resolution': 'தெளிவுத்திறன்',
      'metric_sharpness': 'கூர்மை',
      'metric_brightness': 'ஒளி',
      'metric_leaf_area': 'இலைப் பகுதி',
      'qi_blurred':
          'படம் மங்கலாகத் தெரிகிறது (கூர்மை {val}). கைபேசியை அசைவின்றிப் பிடித்து இலையில் கவனம் செலுத்தவும்.',
      'qi_too_dark':
          'வெளிச்சம் மிகவும் குறைவாக உள்ளது. பிரகாசமான இயற்கை வெளிச்சத்திற்குச் செல்லவும்.',
      'qi_overexposed':
          'படத்தில் அதிக ஒளி உள்ளது. நேரடி கடுமையான வெயில் ஒளியைத் தவிர்க்கவும்.',
      'qi_low_foliage':
          'இலை தெளிவாகத் தெரியவில்லை அல்லது கேமரா தொலைவில் உள்ளது. ஒரே இலையால் சட்டத்தை நிரப்பவும்.',
      'model_score_line':
          'மாதிரி மதிப்பெண் (அளவுத்திருத்தமற்ற சராசரி): {score}%  |  முதல்-2 இடைவெளி: {margin}%  |  {ms} ms',
      'next_candidate_line': '{crop} பயிரில் அடுத்த வாய்ப்பு: {disease} ({score}%)',
      'inference_latency_line':
          'கணிப்பு நேரம்: {ms} ms (பயிருக்குள் இடைவெளி: {margin}%)',
      'ur_crop_mismatch':
          'மாதிரியின் பண்புகள் {selectedCrop} பயிரை விட {globalCrop} ({globalDisease}) உடன் அதிகம் ஒத்துப்போகின்றன. அகலமான பின்னணி அல்லது தவறான பயிர் தேர்வால் இது ஏற்படலாம்.',
      'ur_narrow_margin':
          '{topDisease} மற்றும் {secondDisease} ஆகியவற்றிற்கு இடையே தெளிவற்ற சமிக்ஞை (குறைந்த முதல்-இரண்டாம் இடைவெளி).',
      'ur_low_global':
          'மாதிரியின் முதல் இரண்டு பொது வெளியீடுகளுக்கு இடையே குறைந்த வேறுபாடு உள்ளது.',
      'other_classes_label': 'பிற வகைகள்',
      'another_crop_label': 'மற்றொரு பயிர்',
      'history_header': 'சமீபத்திய ஆஃப்லைன் சோதனைகள்',
      'history_empty': 'ஆஃப்லைன் சோதனைப் பதிவுகள் இல்லை.',
      'history_reliable_tag': 'ஆதரிக்கப்பட்ட சோதனை',
      'history_uncertain_tag': 'தெளிவற்ற நிலை',
      'history_score_prefix': 'மதிப்பெண்',
      'delete_confirm_title': 'சேமித்த பதிவை நீக்கவா?',
      'delete_confirm_cost_body':
          'இந்த ஆஃப்லைன் செலவு மதிப்பீடு நிரந்தரமாக நீக்கப்படும்.',
      'delete_confirm_history_body':
          'இந்த ஆஃப்லைன் இலை சோதனைப் பதிவு நிரந்தரமாக நீக்கப்படும்.',
      'cancel_btn': 'ரத்து செய்',
      'kb_description': 'விளக்கம்',
      'kb_translation_notice_complete':
          'அனைத்து பயிர், நோய், மேலாண்மை மற்றும் செயல்முறை வழிகாட்டுதல்களும் தமிழில் ஆஃப்லைனில் கிடைக்கின்றன; அறிவியல் துல்லியத்திற்காக நோய்க்கிருமி பெயர்கள் ஆங்கிலத்தில் தொடர்கின்றன.',
      'cls_chilli_cercospora_leaf_spot': 'செர்கோஸ்போரா இலைப் புள்ளி',
      'cls_chilli_healthy': 'ஆரோக்கியமானது',
      'cls_chilli_mites_and_thrips': 'சிலந்தி மற்றும் இலைப்பேன்',
      'cls_chilli_nutritional_deficiency': 'ஊட்டச்சத்து குறைபாடு',
      'cls_chilli_powdery_mildew': 'சாம்பல் நோய்',
      'cls_groundnut_early_leaf_spot': 'ஆரம்ப இலைப் புள்ளி',
      'cls_groundnut_healthy': 'ஆரோக்கியமானது',
      'cls_groundnut_late_leaf_spot': 'பின்பருவ இலைப் புள்ளி',
      'cls_groundnut_nutrition_deficiency': 'ஊட்டச்சத்து குறைபாடு',
      'cls_groundnut_rust': 'துரு நோய்',
      'cls_radish_black_leaf_spot': 'கரும் இலைப் புள்ளி',
      'cls_radish_downy_mildew': 'அடிச்சாம்பல் நோய்',
      'cls_radish_flea_beetle': 'தத்து வண்டு தாக்குதல்',
      'cls_radish_healthy': 'ஆரோக்கியமானது',
      'cls_radish_mosaic_virus': 'தேமல் வைரஸ்',
      'cls_rice_brown_spot': 'பழுப்புப் புள்ளி நோய்',
      'cls_rice_healthy': 'ஆரோக்கியமானது',
      'cls_rice_leaf_blast': 'இலைக் குலை நோய்',
      'cls_rice_neck_blast': 'கழுத்துக் குலை நோய்',
      'cls_tomato_bacterial_spot': 'பாக்டீரியா புள்ளி',
      'cls_tomato_early_blight': 'ஆரம்பக் கருகல்',
      'cls_tomato_healthy': 'ஆரோக்கியமானது',
      'cls_tomato_late_blight': 'பின்பருவக் கருகல்',
      'cls_tomato_septoria_leaf_spot': 'செப்டோரியா இலைப் புள்ளி',
      'nav_home': 'முகப்பு',
      'nav_records': 'என் பதிவுகள்',
      'status_online': 'ஆன்லைன்',
      'status_checking': 'ஒத்திசைவு',
      'last_sync_label': 'கடைசி ஒத்திசைவு',
      'last_sync_never': 'ஆஃப்லைன் அடிப்படை (இன்னும் ஒத்திசைக்கவில்லை)',
      'sync_refresh_btn': 'புதுப்பி',
      'sync_in_progress': 'சரிபார்க்கப்பட்ட ஆன்லைன் தகவல்கள் ஏற்றப்படுகின்றன...',
      'sync_queued_msg': 'இணையம் திரும்பியதும் ஒத்திசைக்கப் பட்டியலிடப்பட்டது.',
      'model_status_label': 'சாதன AI மாதிரி',
      'model_status_ready_short': 'தயார் (24 வகைகள்)',
      'model_status_loading_short': 'ஏற்றப்படுகிறது...',
      'model_status_error_short': 'கிடைக்கவில்லை',
      'home_welcome_title': 'அக்ரிவிஷன் AI முகப்பு',
      'home_welcome_subtitle':
          'ஆஃப்லைன் இலை சோதனை, உழவர் வழிகாட்டி, செலவு மதிப்பீடு மற்றும் என் பதிவுகள்.',
      'home_card_detect': 'இலை நோய் சோதனை',
      'home_card_detect_desc': '5 பயிர்களுக்கான சாதன வழி இலைப் பரிசோதனை',
      'home_card_guide': 'உழவர் வழிகாட்டி',
      'home_card_guide_desc': 'அறிகுறிகள், தடுப்பு மற்றும் பாதுகாப்பான மேலாண்மை',
      'home_card_cost': 'செலவு மதிப்பீட்டாளர்',
      'home_card_cost_desc': 'ஏக்கர் / செடி வாரியான ₹ பட்ஜெட் மற்றும் சந்தை குறிப்பு',
      'home_card_records': 'என் பதிவுகள்',
      'home_card_records_desc': 'சேமித்த சோதனைகள் மற்றும் செலவு மதிப்பீடுகள்',
      'wx_title': 'வானிலை & பயிர் ஆலோசனை',
      'wx_region_label': 'பகுதி',
      'wx_temp': 'வெப்பம்',
      'wx_humidity': 'ஈரப்பதம்',
      'wx_precip': 'மழை',
      'wx_wind': 'காற்று',
      'wx_soil_temp': 'மண் வெப்பம்',
      'wx_expired_banner':
          'சேமித்த வானிலை தகவல் பழையதாகிவிட்டது. புதுப்பிக்க இணையத்துடன் இணைக்கவும்.',
      'wx_cached_label': 'சேமித்த தகவல்',
      'wx_live_label': 'ஆன்லைனில் புதுப்பிக்கப்பட்டது',
      'wx_offline_unavailable':
          'முந்தைய வானிலை சேமிப்பு இல்லாமல் ஆஃப்லைனில் கிடைக்காது.',
      'wx_source_label': 'மூலம்',
      'adv_high_humidity_title': 'அதிக ஈரப்பதம் — வயல் கண்காணிப்பை அதிகரிக்கவும்',
      'adv_high_humidity_body':
          'காற்றின் ஈரப்பதம் அதிகமாக ({val}%) உள்ளது. கீழ் இலைகளில் ஆரம்பப் பூஞ்சைப் புள்ளிகளைக் கண்காணிக்கவும்.',
      'adv_rain_title': 'மழை — இலைத் தெளிப்பைத் தவிர்க்கவும்',
      'adv_rain_body':
          'மழையளவு {val} மி.மீ. ஈரமான இலைகளில் தெளிப்பதைத் தவிர்க்கவும்.',
      'adv_wind_title': 'அதிக காற்று — தெளிப்பு சிதறல் அபாயம்',
      'adv_wind_body':
          'காற்றின் வேகம் {val} கி.மீ/மணி. காற்று குறையும் வரை தெளிப்பதை ஒத்திவைக்கவும்.',
      'adv_heat_title': 'அதிக வெப்பம் — ஈரப்பதத்தைக் கண்காணிக்கவும்',
      'adv_heat_body':
          'வெப்பநிலை {val} °C. காலை அல்லது மாலை குளிர்ந்த நேரத்தில் பாசனம் செய்யவும்.',
      'adv_moderate_title': 'மிதமான வயல் சூழல்',
      'adv_moderate_body':
          'தீவிர மழை அல்லது காற்றுத் தடை இல்லை. வழக்கமான பயிர் கண்காணிப்பைத் தொடரவும்.',
      'kb_refresh_btn': 'வழிகாட்டியைப் புதுப்பி',
      'kb_provenance_bundled': 'உள்ளமைக்கப்பட்ட ஆஃப்லைன் தகவல்',
      'kb_provenance_synced': 'ஆன்லைனில் புதுப்பிக்கப்பட்டது',
      'kb_provenance_cached': 'சேமிக்கப்பட்ட ஆன்லைன் புதுப்பிப்பு',
      'kb_updated_toast': 'உழவர் வழிகாட்டி ஒத்திசைக்கப்பட்டது.',
      'kb_queued_toast': 'ஆஃப்லைன்: இணையம் வந்ததும் ஒத்திசைக்கப்படும்.',
      'kb_clear_cache_btn': 'தற்காலிக சேமிப்பை நீக்கு',
      'kb_cache_cleared_toast': 'ஆன்லைன் தற்காலிக சேமிப்பு நீக்கப்பட்டது (பயனர் பதிவுகள் பாதுகாப்பாக உள்ளன).',
      'mkt_title': 'AGMARKNET சந்தை விலை குறிப்பு (விருப்பம்)',
      'mkt_disclaimer':
          'மொத்த விற்பனை சந்தை விலை குறிப்பு மட்டுமே (₹/குவிண்டால்). உங்கள் சாகுபடி செலவுகளில் மாற்றப்படாது.',
      'mkt_refresh_btn': 'விலையைப் புதுப்பி',
      'mkt_unconfigured':
          'சர்வர் API விசை அமைக்கப்படவில்லை. உங்கள் உள்ளூர் சந்தை விலையை உள்ளிடவும்.',
      'mkt_offline': 'ஆஃப்லைன்: நேரடி சந்தை விலைக்கு இணையம் தேவை.',
      'mkt_expired':
          'முந்தைய சந்தை விலை சேமிப்பு காலாவதியானது (>30 நிமிடம்). புதுப்பிக்க இணைக்கவும்.',
      'mkt_unavailable': 'நேரடி சந்தை சேவை தற்காலிகமாகக் கிடைக்கவில்லை.',
      'mkt_modal_price': 'சராசரி',
      'mkt_range_price': 'வரம்பு',
      'mkt_arrival_date': 'அறிக்கை தேதி',
      'rec_title': 'என் சேமித்த வயல் பதிவுகள்',
      'rec_subtitle':
          'ஆஃப்லைனில் பாதுகாப்பாகச் சேமிக்கப்பட்டது; தற்காலிக சேமிப்பு நீக்கத்தால் அழியாது.',
      'rec_filter_all': 'அனைத்தும்',
      'rec_filter_screenings': 'சோதனைகள்',
      'rec_filter_costs': 'செலவுகள்',
      'rec_empty_all': 'சேமிக்கப்பட்ட சோதனைகள் அல்லது செலவு மதிப்பீடுகள் இல்லை.',
      'rec_experimental_note':
          'சோதனை மாதிரிப் பதிவு — வேளாண் நிபுணரிடம் சரிபார்க்கவும்.',
      'diag_saved_badge': 'சோதனை என் பதிவுகளில் சேமிக்கப்பட்டது.',
      'diag_view_records_btn': 'என் பதிவுகளில் காண்க',
      'gradcam_title': 'மாதிரி கவனம் வெப்பப் படம் (Grad-CAM)',
      'gradcam_mode_overlay': 'மேலடுக்கு',
      'gradcam_mode_original': 'அசல்',
      'gradcam_mode_split': 'ஒப்பிடு',
      'gradcam_opacity_label': 'வெப்பப் படத் தெளிவு',
      'gradcam_legend_low': 'குறைந்த தாக்கம்',
      'gradcam_legend_high': 'அதிக தாக்கம்',
      'gradcam_disclaimer':
          'Grad-CAM வகைப்பாட்டை பாதித்த பகுதிகளை மட்டுமே காட்டுகிறது; இது துல்லியமான நோய் பரப்பளவு அளவீடு அல்ல.',
      'calibrated_score_line':
          'சரிசெய்யப்பட்ட மதிப்பு: {cal}% (T={temp}) | மூல மதிப்பு: {raw}%',
      'healthy_status_badge': 'ஆரோக்கியமான இலை — பொதுப் பயிர் பராமரிப்பு மட்டும்',
      'diseased_status_badge': 'சந்தேகப்படும் நிலை — நிபுணர்/வழிகாட்டியுடன் சரிபார்க்கவும்',
      'field_collect_title': 'வயல் புகைப்பட சேகரிப்பு பதிவு (இலக்கு: 30+)',
      'field_collect_subtitle':
          'உண்மையான வயல் புகைப்படங்களின் விவரங்களை மட்டும் பதிவு செய்யவும்; போலியான படங்களை சேர்க்க வேண்டாம்.',
      'field_collect_progress': 'பதிவு செய்யப்பட்ட உண்மைப் படங்கள்: {count} / 30 (மீதி {remaining})',
      'field_collect_btn': 'இந்தப் படத்தைப் பதிவேட்டில் சேர்',
      'field_collect_export_btn': 'CSV பதிவேட்டை நகலெடு',
      'field_collect_saved_toast': 'வயல் புகைப்படப் பதிவு ஆஃப்லைனில் சேமிக்கப்பட்டது.',
      'field_collect_copied_toast': 'வயல் சேகரிப்பு CSV நகலெடுக்கப்பட்டது.',
      'field_collect_condition_hint': 'வயலில் காணப்பட்ட நிலை (எ.கா. இலைப் புள்ளி / ஆரோக்கியம்)',
      'field_collect_location_hint': 'மாவட்டம் / கிராமம்',
      'field_collect_empty':
          'இன்னும் சுய வயல் புகைப்படங்கள் எதுவும் பதிவு செய்யப்படவில்லை (30 மீதி உள்ளது).',
      'severity_title': 'தெரியும் இலை நோய் தீவிர மதிப்பீடு',
      'severity_status_pending': 'நிபுணர் சரிபார்ப்பு நிலுவையில்',
      'severity_body':
          'தீவிர மதிப்பீடு இன்னும் சரிபார்க்கப்பட்ட பிரிவு மாதிரி மற்றும் நிபுணர் மதிப்பீட்டிற்காக காத்திருக்கிறது. வகைப்பாடு மதிப்பு தீவிர அளவாகப் பயன்படுத்தப்படாது.',
      'severity_scope_note':
          'சரிபார்ப்புக்குப் பின் இயக்கப்படும்போது, மதிப்பீடு புகைப்படத்தில் உள்ள இலையின் பகுதிக்கு மட்டுமே பொருந்தும்; முழு வயலுக்கும் அல்ல.',
      'field_select_title': 'வயலைத் தேர்ந்தெடுக்கவும் அல்லது உருவாக்கவும்',
      'field_create_btn': 'புதிய வயல்',
      'field_name_label': 'வயல் பெயர்',
      'field_name_hint': 'எ.கா. வடக்கு நிலம் / கிழக்கு வயல்',
      'field_default_name': 'பொது பண்ணை நிலம்',
      'field_notes_label': 'வயல் குறிப்புகள் (விருப்பம்)',
      'field_timeline_title': 'வயல் வாரியான காலவரிசை',
      'field_compare_btn': 'ஒப்பிடு',
      'field_compare_title': 'பக்கவாட்டு பதிவு ஒப்பீடு',
      'field_compare_select_hint': 'ஒப்பிட ஒரே வயலில் 2 பதிவுகளைத் தேர்ந்தெடுக்கவும்.',
      'field_compare_disclaimer':
          'இரண்டு தனித்தனி இலைப் படங்களை மட்டுமே ஒப்பிடுகிறது; முழு வயலின் நோய் வளர்ச்சியை உறுதிப்படுத்தாது.',
      'filter_all_fields': 'அனைத்து வயல்களும்',
      'filter_status_all': 'அனைத்து நிலைகளும்',
      'filter_status_supported': 'ஆதரிக்கப்பட்ட முடிவு',
      'filter_status_uncertain': 'நிச்சயமற்ற நிலை',
      'save_to_field_btn': 'வயல் வரலாற்றில் சேமி',
      'saved_to_field_toast': 'தேர்ந்தெடுத்த வயல் வரலாற்றில் சேமிக்கப்பட்டது.',
      'save_btn': 'சேமி',
      'model_version_label': 'மாதிரி',
      'gal_perm_denied':
          'கேலரி/புகைப்பட அனுமதி மறுக்கப்பட்டது. இலைப் படத்தைத் தேர்ந்தெடுக்க அமைப்புகளில் புகைப்பட அனுமதியை வழங்கவும்.',
      'gal_perm_permanent':
          'கேலரி அனுமதி நிரந்தரமாக மறுக்கப்பட்டது. Android அமைப்புகளில் புகைப்பட அனுமதியை இயக்கவும்.',
      'soil_bg_caution':
          'வயல் மண் அல்லது பரந்த பின்னணி கண்டறியப்பட்டது; {crop} பயிருக்குள் மட்டும் கவனமாக ஒப்பீடு காட்டப்படுகிறது. நிபுணரிடம் சரிபார்க்கவும்.',
    },
    'hi': {
      'app_name': 'एग्रीविजन AI',
      'offline_badge': 'ऑफ़लाइन',
      'nav_screening': 'पत्ती जांच',
      'nav_assistance': 'किसान सहायता',
      'language_label': 'भाषा',
      'model_loading': 'ऑफ़लाइन AI मॉडल लोड हो रहा है...',
      'model_unavailable': 'ऑफ़लाइन मॉडल उपलब्ध नहीं है',
      'retry_load': 'पुनः प्रयास करें',
      'model_ready': 'डिवाइस पर मॉडल तैयार है',
      'select_crop_title': '1. फसल चुनें (उपयोगकर्ता द्वारा)',
      'select_crop_hint':
          'फसल चयन उपयोगकर्ता द्वारा दी गई जानकारी है, जिसका उपयोग सत्यापित 24-वर्ग मॉडल परिणामों को फ़िल्टर करने के लिए किया जाता है।',
      'capture_title': '2. पत्ती की फोटो लें या चुनें',
      'capture_guide':
          'अच्छी रोशनी में एक पत्ती की साफ और नजदीकी फोटो लें। दूर से पूरे पौधे या गहरी छाया वाली फोटो से बचें।',
      'camera_btn': 'कैमरा',
      'gallery_btn': 'गैलरी',
      'selected_image': 'चयनित फोटो',
      'retake_btn': 'फिर से लें',
      'quality_title': 'स्थानीय फोटो गुणवत्ता जांच',
      'screening_result_title': 'प्रारंभिक जांच परिणाम',
      'softmax_caution':
          'नोट: ये स्कोर कैलिब्रेटेड नहीं हैं। केवल मॉडल स्कोर के आधार पर उपचार न करें; कृषि विशेषज्ञ से पुष्टि करें।',
      'uncertain_title': 'अनिश्चित परिणाम — सुरक्षित सलाह',
      'uncertainty_fallback':
          'रोग की विश्वसनीय पहचान नहीं हो सकी। कृपया साफ नजदीकी फोटो लें या कृषि विशेषज्ञ से सलाह लें।',
      'retake_other_btn': 'दूसरी फोटो लें / चुनें',
      'open_crop_guide_btn': 'सामान्य फसल मार्गदर्शिका खोलें',
      'consult_expert_btn': 'कृषि विशेषज्ञ से सलाह लें',
      'field_limitation_notice':
          'यह शोध मॉडल मुख्य रूप से नजदीकी पत्तियों की तस्वीरों पर प्रशिक्षित है। खुले खेत की तस्वीरों पर 0% सटीकता देखी गई है; यह पक्का निदान नहीं है।',
      'kb_title': 'ऑफ़लाइन किसान सहायता एवं फसल मार्गदर्शिका',
      'kb_subtitle':
          'बिना इंटरनेट के उपलब्ध शैक्षिक जानकारी। रोकथाम, लक्षण और सुरक्षित प्रबंधन देखने के लिए फसल चुनें।',
      'kb_offline_badge': 'ऑफ़लाइन उपलब्ध',
      'kb_educational_banner':
          'केवल शैक्षिक जानकारी: यह मार्गदर्शिका स्वचालित जांच से अलग है और कृषि विशेषज्ञ की जांच का विकल्प नहीं है।',
      'kb_translation_notice_partial':
          'अनुवाद सूचना: नेविगेशन, फसल सारांश और सुरक्षा चेतावनी हिन्दी में हैं; विस्तृत रोग नोट्स विशेषज्ञ समीक्षा तक अंग्रेज़ी में हैं।',
      'kb_overview': 'फसल परिचय',
      'kb_prevention': 'रोकथाम के उपाय',
      'kb_farming_tips': 'सामान्य खेती सुझाव',
      'kb_diseases_header': 'प्रमुख रोग एवं शैक्षिक प्रबंधन',
      'kb_procedures_header': 'खेत एवं फोटो प्रक्रियाएं',
      'kb_symptoms': 'लक्षण',
      'kb_cause': 'कारण',
      'kb_natural_mgmt': 'प्राकृतिक एवं सस्य प्रबंधन',
      'kb_biological_mgmt': 'जैविक प्रबंधन',
      'kb_chemical_mgmt': 'रासायनिक मार्गदर्शन',
      'kb_chemical_safety':
          'रासायनिक सिफारिश के लिए कृषि विशेषज्ञ या स्वीकृत उत्पाद लेबल से सत्यापन आवश्यक है।',
      'kb_sources': 'सत्यापित स्रोत',
      'kb_status_verified': 'सत्यापित स्रोत',
      'kb_status_pending': 'विशेषज्ञ सत्यापन लंबित',
      'kb_last_reviewed': 'अंतिम समीक्षा',
      'kb_error_title': 'ज्ञानकोश उपलब्ध नहीं है',
      'expert_dialog_title': 'कृषि विशेषज्ञ से सलाह लें',
      'expert_dialog_body':
          'किसी भी रासायनिक छिड़काव से पहले अपने नजदीकी कृषि विज्ञान केंद्र (KVK) या कृषि अधिकारी को साफ नजदीकी और पूरे पौधे की फोटो दिखाकर सलाह लें।',
      'close_btn': 'बंद करें',
      'crop_rice': 'धान',
      'crop_tomato': 'टमाटर',
      'crop_groundnut': 'मूंगफली',
      'crop_chilli': 'मिर्च',
      'crop_radish': 'मूली',
      'nav_cost': 'लागत अनुमान',
      'cost_title': 'स्मार्ट कृषि लागत अनुमानक',
      'cost_user_entered_notice':
          'आपके स्थानीय दामों पर आधारित उपयोगकर्ता अनुमान (लाइव बाजार मूल्य नहीं)। 100% ऑफ़लाइन कार्य करता है।',
      'cost_mode_label': 'अनुमान का तरीका',
      'cost_mode_per_acre': 'प्रति एकड़',
      'cost_mode_per_plant': 'प्रति पौधा',
      'cost_acres_label': 'भूमि क्षेत्र (एकड़)',
      'cost_plants_label': 'पौधों की संख्या',
      'cost_per_acre_hint': 'प्रति एकड़ खर्च (₹) दर्ज करें। खाली छोड़ने पर ₹0.00 माना जाएगा।',
      'cost_per_plant_hint': 'सभी पौधों के लिए कुल खर्च (₹) दर्ज करें। खाली छोड़ने पर ₹0.00 माना जाएगा।',
      'cost_cat_seeds': 'बीज (₹)',
      'cost_cat_seedling_or_seed': 'पौध या बीज लागत (₹)',
      'cost_cat_fertilizers': 'उर्वरक (₹)',
      'cost_cat_organic_inputs': 'जैविक खाद / इनपुट (₹)',
      'cost_cat_biological_inputs': 'जैविक नियंत्रक (₹)',
      'cost_cat_labour': 'मजदूरी (₹)',
      'cost_cat_irrigation': 'सिंचाई (₹)',
      'cost_cat_machinery': 'मशीनरी (₹)',
      'cost_cat_transportation': 'परिवहन (₹)',
      'cost_cat_other': 'अन्य खर्च (₹)',
      'cost_calculate_btn': 'गणना करें',
      'cost_clear_btn': 'साफ़ करें',
      'cost_save_btn': 'अनुमान सहेजें',
      'cost_saved_toast': 'अनुमान ऑफ़लाइन सहेजा गया।',
      'cost_result_title': 'लागत सारांश (उपयोगकर्ता द्वारा दर्ज दरें)',
      'cost_total_label': 'कुल अनुमानित लागत',
      'cost_per_acre_label': 'प्रति एकड़ लागत',
      'cost_per_plant_label': 'प्रति पौधा लागत',
      'cost_highest_label': 'सबसे अधिक खर्च श्रेणी',
      'cost_breakdown_label': 'खर्च विवरण',
      'cost_saved_header': 'सहेजे गए ऑफ़लाइन अनुमान',
      'cost_no_saved': 'अभी कोई सहेजा गया अनुमान नहीं है।',
      'cost_compare_btn': 'चयनित (2) की तुलना करें',
      'cost_compare_title': 'अनुमान तुलना',
      'cost_compare_diff': 'अंतर (अनुमान B - अनुमान A)',
      'cost_delete_btn': 'हटाएं',
      'cost_err_invalid_number': 'कृपया मान्य संख्या दर्ज करें।',
      'cost_err_negative': 'ऋणात्मक मान की अनुमति नहीं है।',
      'cost_err_acres_required': 'कृपया एकड़ में भूमि क्षेत्र दर्ज करें।',
      'cost_err_plants_required': 'कृपया पौधों की संख्या दर्ज करें।',
      'cost_err_acres_zero': 'भूमि क्षेत्र शून्य से अधिक होना चाहिए।',
      'cost_err_plants_zero': 'पौधों की संख्या शून्य से अधिक होनी चाहिए।',
      'classes_unit': 'वर्ग',
      'model_still_loading': 'ऑफ़लाइन मॉडल अभी लोड हो रहा है।',
      'cam_perm_permanent':
          'कैमरा अनुमति स्थायी रूप से अस्वीकृत है। Android ऐप सेटिंग्स में सक्षम करें या गैलरी का उपयोग करें।',
      'cam_perm_denied':
          'कैमरा अनुमति अस्वीकृत। कृपया कैमरा एक्सेस दें या गैलरी से फोटो चुनें।',
      'analyze_failed': 'छवि का विश्लेषण करने में विफल',
      'reeval_failed': 'पुनर्मूल्यांकन विफल रहा',
      'err_img_empty': 'चयनित छवि फ़ाइल खाली है।',
      'err_img_corrupt':
          'छवि डिकोड करने में असमर्थ। कृपया मान्य JPEG या PNG फ़ाइल चुनें।',
      'err_img_too_small':
          'छवि का रिज़ॉल्यूशन ({w}x{h}) बहुत छोटा है। कृपया अधिक स्पष्ट नजदीकी फोटो उपयोग करें।',
      'metric_resolution': 'रिज़ॉल्यूशन',
      'metric_sharpness': 'तीक्ष्णता',
      'metric_brightness': 'चमक',
      'metric_leaf_area': 'पत्ती क्षेत्र',
      'qi_blurred':
          'छवि धुंधली दिख रही है (तीक्ष्णता स्कोर {val})। कैमरा स्थिर रखें और पत्ती पर फोकस करें।',
      'qi_too_dark': 'रोशनी बहुत कम है। अधिक तेज प्राकृतिक रोशनी में जाएं।',
      'qi_overexposed':
          'छवि अधिक रोशनी से धुंधली है। सीधी तेज धूप की चमक से बचें।',
      'qi_low_foliage':
          'पत्ती स्पष्ट रूप से दिखाई नहीं दे रही या कैमरा बहुत दूर है। एक नजदीकी पत्ती से फ्रेम भरें।',
      'model_score_line':
          'मॉडल स्कोर (गैर-अंशांकित सॉफ्टमैक्स): {score}%  |  शीर्ष-2 अंतर: {margin}%  |  {ms} ms',
      'next_candidate_line': '{crop} में अगला संभावित वर्ग: {disease} ({score}%)',
      'inference_latency_line':
          'अनुमान समय: {ms} ms (फसल-आंतरिक अंतर: {margin}%)',
      'ur_crop_mismatch':
          'मॉडल के लक्षण {selectedCrop} की तुलना में {globalCrop} ({globalDisease}) से अधिक मेल खाते हैं। यह चौड़ी पृष्ठभूमि या गलत फसल चयन के कारण हो सकता है।',
      'ur_narrow_margin':
          '{topDisease} और {secondDisease} के बीच अस्पष्ट संकेत (बहुत कम शीर्ष-1/शीर्ष-2 अंतर)।',
      'ur_low_global': 'शीर्ष दो वैश्विक मॉडल आउटपुट के बीच बहुत कम अंतर है।',
      'other_classes_label': 'अन्य वर्ग',
      'another_crop_label': 'अन्य फसल',
      'history_header': 'हाल की ऑफ़लाइन जांच',
      'history_empty': 'अभी कोई ऑफ़लाइन जांच रिकॉर्ड नहीं है।',
      'history_reliable_tag': 'समर्थित जांच',
      'history_uncertain_tag': 'अनिश्चित स्थिति',
      'history_score_prefix': 'स्कोर',
      'delete_confirm_title': 'सहेजा गया रिकॉर्ड हटाएं?',
      'delete_confirm_cost_body':
          'यह ऑफ़लाइन लागत अनुमान स्थायी रूप से हटा दिया जाएगा।',
      'delete_confirm_history_body':
          'यह ऑफ़लाइन पत्ती जांच रिकॉर्ड स्थायी रूप से हटा दिया जाएगा।',
      'cancel_btn': 'रद्द करें',
      'kb_description': 'विवरण',
      'kb_translation_notice_complete':
          'सभी फसल, रोग, उपाय और प्रक्रिया मार्गदर्शन हिंदी में ऑफ़लाइन उपलब्ध हैं; वैज्ञानिक सटीकता के लिए रोगजनक के लैटिन नाम अंग्रेजी में रखे गए हैं।',
      'cls_chilli_cercospora_leaf_spot': 'सर्कोस्पोरा पर्ण धब्बा',
      'cls_chilli_healthy': 'स्वस्थ',
      'cls_chilli_mites_and_thrips': 'माइट्स और थ्रिप्स',
      'cls_chilli_nutritional_deficiency': 'पोषक तत्व की कमी',
      'cls_chilli_powdery_mildew': 'चूर्णिल आसिता (पाउडरी मिल्ड्यू)',
      'cls_groundnut_early_leaf_spot': 'अगेती पर्ण धब्बा',
      'cls_groundnut_healthy': 'स्वस्थ',
      'cls_groundnut_late_leaf_spot': 'पछेती पर्ण धब्बा',
      'cls_groundnut_nutrition_deficiency': 'पोषक तत्व की कमी',
      'cls_groundnut_rust': 'रतुआ (रस्ट)',
      'cls_radish_black_leaf_spot': 'काला पर्ण धब्बा',
      'cls_radish_downy_mildew': 'मृदुरोमिल आसिता (डाउनी मिल्ड्यू)',
      'cls_radish_flea_beetle': 'फ्ली बीटल कीट',
      'cls_radish_healthy': 'स्वस्थ',
      'cls_radish_mosaic_virus': 'मोज़ेक वायरस',
      'cls_rice_brown_spot': 'भूरा धब्बा रोग',
      'cls_rice_healthy': 'स्वस्थ',
      'cls_rice_leaf_blast': 'पर्ण झुलसा (ब्लास्ट)',
      'cls_rice_neck_blast': 'ग्रीवा झुलसा (नेक ब्लास्ट)',
      'cls_tomato_bacterial_spot': 'जीवाणु धब्बा',
      'cls_tomato_early_blight': 'अगेती झुलसा',
      'cls_tomato_healthy': 'स्वस्थ',
      'cls_tomato_late_blight': 'पछेती झुलसा',
      'cls_tomato_septoria_leaf_spot': 'सेप्टोरिया पर्ण धब्बा',
      'nav_home': 'होम',
      'nav_records': 'मेरे रिकॉर्ड',
      'status_online': 'ऑनलाइन',
      'status_checking': 'सिंक',
      'last_sync_label': 'अंतिम सिंक',
      'last_sync_never': 'ऑफ़लाइन बेसलाइन (सिंक नहीं हुआ)',
      'sync_refresh_btn': 'अपडेट सिंक करें',
      'sync_in_progress': 'सत्यापित ऑनलाइन डेटा सिंक हो रहा है...',
      'sync_queued_msg': 'कनेक्शन लौटने पर ऑफ़लाइन सिंक कतारबद्ध।',
      'model_status_label': 'ऑन-डिवाइस AI मॉडल',
      'model_status_ready_short': 'तैयार (24 वर्ग)',
      'model_status_loading_short': 'लोड हो रहा है...',
      'model_status_error_short': 'उपलब्ध नहीं',
      'home_welcome_title': 'एग्रीविजन AI डैशबोर्ड',
      'home_welcome_subtitle':
          'ऑफ़लाइन पत्ती जांच, किसान सहायता, लागत अनुमान और सहेजे गए खेत रिकॉर्ड।',
      'home_card_detect': 'फसल रोग पहचान',
      'home_card_detect_desc': '5 फसलों के लिए ऑन-डिवाइस पत्ती जांच',
      'home_card_guide': 'किसान सहायता',
      'home_card_guide_desc': 'सत्यापित लक्षण, रोकथाम और सुरक्षित प्रबंधन',
      'home_card_cost': 'लागत अनुमानक',
      'home_card_cost_desc': 'प्रति एकड़ / प्रति पौधा ₹ बजट और मंडी संदर्भ',
      'home_card_records': 'मेरे रिकॉर्ड',
      'home_card_records_desc': 'सहेजी गई जांच और लागत अनुमान ऑफ़लाइन',
      'wx_title': 'मौसम और फसल सलाह',
      'wx_region_label': 'क्षेत्र',
      'wx_temp': 'तापमान',
      'wx_humidity': 'नमी',
      'wx_precip': 'वर्षा',
      'wx_wind': 'हवा',
      'wx_soil_temp': 'मृदा 0cm',
      'wx_expired_banner':
          'सहेजा गया मौसम डेटा पुराना हो चुका है। ताज़ा डेटा के लिए ऑनलाइन जुड़ें।',
      'wx_cached_label': 'कैश्ड डेटा',
      'wx_live_label': 'ऑनलाइन अपडेटेड',
      'wx_offline_unavailable':
          'बिना पूर्व कैश के ऑफ़लाइन मौसम पूर्वानुमान उपलब्ध नहीं है।',
      'wx_source_label': 'स्रोत',
      'adv_high_humidity_title': 'अधिक नमी — खेत की निगरानी बढ़ाएं',
      'adv_high_humidity_body':
          'नमी ({val}%) अधिक है। शुरुआती फफूंद धब्बों के लिए निचली पत्तियों की जांच करें।',
      'adv_rain_title': 'वर्षा — पत्तियों पर छिड़काव टालें',
      'adv_rain_body':
          'वर्षा {val} मिमी दर्ज हुई है। गीली पत्तियों पर छिड़काव से बचें।',
      'adv_wind_title': 'तेज़ हवा — छिड़काव बहाव जोखिम',
      'adv_wind_body':
          'हवा की गति {val} किमी/घंटा है। शांत मौसम तक छिड़काव रोकें।',
      'adv_heat_title': 'उच्च तापमान — मिट्टी की नमी जांचें',
      'adv_heat_body':
          'तापमान {val} °C है। सुबह या शाम के ठंडे समय में सिंचाई करें।',
      'adv_moderate_title': 'सामान्य खेत मौसम',
      'adv_moderate_body':
          'वर्षा या तेज़ हवा की कोई बाधा नहीं है। नियमित फसल निगरानी जारी रखें।',
      'kb_refresh_btn': 'गाइड रिफ्रेश करें',
      'kb_provenance_bundled': 'बंडल्ड ऑफ़लाइन बेसलाइन',
      'kb_provenance_synced': 'ऑनलाइन अपडेट किया गया',
      'kb_provenance_cached': 'कैश्ड ऑनलाइन अपडेट',
      'kb_updated_toast': 'ज्ञान भंडार सिंक हो गया।',
      'kb_queued_toast': 'ऑफ़लाइन: इंटरनेट आने पर सिंक किया जाएगा।',
      'kb_clear_cache_btn': 'कैश साफ करें',
      'kb_cache_cleared_toast': 'ऑनलाइन कैश साफ किया गया (उपयोगकर्ता रिकॉर्ड सुरक्षित हैं)।',
      'mkt_title': 'AGMARKNET मंडी भाव संदर्भ (वैकल्पिक)',
      'mkt_disclaimer':
          'केवल थोक मंडी बिक्री संदर्भ भाव (₹/क्विंटल)। आपकी खेती की लागत में स्वचालित रूप से नहीं जोड़ा जाता।',
      'mkt_refresh_btn': 'भाव रिफ्रेश करें',
      'mkt_unconfigured':
          'बैकएंड पर AGMARKNET API कुंजी कॉन्फ़िगर नहीं है। अपनी स्थानीय दर दर्ज करें।',
      'mkt_offline': 'ऑफ़लाइन: लाइव मंडी भाव के लिए इंटरनेट आवश्यक है।',
      'mkt_expired':
          'पिछला मंडी भाव कैश समाप्त (>30 मिनट)। ताज़ा करने के लिए ऑनलाइन जुड़ें।',
      'mkt_unavailable': 'मंडी भाव सेवा अस्थायी रूप से अनुपलब्ध है।',
      'mkt_modal_price': 'मॉडल भाव',
      'mkt_range_price': 'सीमा',
      'mkt_arrival_date': 'रिपोर्ट तिथि',
      'rec_title': 'मेरे सहेजे गए खेत रिकॉर्ड',
      'rec_subtitle':
          'ऑफ़लाइन स्थानीय रूप से सुरक्षित; ऑनलाइन कैश सफाई से प्रभावित नहीं होता।',
      'rec_filter_all': 'सभी',
      'rec_filter_screenings': 'जांच',
      'rec_filter_costs': 'लागत अनुमान',
      'rec_empty_all': 'अभी कोई सहेजी गई जांच या लागत अनुमान नहीं है।',
      'rec_experimental_note':
          'प्रयोगात्मक क्लोज़-अप मॉडल रिकॉर्ड — कृषि विशेषज्ञ से सत्यापित करें।',
      'diag_saved_badge': 'जांच मेरे रिकॉर्ड में सहेजी गई।',
      'diag_view_records_btn': 'मेरे रिकॉर्ड में देखें',
      'gradcam_title': 'मॉडल ध्यान हीट-मैप (Grad-CAM)',
      'gradcam_mode_overlay': 'ओवरले',
      'gradcam_mode_original': 'मूल फोटो',
      'gradcam_mode_split': 'तुलना',
      'gradcam_opacity_label': 'हीट-मैप पारदर्शिता',
      'gradcam_legend_low': 'कम प्रभाव',
      'gradcam_legend_high': 'अधिक प्रभाव',
      'gradcam_disclaimer':
          'Grad-CAM केवल उन हिस्सों को दिखाता है जिन्होंने वर्गीकरण को प्रभावित किया; यह सटीक रोग क्षेत्र माप नहीं है।',
      'calibrated_score_line':
          'अंशांकित स्कोर: {cal}% (T={temp}) | कच्चा सॉफ्टमैक्स: {raw}%',
      'healthy_status_badge': 'स्वस्थ पत्ती वर्ग — केवल सामान्य फसल देखभाल',
      'diseased_status_badge': 'संभावित स्थिति — गाइड/विशेषज्ञ से सत्यापित करें',
      'field_collect_title': 'खेत फोटो संग्रह लॉग (लक्ष्य: 30+)',
      'field_collect_subtitle':
          'केवल टीम द्वारा ली गई वास्तविक खेत की फोटो का विवरण दर्ज करें; कृत्रिम या नकली फोटो न जोड़ें।',
      'field_collect_progress': 'दर्ज वास्तविक फोटो: {count} / 30 ({remaining} शेष)',
      'field_collect_btn': 'इस फोटो को रजिस्टर में दर्ज करें',
      'field_collect_export_btn': 'CSV रजिस्टर कॉपी करें',
      'field_collect_saved_toast': 'खेत फोटो प्रविष्टि ऑफ़लाइन सहेजी गई।',
      'field_collect_copied_toast': 'खेत संग्रह CSV क्लिपबोर्ड पर कॉपी हुई।',
      'field_collect_condition_hint': 'खेत में देखी गई स्थिति (जैसे झुलसा / स्वस्थ)',
      'field_collect_location_hint': 'जिला / गाँव',
      'field_collect_empty':
          'अभी 0 स्वयं-ली गई खेत फोटो दर्ज हैं (सत्यापन हेतु 30 शेष)।',
      'severity_title': 'पत्ती पर रोग गंभीरता अनुमान',
      'severity_status_pending': 'विशेषज्ञ सत्यापन लंबित',
      'severity_body':
          'रोग गंभीरता अनुमान अभी मान्य सेगमेंटेशन मॉडल और विशेषज्ञ-समीक्षित मानकों के लिए लंबित है। वर्गीकरण स्कोर को गंभीरता नहीं माना जाता।',
      'severity_scope_note':
          'सत्यापन के बाद लागू होने पर भी यह अनुमान केवल फोटो वाली पत्ती के हिस्से पर लागू होगा, पूरे पौधे या खेत पर नहीं।',
      'field_select_title': 'खेत चुनें या नया बनाएँ',
      'field_create_btn': 'नया खेत',
      'field_name_label': 'खेत का नाम',
      'field_name_hint': 'उदा. उत्तरी प्लॉट / पूर्वी खेत',
      'field_default_name': 'सामान्य खेत प्लॉट',
      'field_notes_label': 'खेत टिप्पणी (वैकल्पिक)',
      'field_timeline_title': 'खेत-वार जांच समयरेखा',
      'field_compare_btn': 'तुलना करें',
      'field_compare_title': 'दो रिकॉर्ड की तुलना',
      'field_compare_select_hint': 'तुलना के लिए एक ही खेत के 2 रिकॉर्ड चुनें।',
      'field_compare_disclaimer':
          'तुलना केवल दो अलग पत्ती फोटो दिखाती है; असंबंधित पत्तियों से पूरे खेत में रोग बढ़ने की पुष्टि नहीं की जा सकती।',
      'filter_all_fields': 'सभी खेत',
      'filter_status_all': 'सभी स्थितियाँ',
      'filter_status_supported': 'समर्थित मिलान',
      'filter_status_uncertain': 'अनिश्चित फ़ॉलबैक',
      'save_to_field_btn': 'खेत इतिहास में सहेजें',
      'saved_to_field_toast': 'चयनित खेत के इतिहास में सहेजा गया।',
      'save_btn': 'सहेजें',
      'model_version_label': 'मॉडल',
      'gal_perm_denied':
          'गैलरी/फ़ोटो अनुमति अस्वीकृत हुई। पत्ती की फ़ोटो चुनने के लिए Android सेटिंग्स में फ़ोटो अनुमति दें।',
      'gal_perm_permanent':
          'गैलरी अनुमति स्थायी रूप से अस्वीकृत है। कृपया Android सेटिंग्स में फ़ोटो अनुमति चालू करें।',
      'soil_bg_caution':
          'बाहरी मिट्टी या फैली पत्तियों की पृष्ठभूमि मिली; {crop} के भीतर तुलनात्मक संकेत सावधानी से दिखाया जा रहा है। विशेषज्ञ से सत्यापित करें।',
    },
    'te': {
      'app_name': 'అగ్రివిజన్ AI',
      'offline_badge': 'ఆఫ్‌లైన్',
      'nav_screening': 'ఆకు పరీక్ష',
      'nav_assistance': 'రైతు సహాయం',
      'language_label': 'భాష',
      'model_loading': 'ఆఫ్‌లైన్ AI మోడల్ లోడ్ అవుతోంది...',
      'model_unavailable': 'ఆఫ్‌లైన్ మోడల్ అందుబాటులో లేదు',
      'retry_load': 'మళ్లీ ప్రయత్నించండి',
      'model_ready': 'పరికరంలో మోడల్ సిద్ధంగా ఉంది',
      'select_crop_title': '1. పంటను ఎంచుకోండి (వినియోగదారు సమాచారం)',
      'select_crop_hint':
          'పంట ఎంపిక వినియోగదారు అందించే సమాచారం; ఇది ధృవీకరించబడిన 24 తరగతుల ఫలితాలను ఫిల్టర్ చేయడానికి ఉపయోగపడుతుంది.',
      'capture_title': '2. ఆకు ఫోటో తీయండి లేదా ఎంచుకోండి',
      'capture_guide':
          'మంచి వెలుతురులో ఒకే ఆకు యొక్క స్పష్టమైన దగ్గరి ఫోటో తీయండి. దూరం నుండి తీసిన ఫోటోలు లేదా ఎక్కువ నీడను నివారించండి.',
      'camera_btn': 'కెమెరా',
      'gallery_btn': 'గ్యాలరీ',
      'selected_image': 'ఎంచుకున్న ఫోటో',
      'retake_btn': 'మళ్లీ తీయండి',
      'quality_title': 'స్థానిక ఫోటో నాణ్యత తనిఖీ',
      'screening_result_title': 'ప్రాథమిక పరీక్ష ఫలితం',
      'softmax_caution':
          'గమనిక: ఈ స్కోర్లు కాలిబ్రేట్ చేసినవి కావు. కేవలం మోడల్ స్కోర్ ఆధారంగా మందులు వాడకండి; వ్యవసాయ నిపుణుడిని సంప్రదించండి.',
      'uncertain_title': 'అనిశ్చిత ఫలితం — సురక్షిత సూచన',
      'uncertainty_fallback':
          'వ్యాధిని నమ్మకంగా గుర్తించలేకపోయాము. దయచేసి స్పష్టమైన దగ్గరి ఫోటో తీయండి లేదా వ్యవసాయ నిపుణుడిని సంప్రదించండి.',
      'retake_other_btn': 'మరో ఫోటో తీయండి / ఎంచుకోండి',
      'open_crop_guide_btn': 'సాధారణ పంట మార్గదర్శిని తెరవండి',
      'consult_expert_btn': 'వ్యవసాయ నిపుణుడిని సంప్రదించండి',
      'field_limitation_notice':
          'ఈ పరిశోధన మోడల్ ప్రధానంగా దగ్గరి ఆకు ఫోటోలపై శిక్షణ పొందింది. పొలంలో దూరపు ఫోటోలపై 0% ఖచ్చితత్వం నమోదైంది; ఇది ఖచ్చితమైన నిర్ధారణ కాదు.',
      'kb_title': 'ఆఫ్‌లైన్ రైతు సహాయం & పంట మార్గదర్శి',
      'kb_subtitle':
          'ఇంటర్నెట్ లేకుండానే పనిచేసే విద్యా సమాచారం. నివారణ మరియు సురక్షిత యాజమాన్యం కోసం పంటను ఎంచుకోండి.',
      'kb_offline_badge': 'ఆఫ్‌లైన్ నిల్వ',
      'kb_educational_banner':
          'విద్యా సమాచారం మాత్రమే: ఇది కెమెరా పరీక్షకు వేరుగా ఉంటుంది మరియు వ్యవసాయ నిపుణుడి నిర్ధారణకు ప్రత్యామ్నాయం కాదు.',
      'kb_translation_notice_partial':
          'అనువాద గమనిక: నావిగేషన్, పంట సారాంశాలు మరియు భద్రతా హెచ్చరికలు తెలుగులో ఉన్నాయి; వివరణాత్మక వ్యాధి గమనికలు నిపుణుల సమీక్ష వరకు ఆంగ్లంలో ఉన్నాయి.',
      'kb_overview': 'పంట పరిచయం',
      'kb_prevention': 'నివారణ చర్యలు',
      'kb_farming_tips': 'సాధారణ సాగు సూచనలు',
      'kb_diseases_header': 'ప్రధాన తెగుళ్లు & విద్యా యాజమాన్యం',
      'kb_procedures_header': 'పొలం & ఫోటో పద్ధతులు',
      'kb_symptoms': 'లక్షణాలు',
      'kb_cause': 'కారణం',
      'kb_natural_mgmt': 'సహజ & సాగు యాజమాన్యం',
      'kb_biological_mgmt': 'జీవ నియంత్రణ',
      'kb_chemical_mgmt': 'రసాయన మార్గదర్శకం',
      'kb_chemical_safety':
          'రసాయన సిఫార్సు కోసం వ్యవసాయ నిపుణుడు లేదా ఆమోదించబడిన ఉత్పత్తి లేబుల్ నుండి ధృవీకరణ అవసరం.',
      'kb_sources': 'ధృవీకరించబడిన వనరులు',
      'kb_status_verified': 'ధృవీకరించబడిన వనరు',
      'kb_status_pending': 'నిపుణుల ధృవీకరణ పెండింగ్‌లో ఉంది',
      'kb_last_reviewed': 'చివరి సమీక్ష',
      'kb_error_title': 'సమాచార నిధి అందుబాటులో లేదు',
      'expert_dialog_title': 'వ్యవసాయ నిపుణుడిని సంప్రదించండి',
      'expert_dialog_body':
          'ఏదైనా రసాయన పిచికారీ చేయడానికి ముందు మీ సమీపంలోని కృషి విజ్ఞాన కేంద్రం (KVK) లేదా వ్యవసాయ అధికారికి స్పష్టమైన ఫోటోలు చూపి సలహా తీసుకోండి.',
      'close_btn': 'మూసివేయండి',
      'crop_rice': 'వరి',
      'crop_tomato': 'టమోటా',
      'crop_groundnut': 'వేరుశెనగ',
      'crop_chilli': 'మిరప',
      'crop_radish': 'ముల్లంగి',
      'nav_cost': 'ఖర్చు అంచనా',
      'cost_title': 'వ్యవసాయ ఖర్చు అంచనా వ్యవస్థ',
      'cost_user_entered_notice':
          'మీ స్థానిక ధరలతో వినియోగదారు నమోదు చేసిన అంచనా (ప్రస్తుత మార్కెట్ ధరలు కావు). పూర్తిగా ఆఫ్‌లైన్‌లో పనిచేస్తుంది.',
      'cost_mode_label': 'అంచనా విధానం',
      'cost_mode_per_acre': 'ఎకరాకు',
      'cost_mode_per_plant': 'మొక్కకు',
      'cost_acres_label': 'భూమి విస్తీర్ణం (ఎకరాలు)',
      'cost_plants_label': 'మొక్కల సంఖ్య',
      'cost_per_acre_hint': 'ఎకరాకు ఖర్చులు (₹) నమోదు చేయండి. ఖాళీగా వదిలితే ₹0.00.',
      'cost_per_plant_hint': 'మొత్తం మొక్కలకు ఖర్చులు (₹) నమోదు చేయండి. ఖాళీగా వదిలితే ₹0.00.',
      'cost_cat_seeds': 'విత్తనాలు (₹)',
      'cost_cat_seedling_or_seed': 'నారు లేదా విత్తన ఖర్చు (₹)',
      'cost_cat_fertilizers': 'ఎరువులు (₹)',
      'cost_cat_organic_inputs': 'సేంద్రియ ఇన్‌పుట్లు (₹)',
      'cost_cat_biological_inputs': 'జీవ ఇన్‌పుట్లు (₹)',
      'cost_cat_labour': 'కూలీ ఖర్చు (₹)',
      'cost_cat_irrigation': 'నీటిపారుదల (₹)',
      'cost_cat_machinery': 'యంత్రాల ఖర్చు (₹)',
      'cost_cat_transportation': 'రవాణా (₹)',
      'cost_cat_other': 'ఇతర ఖర్చులు (₹)',
      'cost_calculate_btn': 'లెక్కించు',
      'cost_clear_btn': 'క్లియర్',
      'cost_save_btn': 'అంచనాను సేవ్ చేయి',
      'cost_saved_toast': 'అంచనా ఆఫ్‌లైన్‌లో సేవ్ చేయబడింది.',
      'cost_result_title': 'ఖర్చు సారాంశం (వినియోగదారు ధరలు)',
      'cost_total_label': 'మొత్తం అంచనా ఖర్చు',
      'cost_per_acre_label': 'ఎకరాకు ఖర్చు',
      'cost_per_plant_label': 'మొక్కకు ఖర్చు',
      'cost_highest_label': 'అత్యధిక ఖర్చు విభాగం',
      'cost_breakdown_label': 'ఖర్చుల వివరాలు',
      'cost_saved_header': 'సేవ్ చేసిన ఆఫ్‌లైన్ అంచనాలు',
      'cost_no_saved': 'ఇంకా సేవ్ చేసిన అంచనాలు లేవు.',
      'cost_compare_btn': 'ఎంచుకున్న రెండింటిని పోల్చండి',
      'cost_compare_title': 'అంచనాల పోలిక',
      'cost_compare_diff': 'తేడా (అంచనా B - అంచనా A)',
      'cost_delete_btn': 'తొలగించు',
      'cost_err_invalid_number': 'దయచేసి సరైన సంఖ్యను నమోదు చేయండి.',
      'cost_err_negative': 'రుణాత్మక విలువలు అనుమతించబడవు.',
      'cost_err_acres_required': 'దయచేసి ఎకరాలలో భూమి విస్తీర్ణం నమోదు చేయండి.',
      'cost_err_plants_required': 'దయచేసి మొక్కల సంఖ్యను నమోదు చేయండి.',
      'cost_err_acres_zero': 'భూమి విస్తీర్ణం సున్నా కంటే ఎక్కువగా ఉండాలి.',
      'cost_err_plants_zero': 'మొక్కల సంఖ్య సున్నా కంటే ఎక్కువగా ఉండాలి.',
      'classes_unit': 'తరగతులు',
      'model_still_loading': 'ఆఫ్‌లైన్ మోడல் ఇంకా లోడ్ అవుతోంది.',
      'cam_perm_permanent':
          'కెమెరా అనుమతి శాశ్వతంగా నిరాకరించబడింది. Android సెట్టింగ్‌లలో ప్రారంభించండి లేదా గ్యాలరీని ఉపయోగించండి.',
      'cam_perm_denied':
          'కెమెரா అనుమతి నిరాకరించబడింది. దయచేసి కెమెరా అనుమతి ఇవ్వండి లేదా గ్యాలరీ నుండి ఫోటోను ఎంచుకోండి.',
      'analyze_failed': 'చిత్రాన్ని విశ్లేషించడంలో విఫలమైంది',
      'reeval_failed': 'పునఃపరిశీలన విఫలమైంది',
      'err_img_empty': 'ఎంచుకున్న చిత్రం ఫైల్ ఖాళీగా ఉంది.',
      'err_img_corrupt':
          'చిత్రాన్ని డీకోడ్ చేయలేకపోయాము. దయచేసి సరైన JPEG లేదా PNG ఫైల్‌ను ఎంచుకోండి.',
      'err_img_too_small':
          'చిత్రం రిజల్యూషన్ ({w}x{h}) చాలా తక్కువగా ఉంది. దయచేసి స్పష్టమైన దగ్గరి ఫోటోను ఉపయోగించండి.',
      'metric_resolution': 'రిజల్యూషన్',
      'metric_sharpness': 'స్పష్టత',
      'metric_brightness': 'ప్రకాశం',
      'metric_leaf_area': 'ఆకు ప్రాంతం',
      'qi_blurred':
          'చిత్రం మసకగా కనిపిస్తోంది (స్పష్టత స్కోర్ {val}). కెమెరాను కదలకుండా పట్టుకుని ఆకుపై ఫోకస్ చేయండి.',
      'qi_too_dark':
          'వెలుతురు చాలా తక్కువగా ఉంది. ప్రకాశవంతమైన సహజ వెలుతురులోకి వెళ్లండి.',
      'qi_overexposed':
          'చిత్రం ఎక్కువ వెలుతురుతో ఉంది. నేరుగా పడే తీవ్రమైన ఎండను నివారించండి.',
      'qi_low_foliage':
          'ఆకు స్పష్టంగా కనిపించడం లేదు లేదా కెమెరా చాలా దూరంలో ఉంది. ఒక దగ్గరి ఆకుతో ఫ్రేమ్‌ను నింపండి.',
      'model_score_line':
          'మోడల్ స్కోర్ (అన్‌కాలిబ్రేటెడ్ సాఫ్ట్‌మ్యాక్స్): {score}%  |  టాప్-2 తేడా: {margin}%  |  {ms} ms',
      'next_candidate_line': '{crop} లో తదుపరి అవకాశం: {disease} ({score}%)',
      'inference_latency_line':
          'నిర్ధారణ సమయం: {ms} ms (పంటలో తేడా: {margin}%)',
      'ur_crop_mismatch':
          'మోడల్ లక్షణాలు {selectedCrop} కంటే {globalCrop} ({globalDisease}) తో ఎక్కువగా సరిపోలుతున్నాయి. వెడల్పాటి నేపథ్యం లేదా సరిపోలని పంట ఎంపిక వల్ల ఇది జరగవచ్చు.',
      'ur_narrow_margin':
          '{topDisease} మరియు {secondDisease} మధ్య అస్పష్టమైన సంకేతం (తక్కువ టాప్-1/టాప్-2 తేడా).',
      'ur_low_global':
          'టాప్ రెండు గ్లోబల్ మోడల్ అవుట్‌పుట్‌ల మధ్య తక్కువ తేడా ఉంది.',
      'other_classes_label': 'ఇతర తరగతులు',
      'another_crop_label': 'మరో పంట',
      'history_header': 'ఇటీవలి ఆఫ్‌లైన్ పరీక్షలు',
      'history_empty': 'ఇంకా ఆఫ్‌లైన్ పరీక్ష రికార్డులు లేవు.',
      'history_reliable_tag': 'మద్దతు ఉన్న పరీక్ష',
      'history_uncertain_tag': 'అనిశ్చిత స్థితి',
      'history_score_prefix': 'స్కోర్',
      'delete_confirm_title': 'సేవ్ చేసిన రికార్డును తొలగించాలా?',
      'delete_confirm_cost_body':
          'ఈ ఆఫ్‌లైన్ ఖర్చు అంచనా శాశ్వతంగా తొలగించబడుతుంది.',
      'delete_confirm_history_body':
          'ఈ ఆఫ్‌లైన్ ఆకు పరీక్ష రికార్డు శాశ్వతంగా తొలగించబడుతుంది.',
      'cancel_btn': 'రద్దు చేయండి',
      'kb_description': 'వివరణ',
      'kb_translation_notice_complete':
          'అన్ని పంటలు, తెగుళ్లు, నివారణలు మరియు విధానాల సమాచారం తెలుగులో ఆఫ్‌లైన్‌లో అందుబాటులో ఉంది; శాస్త్రీయ ఖచ్చితత్వం కోసం వ్యాధికారక లాటిన్ పేర్లు ఆంగ్లంలో ఉంచబడ్డాయి.',
      'cls_chilli_cercospora_leaf_spot': 'సెర్కోస్పోరా ఆకు మచ్చ',
      'cls_chilli_healthy': 'ఆరోగ్యకరమైనది',
      'cls_chilli_mites_and_thrips': 'నల్లి మరియు తామరపురుగులు',
      'cls_chilli_nutritional_deficiency': 'పోషక లోపం',
      'cls_chilli_powdery_mildew': 'బూడిద తెగులు',
      'cls_groundnut_early_leaf_spot': 'ముందస్తు ఆకు మచ్చ',
      'cls_groundnut_healthy': 'ఆరోగ్యకరమైనది',
      'cls_groundnut_late_leaf_spot': 'ఆలస్య ఆకు మచ్చ',
      'cls_groundnut_nutrition_deficiency': 'పోషక లోపం',
      'cls_groundnut_rust': 'తుప్పు తెగులు',
      'cls_radish_black_leaf_spot': 'నల్ల ఆకు మచ్చ',
      'cls_radish_downy_mildew': 'మజ్జిగ తెగులు (డౌనీ మిల్డ్యూ)',
      'cls_radish_flea_beetle': 'ఫ్లీ బీటిల్ పురుగు',
      'cls_radish_healthy': 'ఆరోగ్యకరమైనది',
      'cls_radish_mosaic_virus': 'మొజాయిక్ వైరస్',
      'cls_rice_brown_spot': 'గోధుమ మచ్చ తెగులు',
      'cls_rice_healthy': 'ఆరోగ్యకరమైనది',
      'cls_rice_leaf_blast': 'ఆకు అగ్గి తెగులు (బ్లాస్ట్)',
      'cls_rice_neck_blast': 'మెడ విరుపు తెగులు',
      'cls_tomato_bacterial_spot': 'బాక్టీరియా మచ్చ',
      'cls_tomato_early_blight': 'ముందస్తు మాడు తెగులు',
      'cls_tomato_healthy': 'ఆరోగ్యకరమైనది',
      'cls_tomato_late_blight': 'ఆలస్య మాడు తెగులు',
      'cls_tomato_septoria_leaf_spot': 'సెప్టోరియా ఆకు మచ్చ',
      'nav_home': 'హోమ్',
      'nav_records': 'నా రికార్డులు',
      'status_online': 'ఆన్‌లైన్',
      'status_checking': 'సింక్',
      'last_sync_label': 'చివరి సింక్',
      'last_sync_never': 'ఆఫ్‌లైన్ ఆధారం (ఇంకా సింక్ కాలేదు)',
      'sync_refresh_btn': 'అప్‌డేట్ సింక్',
      'sync_in_progress': 'ధృవీకరించబడిన ఆన్‌లైన్ సమాచారం సింక్ అవుతోంది...',
      'sync_queued_msg': 'నెట్‌వర్క్ వచ్చిన తర్వాత సింక్ క్యూలో ఉంది.',
      'model_status_label': 'పరికర AI మోడల్',
      'model_status_ready_short': 'సిద్ధం (24 తరగతులు)',
      'model_status_loading_short': 'లోడ్ అవుతోంది...',
      'model_status_error_short': 'అందుబాటులో లేదు',
      'home_welcome_title': 'అగ్రివిజన్ AI డ్యాష్‌బోర్డ్',
      'home_welcome_subtitle':
          'ఆఫ్‌లైన్ ఆకు పరీక్ష, రైతు సహాయం, ఖర్చు అంచనా మరియు సేవ్ చేసిన రికార్డులు.',
      'home_card_detect': 'పంట తెగులు గుర్తింపు',
      'home_card_detect_desc': '5 పంటల కోసం పరికరంలోనే ఆకు పరీక్ష',
      'home_card_guide': 'రైతు సహాయం',
      'home_card_guide_desc': 'ధృవీకరించిన లక్షణాలు, నివారణ & సురక్షిత యాజమాన్యం',
      'home_card_cost': 'పంట ఖర్చు అంచనా',
      'home_card_cost_desc': 'ఎకరా / మొక్క వారీ ₹ బడ్జెట్ మరియు మార్కెట్ సూచన',
      'home_card_records': 'నా రికార్డులు',
      'home_card_records_desc': 'సేవ్ చేసిన ఆకు పరీక్షలు & ఖర్చు అంచనాలు',
      'wx_title': 'వాతావరణం & పంట సలహా',
      'wx_region_label': 'ప్రాంతం',
      'wx_temp': 'ఉష్ణోగ్రత',
      'wx_humidity': 'తేమ',
      'wx_precip': 'వర్షం',
      'wx_wind': 'గాలి',
      'wx_soil_temp': 'నేల 0cm',
      'wx_expired_banner':
          'సేవ్ చేసిన వాతావరణ సమాచారం గడువు ముగిసింది. రిఫ్రెష్ చేయడానికి ఆన్‌లైన్ అవ్వండి.',
      'wx_cached_label': 'క్యాష్ చేసిన సమాచారం',
      'wx_live_label': 'ఆన్‌లైన్ అప్‌డేట్',
      'wx_offline_unavailable':
          'ముందుగా క్యాష్ లేకుండా ఆఫ్‌లైన్‌లో వాతావరణ సమాచారం అందుబాటులో లేదు.',
      'wx_source_label': 'మూలం',
      'adv_high_humidity_title': 'అధిక తేమ — పొలం పరిశీలన పెంచండి',
      'adv_high_humidity_body':
          'గాలిలో తేమ ఎక్కువగా ({val}%) ఉంది. కింది ఆకులపై తొలి శిలీంధ్ర మచ్చలను గమనించండి.',
      'adv_rain_title': 'వర్షం — ఆకు పిచికారీ వాయిదా వేయండి',
      'adv_rain_body':
          'వర్షపాతం {val} మి.మీ నమోదైంది. తడి ఆకులపై పిచికారీ చేయవద్దు.',
      'adv_wind_title': 'ఎక్కువ గాలి — పిచికారీ చెదరే ప్రమాదం',
      'adv_wind_body':
          'గాలి వేగం {val} కి.మీ/గం. గాలి తగ్గే వరకు పిచికారీ ఆపండి.',
      'adv_heat_title': 'అధిక వేడి — నేల తేమను గమనించండి',
      'adv_heat_body':
          'ఉష్ణోగ్రత {val} °C. ఉదయం లేదా సాయంత్రం చల్లని వేళల్లో నీరు పెట్టండి.',
      'adv_moderate_title': 'సాధారణ పొలం వాతావరణం',
      'adv_moderate_body':
          'వర్షం లేదా గాలి అడ్డంకులు లేవు. సాధారణ పంట పరిశీలన కొనసాగించండి.',
      'kb_refresh_btn': 'గైడ్ రిఫ్రెష్',
      'kb_provenance_bundled': 'బండిల్డ్ ఆఫ్‌లైన్ ఆధారం',
      'kb_provenance_synced': 'ఆన్‌లైన్‌లో అప్‌డేట్ అయింది',
      'kb_provenance_cached': 'క్యాష్ ఆన్‌లైన్ అప్‌డేట్',
      'kb_updated_toast': 'విజ్ఞాన సమాచారం సింక్ చేయబడింది.',
      'kb_queued_toast': 'ఆఫ్‌లైన్: ఇంటర్నెట్ వచ్చాక సింక్ చేయబడుతుంది.',
      'kb_clear_cache_btn': 'క్యాష్ క్లియర్',
      'kb_cache_cleared_toast': 'ఆన్‌లైన్ క్యాష్ క్లియర్ అయింది (వినియోగదారు రికార్డులు సురక్షితంగా ఉన్నాయి).',
      'mkt_title': 'AGMARKNET మార్కెట్ ధరల సూచన (ఐచ్ఛికం)',
      'mkt_disclaimer':
          'హోల్‌సేల్ పంట విక్రయ సూచన ధరలు మాత్రమే (₹/క్వింటాల్). మీ సాగు ఖర్చులలో కలపబడవు.',
      'mkt_refresh_btn': 'ధరలు రిఫ్రెష్',
      'mkt_unconfigured':
          'బ్యాకెండ్‌లో AGMARKNET API కీ సెటప్ కాలేదు. మీ స్థానిక ధరను నమోదు చేయండి.',
      'mkt_offline': 'ఆఫ్‌లైన్: లైవ్ మార్కెట్ ధరల కోసం ఇంటర్నెట్ అవసరం.',
      'mkt_expired':
          'మునుపటి మార్కెట్ ధర క్యాష్ గడువు ముగిసింది (>30 నిమి). రిఫ్రెష్ చేయడానికి ఆన్‌లైన్ అవ్వండి.',
      'mkt_unavailable': 'మార్కెట్ ధరల సేవ తాత్కాలికంగా అందుబాటులో లేదు.',
      'mkt_modal_price': 'మోడల్ ధర',
      'mkt_range_price': 'శ్రేణి',
      'mkt_arrival_date': 'నివేదిక తేదీ',
      'rec_title': 'నా సేవ్ చేసిన పొలం రికార్డులు',
      'rec_subtitle':
          'ఆఫ్‌లైన్‌లో సురక్షితంగా సేవ్ చేయబడింది; ఆన్‌లైన్ క్యాష్ క్లియరెన్స్ వల్ల చెరిగిపోదు.',
      'rec_filter_all': 'అన్నీ',
      'rec_filter_screenings': 'పరీక్షలు',
      'rec_filter_costs': 'ఖర్చు అంచనాలు',
      'rec_empty_all': 'ఇంకా సేవ్ చేసిన పరీక్షలు లేదా ఖర్చు అంచనాలు లేవు.',
      'rec_experimental_note':
          'ప్రయోగాత్మక క్లోజ్-అప్ మోడల్ రికార్డు — నిపుణుడితో నిర్ధారించుకోండి.',
      'diag_saved_badge': 'పరీక్ష నా రికార్డులలో సేవ్ చేయబడింది.',
      'diag_view_records_btn': 'నా రికార్డులలో చూడండి',
      'gradcam_title': 'మోడల్ దృష్టి హీట్ మ్యాప్ (Grad-CAM)',
      'gradcam_mode_overlay': 'అతివ్యాప్తి',
      'gradcam_mode_original': 'అసలు చిత్రం',
      'gradcam_mode_split': 'పోల్చండి',
      'gradcam_opacity_label': 'హీట్-మ్యాప్ స్పష్టత',
      'gradcam_legend_low': 'తక్కువ ప్రభావం',
      'gradcam_legend_high': 'ఎక్కువ ప్రభావం',
      'gradcam_disclaimer':
          'Grad-CAM వర్గీకరణపై ప్రభావం చూపిన భాగాలను మాత్రమే చూపుతుంది; ఇది ఖచ్చితమైన వ్యాధి విస్తీర్ణ కొలత కాదు.',
      'calibrated_score_line':
          'కాలిబ్రేటెడ్ స్కోర్: {cal}% (T={temp}) | అసలు సాఫ్ట్‌మ్యాక్స్: {raw}%',
      'healthy_status_badge': 'ఆరోగ్యకరమైన ఆకు — సాధారణ పంట సంరక్షణ మాత్రమే',
      'diseased_status_badge': 'అనుమానిత స్థితి — నిపుణుడు/గైడ్‌తో నిర్ధారించండి',
      'field_collect_title': 'పొలం ఫోటో సేకరణ లాగ్ (లక్ష్యం: 30+)',
      'field_collect_subtitle':
          'బృందం తీసిన నిజమైన పొలం ఫోటోల వివరాలను మాత్రమే నమోదు చేయండి; నకిలీ చిత్రాలను చేర్చవద్దు.',
      'field_collect_progress': 'నమోదైన నిజమైన ఫోటోలు: {count} / 30 (మిగిలినవి {remaining})',
      'field_collect_btn': 'ఈ ఫోటోను రిజిస్టర్‌లో నమోదు చేయండి',
      'field_collect_export_btn': 'CSV రిజిస్టర్ కాపీ చేయండి',
      'field_collect_saved_toast': 'పొలం ఫోటో వివరం ఆఫ్‌లైన్‌లో సేవ్ చేయబడింది.',
      'field_collect_copied_toast': 'పొలం సేకరణ CSV కాపీ చేయబడింది.',
      'field_collect_condition_hint': 'పొలంలో కనిపించిన స్థితి (ఉదా. ఆకు మచ్చ / ఆరోగ్యం)',
      'field_collect_location_hint': 'జిల్లా / గ్రామం',
      'field_collect_empty':
          'ఇంకా 0 స్వయంగా తీసిన పొలం ఫోటోలు నమోదు కాలేదు (30 మిగిలి ఉన్నాయి).',
      'severity_title': 'కనిపించే ఆకు వ్యాధి తీవ్రత అంచనా',
      'severity_status_pending': 'నిపుణుల నిర్ధారణ పెండింగ్‌లో ఉంది',
      'severity_body':
          'తీవ్రత అంచనా ప్రస్తుతం ధృవీకరించబడిన సెగ్మెంటేషన్ మోడల్ మరియు నిపుణుల ప్రమాణాల కోసం పెండింగ్‌లో ఉంది. వర్గీకరణ స్కోర్ తీవ్రతగా ఉపయోగించబడదు.',
      'severity_scope_note':
          'ధృవీకరణ తర్వాత ప్రారంభించినప్పుడు కూడా ఇది ఫోటోలో కనిపించే ఆకు భాగానికి మాత్రమే వర్తిస్తుంది; మొత్తం పొలానికి కాదు.',
      'field_select_title': 'పొలాన్ని ఎంచుకోండి లేదా కొత్తది సృష్టించండి',
      'field_create_btn': 'కొత్త పొలం',
      'field_name_label': 'పొలం పేరు',
      'field_name_hint': 'ఉదా. ఉత్తర ప్లాట్ / తూర్పు పొలం',
      'field_default_name': 'సాధారణ వ్యవసాయ ప్లాట్',
      'field_notes_label': 'పొలం గమనికలు (ఐచ్ఛికం)',
      'field_timeline_title': 'పొలం వారీ పరీక్షల టైమ్‌లైన్',
      'field_compare_btn': 'పోల్చండి',
      'field_compare_title': 'రికార్డుల పక్కపక్కనే పోలిక',
      'field_compare_select_hint': 'పోల్చడానికి ఒకే పొలంలో 2 రికార్డులను ఎంచుకోండి.',
      'field_compare_disclaimer':
          'పోలిక రెండు వేర్వేరు ఆకు చిత్రాలను మాత్రమే చూపుతుంది; సంబంధం లేని ఆకులతో పొలం వ్యాధి పురోగతిని నిర్ధారించలేము.',
      'filter_all_fields': 'అన్ని పొలాలు',
      'filter_status_all': 'అన్ని స్థితులు',
      'filter_status_supported': 'సరిపోలిన ఫలితం',
      'filter_status_uncertain': 'అనిశ్చిత ఫాల్‌బ్యాక్',
      'save_to_field_btn': 'పొలం చరిత్రలో సేవ్ చేయండి',
      'saved_to_field_toast': 'ఎంచుకున్న పొలం చరిత్రలో సేవ్ చేయబడింది.',
      'save_btn': 'సేవ్ చేయండి',
      'model_version_label': 'మోడల్',
      'gal_perm_denied':
          'గ్యాలరీ/ఫోటో అనుమతి నిరాకరించబడింది. ఆకు ఫోటోను ఎంచుకోవడానికి Android సెట్టింగ్‌లలో ఫోటో అనుమతి ఇవ్వండి.',
      'gal_perm_permanent':
          'గ్యాలరీ అనుమతి శాశ్వతంగా నిరాకరించబడింది. Android సెట్టింగ్‌లలో ఫోటో అనుమతిని ఆన్ చేయండి.',
      'soil_bg_caution':
          'బయటి మట్టి లేదా విస్తృత ఆకుల నేపథ్యం గుర్తించబడింది; {crop} పంటలో మాత్రమే జాగ్రత్తగా పోలిక చూపబడుతోంది. నిపుణుడితో నిర్ధారించండి.',
    },
  };
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      ['en', 'ta', 'hi', 'te'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
