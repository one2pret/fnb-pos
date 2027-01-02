import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/sync/relistenable.dart';

void main() {
  test('setiap pendengar mendapat stream baru, galat dan akhir stream diteruskan', () async {
    var created = 0;
    final stream = relistenable(() {
      created++;
      return Stream.fromIterable([1, 2]);
    });
    expect(await stream.toList(), [1, 2]);
    expect(await stream.toList(), [1, 2]);
    expect(created, 2);

    final failing = relistenable<int>(() => Stream.error(StateError('rusak')));
    await expectLater(failing.first, throwsStateError);
    await expectLater(failing.first, throwsStateError);
  });

  test('berhenti mendengarkan menutup sumbernya', () async {
    var cancelled = 0;
    final stream = relistenable(() => StreamController<int>(onCancel: () => cancelled++).stream);
    await stream.listen((_) {}).cancel();
    expect(cancelled, 1);
  });

  test('sumber yang baru siap nanti bisa didengarkan ulang', () async {
    final ready = Completer<List<int>>();
    final stream = watchWhenReady(ready.future, (values) => Stream<int>.fromIterable(values));
    final first = stream.toList();
    ready.complete([7]);
    expect(await first, [7]);
    expect(await stream.toList(), [7]);
  });
}
