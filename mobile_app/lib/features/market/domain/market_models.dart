import '../../diagnosis/domain/crop_type.dart';

enum MarketStatus {
  verified,
  expiredCache,
  providerUnconfigured,
  offlineUnavailable,
  upstreamUnavailable,
}

class MarketPriceQuote {
  const MarketPriceQuote({
    required this.state,
    required this.district,
    required this.market,
    required this.commodity,
    this.variety,
    required this.unit,
    required this.minPrice,
    required this.maxPrice,
    required this.modalPrice,
    required this.arrivalDate,
  });

  final String state;
  final String district;
  final String market;
  final String commodity;
  final String? variety;
  final String unit;
  final double minPrice;
  final double maxPrice;
  final double modalPrice;
  final String arrivalDate;

  static MarketPriceQuote? tryFromJson(Map<String, dynamic> json) {
    try {
      final minP = (json['min_price'] as num?)?.toDouble();
      final maxP = (json['max_price'] as num?)?.toDouble();
      final modalP = (json['modal_price'] as num?)?.toDouble();
      final market = json['market'] as String?;
      final commodity = json['commodity'] as String?;
      final state = json['state'] as String? ?? '';
      final district = json['district'] as String? ?? '';
      final arrivalDate = json['arrival_date'] as String?;
      if (minP == null ||
          maxP == null ||
          modalP == null ||
          minP < 0 ||
          maxP < 0 ||
          modalP < 0 ||
          market == null ||
          commodity == null ||
          arrivalDate == null) {
        return null;
      }
      return MarketPriceQuote(
        state: state,
        district: district,
        market: market,
        commodity: commodity,
        variety: json['variety'] as String?,
        unit: (json['unit'] as String?) ?? 'INR/Quintal',
        minPrice: minP,
        maxPrice: maxP,
        modalPrice: modalP,
        arrivalDate: arrivalDate,
      );
    } catch (_) {
      return null;
    }
  }
}

class MarketPriceResult {
  const MarketPriceResult({
    required this.crop,
    required this.status,
    required this.source,
    required this.sourceUrl,
    this.retrievedAt,
    this.sourceUpdatedAt,
    this.isFromCache = false,
    this.items = const [],
  });

  final CropType crop;
  final MarketStatus status;
  final String source;
  final String sourceUrl;
  final DateTime? retrievedAt;
  final String? sourceUpdatedAt;
  final bool isFromCache;
  final List<MarketPriceQuote> items;

  bool get hasLivePrices =>
      status == MarketStatus.verified && items.isNotEmpty;
}
