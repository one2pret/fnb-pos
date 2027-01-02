/// Stream yang boleh didengarkan berkali-kali; setiap pendengar memanggil [create] untuk stream baru.
///
/// Stream dari database lokal hanya boleh didengarkan sekali. Layar yang dibangun ulang (HP diputar,
/// kasir mengunci layar lalu masuk lagi) mendengarkan dari awal, dan tanpa ini gagal dengan
/// "Stream has already been listened to".
Stream<T> relistenable<T>(Stream<T> Function() create) => Stream<T>.multi((out) {
      final sub = create().listen(out.add, onError: out.addError, onDone: out.close);
      out
        ..onPause = sub.pause
        ..onResume = sub.resume
        ..onCancel = sub.cancel;
    });

/// [watch] pada sumber yang baru siap nanti (database lokal sedang dibuka); boleh didengarkan berkali-kali.
Stream<T> watchWhenReady<S, T>(Future<S> source, Stream<T> Function(S source) watch) =>
    relistenable(() => Stream.fromFuture(source).asyncExpand(watch));
