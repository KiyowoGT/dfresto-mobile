import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/services/owner_transfer_service.dart';

void main() {
  test('frame parse menolak string asing', () {
    expect(OwnerTransferService.parseFrame('DFRJOIN1-abc'), isNull);
    expect(OwnerTransferService.parseFrame('DFRX1|ab|9|3|xx'), isNull);
    expect(OwnerTransferService.parseFrame('DFRX1|ab|1|3|xx')!.index, 1);
  });

  test('decode menolak paket terpotong dan kunci salah', () {
    expect(() => OwnerTransferService.decode(['AAAA'], 'DFR-AAAA'),
        throwsA(isA<FormatException>()));
  });
}
