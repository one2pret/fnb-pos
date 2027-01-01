import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/business_signup/business_registration_repository.dart';
import 'package:fnb_pos/features/business_signup/register_business_cubit.dart';
import 'package:fnb_pos/features/business_signup/register_business_page.dart';
import 'package:fnb_pos/features/business_signup/sign_up_cubit.dart';
import 'package:fnb_pos/features/business_signup/sign_up_page.dart';
import 'package:fnb_pos/features/business_signup/supabase_business_registration_repository.dart';
import 'package:fnb_pos/features/device/device_auth.dart';
import 'package:fnb_pos/features/device/device_registry.dart';
import 'package:fnb_pos/features/device/device_store.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/owner_login/supabase_owner_auth_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:material_ui/material_ui.dart';

InMemoryOwnerAuthRepository fakeAuth({bool confirm = false}) =>
    InMemoryOwnerAuthRepository({'owner@warung-a.id': 'rahasia123'}, requireEmailConfirmation: confirm);

const _existing = Outlet(id: 'o-1', tenantId: 't-a', name: 'Warung A - Pusat', pricing: OutletPricing(taxBps: 1000));

void useTabletView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> fillSignUp(WidgetTester tester, String email, String password, String confirm) async {
  await tester.enterText(find.byKey(const Key('sign-up-email')), email);
  await tester.enterText(find.byKey(const Key('sign-up-password')), password);
  await tester.enterText(find.byKey(const Key('sign-up-confirm')), confirm);
  await tester.ensureVisible(find.byKey(const Key('sign-up-submit')));
  await tester.tap(find.byKey(const Key('sign-up-submit')));
  await tester.pumpAndSettle();
}

Future<void> fillBusiness(WidgetTester tester, String owner, String business, String outlet) async {
  await tester.enterText(find.byKey(const Key('register-owner-name')), owner);
  await tester.enterText(find.byKey(const Key('register-business-name')), business);
  await tester.enterText(find.byKey(const Key('register-outlet-name')), outlet);
  await tester.ensureVisible(find.byKey(const Key('register-business-submit')));
  await tester.tap(find.byKey(const Key('register-business-submit')));
  await tester.pumpAndSettle();
}

/// Aplikasi lengkap dengan server palsu (alur perangkat belum terdaftar).
Future<({InMemoryOwnerAuthRepository auth, InMemoryOutletRepository outlets, InMemoryBusinessRegistrationRepository reg})>
    pumpApp(WidgetTester tester, {bool confirm = false, List<Outlet> outlets = const []}) async {
  useTabletView(tester);
  final auth = fakeAuth(confirm: confirm);
  final outletRepo = InMemoryOutletRepository(outlets);
  final reg = InMemoryBusinessRegistrationRepository(outlets: outletRepo);
  await tester.pumpWidget(PosApp(
    outletName: sampleOutletName,
    outletPricing: sampleOutletPricing,
    menuRepository: const InMemoryMenuRepository(sampleMenu),
    cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
    pinVerifier: const InMemoryPinVerifier(samplePins),
    server: ServerServices(
      ownerAuth: auth,
      outlets: outletRepo,
      devices: InMemoryDeviceRegistry(),
      deviceStore: InMemoryDeviceRegistrationStore(),
      deviceAuth: InMemoryDeviceAuth(),
      businessRegistration: reg,
    ),
  ));
  await tester.pumpAndSettle();
  return (auth: auth, outlets: outletRepo, reg: reg);
}

