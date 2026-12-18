import '../../diagnosis/domain/crop_type.dart';
import 'cost_models.dart';

class CostValidationException implements Exception {
  CostValidationException(this.errorKey, [this.category]);
  final String errorKey;
  final ExpenseCategory? category;

  @override
  String toString() => errorKey;
}

/// Transparent, offline agricultural cost calculation and validation engine.
abstract final class CostCalculator {
  static String formatInr(double amount) {
    final fixed = amount.toStringAsFixed(2);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final decPart = parts[1];
    final isNeg = intPart.startsWith('-');
    final digits = isNeg ? intPart.substring(1) : intPart;

    if (digits.length <= 3) {
      return '${isNeg ? '-' : ''}₹$digits.$decPart';
    }
    final last3 = digits.substring(digits.length - 3);
    final rest = digits.substring(0, digits.length - 3);
    final buf = StringBuffer();
    for (var i = 0; i < rest.length; i++) {
      final posFromRight = rest.length - i;
      buf.write(rest[i]);
      if (posFromRight > 1 && posFromRight % 2 == 1) {
        buf.write(',');
      }
    }
    return '${isNeg ? '-' : ''}₹$buf,$last3.$decPart';
  }

  static double parseNonNegativeExpense(
    String raw,
    ExpenseCategory category,
  ) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 0.0;
    final parsed = double.tryParse(trimmed);
    if (parsed == null || parsed.isNaN || parsed.isInfinite) {
      throw CostValidationException('cost_err_invalid_number', category);
    }
    if (parsed < 0) {
      throw CostValidationException('cost_err_negative', category);
    }
    return parsed;
  }

  static double parsePositiveQuantity(String raw, EstimationMode mode) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw CostValidationException(
        mode == EstimationMode.perAcre
            ? 'cost_err_acres_required'
            : 'cost_err_plants_required',
      );
    }
    final parsed = double.tryParse(trimmed);
    if (parsed == null || parsed.isNaN || parsed.isInfinite) {
      throw CostValidationException('cost_err_invalid_number');
    }
    if (parsed < 0) {
      throw CostValidationException('cost_err_negative');
    }
    if (parsed == 0) {
      throw CostValidationException(
        mode == EstimationMode.perAcre
            ? 'cost_err_acres_zero'
            : 'cost_err_plants_zero',
      );
    }
    return parsed;
  }

  static CostEstimateRecord calculate({
    required CropType crop,
    required EstimationMode mode,
    required String quantityInput,
    required Map<ExpenseCategory, String> rawExpenses,
    String? id,
    DateTime? now,
  }) {
    final quantity = parsePositiveQuantity(quantityInput, mode);
    final categories = mode == EstimationMode.perAcre
        ? ExpenseCategory.perAcreCategories
        : ExpenseCategory.perPlantCategories;

    final parsedExpenses = <ExpenseCategory, double>{};
    var enteredSum = 0.0;
    for (final cat in categories) {
      final val = parseNonNegativeExpense(rawExpenses[cat] ?? '', cat);
      parsedExpenses[cat] = val;
      enteredSum += val;
    }

    late final double totalCost;
    late final double? costPerAcre;
    late final double? costPerPlant;
    late final double multiplier;

    if (mode == EstimationMode.perAcre) {
      costPerAcre = enteredSum;
      totalCost = enteredSum * quantity;
      costPerPlant = null;
      multiplier = quantity;
    } else {
      totalCost = enteredSum;
      costPerPlant = totalCost / quantity;
      costPerAcre = null;
      multiplier = 1.0;
    }

    final breakdown = <ExpenseBreakdownItem>[];
    ExpenseCategory? highestCat;
    var highestVal = -1.0;

    for (final cat in categories) {
      final entered = parsedExpenses[cat] ?? 0.0;
      final totalAmount = entered * multiplier;
      final share = totalCost > 0 ? totalAmount / totalCost : 0.0;
      breakdown.add(
        ExpenseBreakdownItem(
          category: cat,
          enteredAmount: entered,
          totalAmount: totalAmount,
          shareRatio: share,
        ),
      );
      if (totalAmount > 0 && totalAmount > highestVal) {
        highestVal = totalAmount;
        highestCat = cat;
      }
    }

    final ts = now ?? DateTime.now();
    return CostEstimateRecord(
      id: id ?? 'est_${ts.microsecondsSinceEpoch}',
      crop: crop,
      createdAt: ts,
      mode: mode,
      quantity: quantity,
      expenses: parsedExpenses,
      totalCost: totalCost,
      costPerAcre: costPerAcre,
      costPerPlant: costPerPlant,
      highestCategory: highestCat,
      breakdown: breakdown,
      priceSourceType: 'user_entered',
    );
  }

  static CostComparisonResult compare(
    CostEstimateRecord first,
    CostEstimateRecord second,
  ) {
    return CostComparisonResult(
      first: first,
      second: second,
      totalDifference: second.totalCost - first.totalCost,
    );
  }
}
