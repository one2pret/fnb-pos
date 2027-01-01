#!/usr/bin/env bash
# Membangun APK debug apps/pos di laptop sendiri (Mac/Linux), sama dengan workflow .github/workflows/apk.yml,
# tanpa memakai menit GitHub Actions.
#
# Sekali saja:
#   1. Pasang Flutter dan Android Studio (Android SDK), lalu pastikan `flutter doctor` hijau untuk Android.
#   2. cp tool/env.apk.example .env.apk  lalu isi nilainya (berkas .env.apk tidak ikut ter-commit).
#
# Setiap kali:
#   bash tool/build_apk_local.sh            # hasil: build-local/fnb-pos-debug.apk
#   bash tool/build_apk_local.sh --install  # sekalian pasang ke HP yang tersambung USB (USB debugging aktif)
#
# APK ditandatangani dengan kunci debug bersama di tool/android/debug.keystore (sama dengan CI), jadi bisa
# dipasang menimpa APK dari GitHub tanpa menghapus data. Kunci debug di ~/.android milikmu tidak diubah.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
POS="$ROOT/apps/pos"
OUT="$ROOT/build-local"
INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=1 ;;
    -h|--help) sed -n '2,15p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "Pilihan tidak dikenal: $arg" >&2; exit 2 ;;
  esac
done

fail() { echo "GAGAL: $*" >&2; exit 1; }

command -v flutter >/dev/null || fail "flutter tidak ditemukan. Pasang Flutter dulu (lihat flutter.dev)."

# Alamat server staging. Nilai di .env.apk menimpa variabel lingkungan yang sama.
if [ -f "$ROOT/.env.apk" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$ROOT/.env.apk"
  set +a
fi
: "${SUPABASE_URL:=}" "${SUPABASE_PUBLISHABLE_KEY:=}" "${POWERSYNC_URL:=}"
if [ -z "$SUPABASE_URL" ] || [ -z "$SUPABASE_PUBLISHABLE_KEY" ]; then
  echo "Peringatan: SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY kosong → APK jalan dalam mode demo (data contoh)." >&2
  echo "           Isi .env.apk (contoh: tool/env.apk.example) untuk terhubung ke staging." >&2
fi
case "$SUPABASE_PUBLISHABLE_KEY" in
  sb_secret_*) fail "SUPABASE_PUBLISHABLE_KEY berisi secret key. Pakai publishable key (sb_publishable_...)." ;;
esac

cd "$POS"

# Folder android tidak di-commit; dibuat seperti di CI.
if [ ! -d android ]; then
  echo "Membuat folder android (sekali)..."
  flutter create . --org id.fnbpos --project-name fnb_pos --platforms android
fi

# Nama aplikasi dan matikan backup otomatis (backup Android memulihkan data terenkripsi tanpa kuncinya).
MANIFEST=android/app/src/main/AndroidManifest.xml
if ! grep -q 'android:allowBackup="false"' "$MANIFEST"; then
  perl -0pi -e 's|android:label="[^"]*"|android:label="POS FnB" android:allowBackup="false"|' "$MANIFEST"
  grep -q 'android:allowBackup="false"' "$MANIFEST" || fail "Tidak bisa mengubah $MANIFEST."
fi

# Kunci debug bersama tanpa menyentuh ~/.android: Android Gradle Plugin mencari debug.keystore di ANDROID_USER_HOME.
ANDROID_HOME_LOCAL="$OUT/android-user-home"
mkdir -p "$ANDROID_HOME_LOCAL"
cp "$ROOT/tool/android/debug.keystore" "$ANDROID_HOME_LOCAL/debug.keystore"
export ANDROID_USER_HOME="$ANDROID_HOME_LOCAL"

# versionCode: 1000 + hari sejak 1 Jan 2026. Naik tiap hari, jadi APK baru selalu bisa menimpa yang lama.
# Catatan: nomor ini lebih besar dari nomor build GitHub, jadi APK dari GitHub baru bisa dipasang lagi setelah uninstall.
BUILD_NUMBER="${BUILD_NUMBER:-$(( 1000 + ( $(date -u +%s) - 1767225600 ) / 86400 ))}"

flutter pub get
flutter build apk --debug \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY" \
  --dart-define=POWERSYNC_URL="$POWERSYNC_URL" \
  --build-number="$BUILD_NUMBER"

mkdir -p "$OUT"
APK="$OUT/fnb-pos-debug.apk"
cp build/app/outputs/flutter-apk/app-debug.apk "$APK"

# Pastikan APK memakai kunci bersama (bila apksigner dan keytool ada).
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
APKSIGNER="$(ls "$SDK"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1 || true)"
if [ -n "$APKSIGNER" ] && command -v keytool >/dev/null; then
  want="$(keytool -list -v -keystore "$ROOT/tool/android/debug.keystore" -storepass android 2>/dev/null \
    | awk -F': ' '/SHA256:/{print $2; exit}' | tr -d ':' | tr '[:upper:]' '[:lower:]')"
  got="$("$APKSIGNER" verify --print-certs "$APK" | awk -F': ' '/SHA-256 digest/{print $2; exit}')"
  if [ -n "$want" ] && [ "$want" != "$got" ]; then
    echo "Peringatan: APK tidak ditandatangani kunci bersama (dapat $got)." >&2
    echo "           APK ini tidak bisa menimpa APK dari GitHub; uninstall dulu bila perlu." >&2
  fi
fi

echo
echo "APK siap: $APK (versionCode $BUILD_NUMBER)"

if [ "$INSTALL" = 1 ]; then
  ADB="$(command -v adb || echo "$SDK/platform-tools/adb")"
  [ -x "$ADB" ] || fail "adb tidak ditemukan. Pasang APK manual dari $APK."
  # adb memakai kunci USB debugging di ~/.android, bukan folder sementara di atas.
  env -u ANDROID_USER_HOME "$ADB" install -r "$APK"
fi