void main() {
  group('SignUpCubit', () {
    test('akun baru tanpa konfirmasi email → signedIn', () async {
      final auth = fakeAuth();
      final cubit = SignUpCubit(auth: auth);
      await cubit.submit(email: ' Baru@Bakso.id ', password: 'rahasia123', confirm: 'rahasia123');
      expect(cubit.state.status, SignUpStatus.signedIn);
      expect(auth.signedInEmail, 'baru@bakso.id');
    });

    test('server meminta konfirmasi email → confirmEmail, belum masuk', () async {
      final auth = fakeAuth(confirm: true);
      final cubit = SignUpCubit(auth: auth);
      await cubit.submit(email: 'baru@bakso.id', password: 'rahasia123', confirm: 'rahasia123');
      expect(cubit.state.status, SignUpStatus.confirmEmail);
      expect(cubit.state.email, 'baru@bakso.id');
      expect(auth.signedInEmail, isNull);
    });

    test('email sudah terdaftar → emailTaken', () async {
      final cubit = SignUpCubit(auth: fakeAuth());
      await cubit.submit(email: 'owner@warung-a.id', password: 'rahasia123', confirm: 'rahasia123');
      expect(cubit.state.failure, SignUpFailureReason.emailTaken);
    });

    test('isian dicek sebelum menghubungi server', () async {
      final auth = fakeAuth()..signUpFailWith = SignUpFailureReason.network;
      final cubit = SignUpCubit(auth: auth);
      await cubit.submit(email: '', password: 'rahasia123', confirm: 'rahasia123');
      expect(cubit.state.inputError, SignUpInputError.emptyFields);
      await cubit.submit(email: 'bukan-email', password: 'rahasia123', confirm: 'rahasia123');
      expect(cubit.state.inputError, SignUpInputError.invalidEmail);
      await cubit.submit(email: 'a@b.id', password: 'pendek', confirm: 'pendek');
      expect(cubit.state.inputError, SignUpInputError.passwordTooShort);
      await cubit.submit(email: 'a@b.id', password: 'rahasia123', confirm: 'rahasia124');
      expect(cubit.state.inputError, SignUpInputError.passwordMismatch);
      expect(cubit.state.failure, isNull);
    });
  });

  group('Supabase signUp → hasil', () {
    test('ada sesi → langsung masuk', () {
      expect(signUpOutcomeFor(hasSession: true, identityCount: 1), SignUpOutcome.signedIn);
    });

    test('tanpa sesi → perlu konfirmasi email', () {
      expect(signUpOutcomeFor(hasSession: false, identityCount: 1), SignUpOutcome.confirmEmail);
    });

    test('tanpa sesi dan tanpa identitas = email sudah terdaftar (Supabase menyamarkannya)', () {
      expect(
        () => signUpOutcomeFor(hasSession: false, identityCount: 0),
        throwsA(isA<SignUpFailure>().having((e) => e.reason, 'reason', SignUpFailureReason.emailTaken)),
      );
    });

    test('kode error dikenali', () {
      expect(reasonForSignUpError(code: 'user_already_exists'), SignUpFailureReason.emailTaken);
      expect(reasonForSignUpError(code: 'weak_password'), SignUpFailureReason.weakPassword);
      expect(reasonForSignUpError(code: 'signup_disabled'), SignUpFailureReason.signupDisabled);
      expect(reasonForSignUpError(code: 'over_email_send_rate_limit'), SignUpFailureReason.tooManyRequests);
      expect(reasonForSignUpError(message: 'User already registered'), SignUpFailureReason.emailTaken);
      expect(reasonForSignUpError(message: 'aneh'), SignUpFailureReason.unknown);
    });
  });

  group('RegisterBusinessCubit', () {
    test('nama dirapikan lalu dikirim ke server', () async {
      final outlets = InMemoryOutletRepository([]);
      final repo = InMemoryBusinessRegistrationRepository(outlets: outlets);
      final cubit = RegisterBusinessCubit(repository: repo, outlets: outlets);
      await cubit.submit(ownerName: ' Kumis ', businessName: ' Bakso Pak Kumis ', outletName: ' Cihampelas ');
      expect(cubit.state.status, RegisterBusinessStatus.success);
      expect(repo.registered.single, (ownerName: 'Kumis', businessName: 'Bakso Pak Kumis', outletName: 'Cihampelas'));
      expect(outlets.outlets.single.name, 'Cihampelas');
      expect(outlets.outlets.single.pricing.taxBps, 1000);
    });

    test('nama kosong atau terlalu panjang tidak dikirim', () async {
      final repo = InMemoryBusinessRegistrationRepository();
      final cubit = RegisterBusinessCubit(repository: repo, outlets: InMemoryOutletRepository([]));
      await cubit.submit(ownerName: 'Kumis', businessName: '   ', outletName: 'Pusat');
      expect(cubit.state.inputError, RegisterBusinessInputError.emptyFields);
      await cubit.submit(ownerName: 'Kumis', businessName: 'x' * 81, outletName: 'Pusat');
      expect(cubit.state.inputError, RegisterBusinessInputError.tooLong);
      expect(repo.registered, isEmpty);
    });

    test('sinyal putus setelah server selesai → dianggap berhasil, tidak membuat usaha kedua', () async {
      final outlets = InMemoryOutletRepository([]);
      final repo = InMemoryBusinessRegistrationRepository(
        outlets: outlets,
        failWith: BusinessRegistrationFailureReason.network,
        failAfterSaving: true,
      );
      final cubit = RegisterBusinessCubit(repository: repo, outlets: outlets);
      await cubit.submit(ownerName: 'Kumis', businessName: 'Bakso', outletName: 'Pusat');
      expect(cubit.state.status, RegisterBusinessStatus.success);
      expect(repo.registered, hasLength(1));
    });

    test('sinyal putus sebelum tersimpan → pesan koneksi', () async {
      final repo = InMemoryBusinessRegistrationRepository(failWith: BusinessRegistrationFailureReason.network);
      final cubit = RegisterBusinessCubit(repository: repo, outlets: InMemoryOutletRepository([]));
      await cubit.submit(ownerName: 'Kumis', businessName: 'Bakso', outletName: 'Pusat');
      expect(cubit.state.status, RegisterBusinessStatus.failure);
      expect(cubit.state.failure, BusinessRegistrationFailureReason.network);
    });

    test('error server dipetakan', () {
      expect(reasonForRegistrationError(code: 'P0001', message: 'not_authenticated'),
          BusinessRegistrationFailureReason.notSignedIn);
      expect(reasonForRegistrationError(code: '23514', message: 'check'), BusinessRegistrationFailureReason.invalidInput);
      expect(reasonForRegistrationError(code: 'XX000', message: 'aneh'), BusinessRegistrationFailureReason.unknown);
    });
  });

  group('Layar', () {
    testWidgets('daftar akun: password beda menampilkan pesan', (tester) async {
      useTabletView(tester);
      await tester.pumpWidget(MaterialApp(
        home: BlocProvider(
          create: (_) => SignUpCubit(auth: fakeAuth()),
          child: SignUpPage(onSignedIn: (_) {}, onBackToLogin: (_) {}),
        ),
      ));
      await fillSignUp(tester, 'baru@bakso.id', 'rahasia123', 'rahasia999');
      expect(find.text('Ulangi password belum sama.'), findsOneWidget);
    });

    testWidgets('daftar usaha: offline menampilkan pesan koneksi', (tester) async {
      useTabletView(tester);
      await tester.pumpWidget(MaterialApp(
        home: BlocProvider(
          create: (_) => RegisterBusinessCubit(
            repository: InMemoryBusinessRegistrationRepository(failWith: BusinessRegistrationFailureReason.network),
            outlets: InMemoryOutletRepository([]),
          ),
          child: RegisterBusinessPage(onRegistered: (_) {}, onSignOut: (_) {}),
        ),
      ));
      await fillBusiness(tester, 'Kumis', 'Bakso', 'Pusat');
      expect(find.text('Tidak bisa terhubung ke server. Periksa koneksi internet lalu coba lagi.'), findsOneWidget);
    });
  });

  group('Alur lengkap di aplikasi', () {
    testWidgets('daftar akun → data usaha → Cabang baru siap didaftarkan sebagai kasir', (tester) async {
      final app = await pumpApp(tester);
      await tester.tap(find.byKey(const Key('owner-sign-up')));
      await tester.pumpAndSettle();
      await fillSignUp(tester, 'baru@bakso.id', 'rahasia123', 'rahasia123');

      expect(find.text('Daftarkan usaha Anda'), findsOneWidget);
      await fillBusiness(tester, 'Kumis', 'Bakso Pak Kumis', 'Cihampelas');

      expect(app.reg.registered.single.businessName, 'Bakso Pak Kumis');
      expect(find.byKey(const Key('outlet-notice')), findsOneWidget);
      expect(find.text('Cihampelas'), findsOneWidget);

      // Langkah berikutnya alur lama: pilih Cabang → daftarkan perangkat.
      await tester.tap(find.text('Cihampelas'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('outlet-notice')), findsNothing);
    });

    testWidgets('server meminta konfirmasi email → layar cek email, lalu kembali ke login', (tester) async {
      final app = await pumpApp(tester, confirm: true);
      await tester.tap(find.byKey(const Key('owner-sign-up')));
      await tester.pumpAndSettle();
      await fillSignUp(tester, 'baru@bakso.id', 'rahasia123', 'rahasia123');

      expect(find.byKey(const Key('sign-up-confirm-email')), findsOneWidget);
      expect(find.textContaining('baru@bakso.id'), findsOneWidget);
      expect(app.reg.registered, isEmpty);

      await tester.tap(find.byKey(const Key('sign-up-to-login')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('owner-login-submit')), findsOneWidget);
    });

    testWidgets('owner sudah konfirmasi lalu masuk tanpa usaha → tombol Daftarkan usaha', (tester) async {
      final app = await pumpApp(tester);
      await tester.enterText(find.byKey(const Key('owner-email')), 'owner@warung-a.id');
      await tester.enterText(find.byKey(const Key('owner-password')), 'rahasia123');
      await tester.tap(find.byKey(const Key('owner-login-submit')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('outlet-register-business')));
      await tester.pumpAndSettle();
      await fillBusiness(tester, 'Kumis', 'Bakso Pak Kumis', 'Pusat');

      expect(app.outlets.outlets.single.name, 'Pusat');
      expect(find.text('Pusat'), findsOneWidget);
    });

    testWidgets('akun yang sudah punya Cabang tidak ditawari daftar usaha', (tester) async {
      await pumpApp(tester, outlets: [_existing]);
      await tester.enterText(find.byKey(const Key('owner-email')), 'owner@warung-a.id');
      await tester.enterText(find.byKey(const Key('owner-password')), 'rahasia123');
      await tester.tap(find.byKey(const Key('owner-login-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Warung A - Pusat'), findsOneWidget);
      expect(find.byKey(const Key('outlet-register-business')), findsNothing);
    });

    testWidgets('Keluar dari layar data usaha kembali ke login', (tester) async {
      final app = await pumpApp(tester);
      await tester.tap(find.byKey(const Key('owner-sign-up')));
      await tester.pumpAndSettle();
      await fillSignUp(tester, 'baru@bakso.id', 'rahasia123', 'rahasia123');
      await tester.tap(find.byKey(const Key('register-business-sign-out')));
      await tester.pumpAndSettle();
      expect(app.auth.signedInEmail, isNull);
      expect(find.byKey(const Key('owner-login-submit')), findsOneWidget);
    });
  });
}
