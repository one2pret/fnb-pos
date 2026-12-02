import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/supabase_config.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_login_cubit.dart';
import 'package:fnb_pos/features/owner_login/owner_login_page.dart';
import 'package:fnb_pos/features/owner_login/supabase_owner_auth_repository.dart';
import 'package:material_ui/material_ui.dart';

InMemoryOwnerAuthRepository fakeAuth() =>
    InMemoryOwnerAuthRepository({'owner@warung-a.id': 'rahasia123'});

Future<void> pumpLogin(WidgetTester tester, OwnerAuthRepository auth, {VoidCallback? onLoggedIn}) async {
  await tester.pumpWidget(MaterialApp(
    home: BlocProvider(
      create: (_) => OwnerLoginCubit(auth: auth),
      child: OwnerLoginPage(onLoggedIn: (_) => onLoggedIn?.call()),
    ),
  ));
}

Future<void> fillAndSubmit(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.byKey(const Key('owner-email')), email);
  await tester.enterText(find.byKey(const Key('owner-password')), password);
  await tester.tap(find.byKey(const Key('owner-login-submit')));
  await tester.pumpAndSettle();
}

void main() {
  group('OwnerLoginCubit', () {
    test('email + password benar → success', () async {
      final auth = fakeAuth();
      final cubit = OwnerLoginCubit(auth: auth);
      await cubit.submit(email: '  Owner@Warung-A.id ', password: 'rahasia123');
      expect(cubit.state.status, OwnerLoginStatus.success);
      expect(auth.signedInEmail, 'owner@warung-a.id');
    });

    test('password salah → failure invalidCredentials', () async {
      final cubit = OwnerLoginCubit(auth: fakeAuth());
      await cubit.submit(email: 'owner@warung-a.id', password: 'salah');
      expect(cubit.state.status, OwnerLoginStatus.failure);
      expect(cubit.state.failure, LoginFailureReason.invalidCredentials);
    });

    test('isian kosong tidak menghubungi server', () async {
      final auth = fakeAuth()..failWith = LoginFailureReason.network;
      final cubit = OwnerLoginCubit(auth: auth);
      await cubit.submit(email: '', password: '');
      expect(cubit.state.inputError, OwnerLoginInputError.emptyFields);
      expect(cubit.state.failure, isNull);
    });

    test('format email salah', () async {
      final cubit = OwnerLoginCubit(auth: fakeAuth());
      await cubit.submit(email: 'owner-warung', password: 'x');
      expect(cubit.state.inputError, OwnerLoginInputError.invalidEmail);
    });
  });

  group('reasonForAuthError (Supabase → alasan)', () {
    test('kode error dikenali', () {
      expect(reasonForAuthError(code: 'invalid_credentials'), LoginFailureReason.invalidCredentials);
      expect(reasonForAuthError(code: 'email_not_confirmed'), LoginFailureReason.emailNotConfirmed);
      expect(reasonForAuthError(code: 'over_request_rate_limit'), LoginFailureReason.tooManyRequests);
    });

    test('server lama tanpa kode: dikenali dari pesan / status', () {
      expect(reasonForAuthError(message: 'Invalid login credentials'), LoginFailureReason.invalidCredentials);
      expect(reasonForAuthError(statusCode: '429'), LoginFailureReason.tooManyRequests);
      expect(reasonForAuthError(message: 'aneh'), LoginFailureReason.unknown);
    });
  });

  group('SupabaseConfig', () {
    test('kosong → mode demo (null)', () {
      expect(SupabaseConfig.parse(url: '', publishableKey: ''), isNull);
    });

    test('publishable key diterima, garis miring di akhir URL dibuang', () {
      final c = SupabaseConfig.parse(url: 'https://abc.supabase.co/', publishableKey: 'sb_publishable_x');
      expect(c!.url, 'https://abc.supabase.co');
    });

    test('secret key ditolak supaya tidak bocor ke aplikasi', () {
      expect(
        () => SupabaseConfig.parse(url: 'https://abc.supabase.co', publishableKey: 'sb_secret_x'),
        throwsArgumentError,
      );
    });
  });

  group('OwnerLoginPage', () {
    testWidgets('login gagal menampilkan pesan bahasa Indonesia', (tester) async {
      await pumpLogin(tester, fakeAuth());
      await fillAndSubmit(tester, 'owner@warung-a.id', 'salah');
      expect(find.text('Email atau password salah.'), findsOneWidget);
    });

    testWidgets('offline menampilkan pesan koneksi', (tester) async {
      await pumpLogin(tester, fakeAuth()..failWith = LoginFailureReason.network);
      await fillAndSubmit(tester, 'owner@warung-a.id', 'rahasia123');
      expect(
        find.text('Tidak bisa terhubung ke server. Periksa koneksi internet lalu coba lagi.'),
        findsOneWidget,
      );
    });

    testWidgets('isian kosong', (tester) async {
      await pumpLogin(tester, fakeAuth());
      await tester.tap(find.byKey(const Key('owner-login-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Email dan password wajib diisi.'), findsOneWidget);
    });

    testWidgets('login benar memanggil onLoggedIn', (tester) async {
      var called = 0;
      await pumpLogin(tester, fakeAuth(), onLoggedIn: () => called++);
      await fillAndSubmit(tester, 'owner@warung-a.id', 'rahasia123');
      expect(called, 1);
      expect(find.byKey(const Key('owner-login-error')), findsNothing);
    });
  });
}
