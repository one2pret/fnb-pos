import 'package:fnb_core/fnb_core.dart';

import '../../app/uuid.dart';
import '../outlets/outlet_repository.dart';

/// Kenapa pendaftaran usaha gagal. Teks untuk pengguna dipilih di layar.
enum BusinessRegistrationFailureReason {
  /// Sesi owner tidak ada / kedaluwarsa.
  notSignedIn,

  /// Server menolak isian (mis. nama kosong).
  invalidInput,

  /// Server tidak bisa dihubungi.
  network,

  unknown,
}

class BusinessRegistrationFailure implements Exception {
  const BusinessRegistrationFailure(this.reason);
  final BusinessRegistrationFailureReason reason;

  @override
  String toString() => 'BusinessRegistrationFailure($reason)';
}

/// Mendaftarkan usaha baru untuk owner yang sedang login: Tenant, Langganan trial,
/// Cabang pertama, dan Keanggotaan owner dalam satu panggilan server (RPC `create_tenant`).
abstract interface class BusinessRegistrationRepository {
  /// Mengembalikan id Tenant baru. Melempar [BusinessRegistrationFailure] bila gagal.
  Future<String> registerBusiness({
    required String ownerName,
    required String businessName,
    required String outletName,
  });
}

/// Untuk tes dan mode demo. Bila [outlets] diisi, Cabang pertama ikut muncul di daftar Cabang,
/// seperti di server.
class InMemoryBusinessRegistrationRepository implements BusinessRegistrationRepository {
  InMemoryBusinessRegistrationRepository({this.outlets, this.failWith, this.failAfterSaving = false});

  final InMemoryOutletRepository? outlets;

  /// Bila diisi, setiap pendaftaran gagal dengan alasan ini.
  BusinessRegistrationFailureReason? failWith;

  /// Bila true, data tersimpan tetapi jawaban gagal (meniru sinyal putus setelah server selesai).
  bool failAfterSaving;

  final registered = <({String ownerName, String businessName, String outletName})>[];

  @override
  Future<String> registerBusiness({
    required String ownerName,
    required String businessName,
    required String outletName,
  }) async {
    final forced = failWith;
    if (forced != null && !failAfterSaving) throw BusinessRegistrationFailure(forced);
    final tenantId = newUuidV4();
    registered.add((ownerName: ownerName, businessName: businessName, outletName: outletName));
    final repo = outlets;
    if (repo != null) {
      repo.outlets = [
        ...repo.outlets,
        // Nilai bawaan kolom tabel `outlets`: PB1 10%, tanpa service, tanpa pembulatan.
        Outlet(id: newUuidV4(), tenantId: tenantId, name: outletName, pricing: const OutletPricing(taxBps: 1000)),
      ];
    }
    if (forced != null) throw BusinessRegistrationFailure(forced);
    return tenantId;
  }
}
