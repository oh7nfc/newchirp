import 'package:flutter_test/flutter_test.dart';
import 'package:newchirp/services/radio_bridge.dart';

import 'chirp_test_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('catalog exposes the experimental Uniden UBC370CLT driver', () async {
    final source = requireChirpSourceForTests();
    final bridge = RadioBridge(sourcePath: source, newDriversPath: 'drivers');

    expect(await bridge.models(), contains('Uniden_UBC370CLT'));
    final instructions = await bridge.instructions('Uniden_UBC370CLT');
    expect(instructions.experimental, contains('experimental'));
    expect(instructions.info, contains('115200'));
    expect(instructions.preDownload, contains('switches itself off'));
  });
}
