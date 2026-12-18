import 'package:flutter/material.dart';

import '../../features/diagnosis/domain/crop_type.dart';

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

  String cropName(CropType crop) => t('crop_${crop.id}');

  String expenseCategoryName(String categoryId) => t('cost_cat_$categoryId');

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
