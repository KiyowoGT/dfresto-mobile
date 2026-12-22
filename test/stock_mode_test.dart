import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';

void main() {
  test('StockMode enum values exist and have correct names', () {
    expect(StockMode.values, [
      StockMode.direct,
      StockMode.pool,
      StockMode.recipe,
      StockMode.none,
    ]);

    expect(StockMode.direct.name, 'direct');
    expect(StockMode.pool.name, 'pool');
    expect(StockMode.recipe.name, 'recipe');
    expect(StockMode.none.name, 'none');
  });
}
