import '../../diagnosis/domain/crop_type.dart';

enum EstimationMode {
  perAcre('per_acre'),
  perPlant('per_plant');

  const EstimationMode(this.id);
  final String id;

  static EstimationMode fromId(String raw) {
    for (final m in EstimationMode.values) {
      if (m.id == raw) return m;
    }
    throw FormatException('Unknown estimation mode: $raw');
  }
}

enum ExpenseCategory {
  seeds('seeds'),
  seedlingOrSeed('seedling_or_seed'),
  fertilizers('fertilizers'),
  organicInputs('organic_inputs'),
  biologicalInputs('biological_inputs'),
  labour('labour'),
  irrigation('irrigation'),
  machinery('machinery'),
  transportation('transportation'),
  other('other');

  const ExpenseCategory(this.id);
  final String id;

  static const List<ExpenseCategory> perAcreCategories = [
    ExpenseCategory.seeds,
    ExpenseCategory.fertilizers,
    ExpenseCategory.organicInputs,
    ExpenseCategory.biologicalInputs,
    ExpenseCategory.labour,
    ExpenseCategory.irrigation,
    ExpenseCategory.machinery,
    ExpenseCategory.transportation,
    ExpenseCategory.other,
  ];

  static const List<ExpenseCategory> perPlantCategories = [
    ExpenseCategory.seedlingOrSeed,
    ExpenseCategory.fertilizers,
    ExpenseCategory.organicInputs,
    ExpenseCategory.biologicalInputs,
    ExpenseCategory.labour,
    ExpenseCategory.other,
  ];

  static ExpenseCategory? tryFromId(String raw) {
    for (final c in ExpenseCategory.values) {
      if (c.id == raw) return c;
    }
    return null;
  }
}

class ExpenseBreakdownItem {
  const ExpenseBreakdownItem({
    required this.category,
    required this.enteredAmount,
    required this.totalAmount,
    required this.shareRatio,
  });

  final ExpenseCategory category;
  final double enteredAmount;
  final double totalAmount;
  final double shareRatio;
}

class CostEstimateRecord {
  const CostEstimateRecord({
    required this.id,
    required this.crop,
    required this.createdAt,
    required this.mode,
    required this.quantity,
    required this.expenses,
    required this.totalCost,
    required this.costPerAcre,
    required this.costPerPlant,
    required this.highestCategory,
    required this.breakdown,
    this.priceSourceType = 'user_entered',
    this.priceLocation,
    this.priceLastUpdated,
  });

  final String id;
  final CropType crop;
  final DateTime createdAt;
  final EstimationMode mode;

  /// Acres when [mode] == [EstimationMode.perAcre], or plant count when [EstimationMode.perPlant].
  final double quantity;
  final Map<ExpenseCategory, double> expenses;
  final double totalCost;
  final double? costPerAcre;
  final double? costPerPlant;
  final ExpenseCategory? highestCategory;
  final List<ExpenseBreakdownItem> breakdown;
  final String priceSourceType;
  final String? priceLocation;
  final String? priceLastUpdated;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'crop': crop.id,
      'created_at': createdAt.toIso8601String(),
      'mode': mode.id,
      'quantity': quantity,
      'expenses': {
        for (final entry in expenses.entries) entry.key.id: entry.value,
      },
      'total_cost': totalCost,
      'cost_per_acre': costPerAcre,
      'cost_per_plant': costPerPlant,
      'highest_category': highestCategory?.id,
      'price_source_type': priceSourceType,
      'price_location': priceLocation,
      'price_last_updated': priceLastUpdated,
    };
  }

  /// Parses a persisted record, returning null if required fields are invalid or corrupt.
  static CostEstimateRecord? tryFromJson(Map<String, dynamic> json) {
    try {
      final id = json['id'] as String?;
      final cropId = json['crop'] as String?;
      final createdStr = json['created_at'] as String?;
      final modeId = json['mode'] as String?;
      final qtyNum = json['quantity'] as num?;
      final rawExpenses = json['expenses'] as Map<String, dynamic>?;
      final totalNum = json['total_cost'] as num?;

      if (id == null ||
          id.isEmpty ||
          cropId == null ||
          createdStr == null ||
          modeId == null ||
          qtyNum == null ||
          rawExpenses == null ||
          totalNum == null) {
        return null;
      }

      final crop = CropType.values.firstWhere((c) => c.id == cropId);
      final mode = EstimationMode.fromId(modeId);
      final createdAt = DateTime.parse(createdStr);
      final quantity = qtyNum.toDouble();
      if (quantity <= 0 || totalNum < 0) return null;

      final parsedExpenses = <ExpenseCategory, double>{};
      for (final entry in rawExpenses.entries) {
        final cat = ExpenseCategory.tryFromId(entry.key);
        final val = (entry.value as num?)?.toDouble();
        if (cat == null || val == null || val < 0) return null;
        parsedExpenses[cat] = val;
      }

      final multiplier = mode == EstimationMode.perAcre ? quantity : 1.0;
      final totalCost = totalNum.toDouble();
      final breakdown = <ExpenseBreakdownItem>[];
      ExpenseCategory? highestCat;
      double highestVal = -1.0;

      final orderedCats = mode == EstimationMode.perAcre
          ? ExpenseCategory.perAcreCategories
          : ExpenseCategory.perPlantCategories;
      for (final cat in orderedCats) {
        final entered = parsedExpenses[cat] ?? 0.0;
        final scaled = entered * multiplier;
        final share = totalCost > 0 ? scaled / totalCost : 0.0;
        breakdown.add(
          ExpenseBreakdownItem(
            category: cat,
            enteredAmount: entered,
            totalAmount: scaled,
            shareRatio: share,
          ),
        );
        if (scaled > 0 && scaled > highestVal) {
          highestVal = scaled;
          highestCat = cat;
        }
      }

      return CostEstimateRecord(
        id: id,
        crop: crop,
        createdAt: createdAt,
        mode: mode,
        quantity: quantity,
        expenses: parsedExpenses,
        totalCost: totalCost,
        costPerAcre: (json['cost_per_acre'] as num?)?.toDouble(),
        costPerPlant: (json['cost_per_plant'] as num?)?.toDouble(),
        highestCategory: highestCat,
        breakdown: breakdown,
        priceSourceType: (json['price_source_type'] as String?) ?? 'user_entered',
        priceLocation: json['price_location'] as String?,
        priceLastUpdated: json['price_last_updated'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

class CostComparisonResult {
  const CostComparisonResult({
    required this.first,
    required this.second,
    required this.totalDifference,
  });

  final CostEstimateRecord first;
  final CostEstimateRecord second;

  /// `second.totalCost - first.totalCost`
  final double totalDifference;
}
