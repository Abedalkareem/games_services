import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Awaits [future] and returns the `PlatformException` it throws.
Future<PlatformException> thrown(Future<Object?> future) async {
  try {
    await future;
  } on PlatformException catch (e) {
    return e;
  }
  fail('expected a PlatformException');
}
