import 'package:boctrust_savings_loan/module/savings/model/savings_plan_models.dart';
import 'package:boctrust_savings_loan/module/savings/model/savings_plan_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SavingsProgressPresentation progress({String? principal, String? target}) =>
      savingsProgressPresentation(
        SavingsPlan(
          id: 'plan-1',
          type: SavingsProductType.smartSave,
          name: 'Savings goal',
          status: SavingsPlanStatus.active,
          principal: principal,
          target: target,
        ),
        now: DateTime(2026, 12, 16),
        hidden: false,
      );

  test('progress is only for a usable target', () {
    final partial = progress(principal: '2500.00', target: '5000.00');
    expect(partial.targetFraction, 0.5);
    expect(partial.targetReached, isFalse);

    final reached = progress(principal: '5000.00', target: '4500.00');
    expect(reached.targetFraction, 1.0);
    expect(reached.targetReached, isTrue);

    final zeroTarget = progress(principal: '5000.00', target: '0.00');
    expect(zeroTarget.targetFraction, isNull);
    expect(zeroTarget.isEmpty, isTrue);

    final missingPrincipal = progress(target: '4500.00');
    expect(missingPrincipal.targetFraction, isNull);
    expect(missingPrincipal.isEmpty, isTrue);
  });
}
