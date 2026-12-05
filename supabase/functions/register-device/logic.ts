// Logika murni register-device (tanpa Deno/Supabase) supaya bisa dites dengan Node.
// ADR-0006: akun Auth khusus perangkat, dibuat server saat owner/manager mendaftarkan perangkat.

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const CODE = /^[A-Z0-9]{1,4}$/;

export type DeviceMode = "pos" | "kds";

export interface RegisterDeviceInput {
  deviceId: string;
  tenantId: string;
  outletId: string;
  name: string;
  mode: DeviceMode;
  code: string | null;
}

export type ParseResult =
  | { ok: true; value: RegisterDeviceInput }
  | { ok: false; error: string };

export function parseRegisterDeviceBody(body: unknown): ParseResult {
  if (typeof body !== "object" || body === null) return { ok: false, error: "invalid_body" };
  const b = body as Record<string, unknown>;
  for (const key of ["device_id", "tenant_id", "outlet_id"]) {
    if (typeof b[key] !== "string" || !UUID.test(b[key] as string)) {
      return { ok: false, error: `invalid_${key}` };
    }
  }
  const name = typeof b.name === "string" ? b.name.trim() : "";
  if (name.length === 0 || name.length > 60) return { ok: false, error: "invalid_name" };
  if (b.mode !== "pos" && b.mode !== "kds") return { ok: false, error: "invalid_mode" };
  let code: string | null = null;
  if (b.code !== undefined && b.code !== null) {
    if (typeof b.code !== "string" || !CODE.test(b.code)) return { ok: false, error: "invalid_code" };
    code = b.code;
  }
  return {
    ok: true,
    value: {
      deviceId: (b.device_id as string).toLowerCase(),
      tenantId: (b.tenant_id as string).toLowerCase(),
      outletId: (b.outlet_id as string).toLowerCase(),
      name,
      mode: b.mode,
      code,
    },
  };
}

/** Email sintetis akun perangkat. Domain .invalid tidak pernah bisa menerima surel. */
export function deviceEmail(deviceId: string): string {
  return `device-${deviceId.toLowerCase()}@devices.invalid`;
}

/** Password acak 32 byte (256 bit) dalam base64url. Tidak pernah disimpan server. */
export function randomPassword(bytes = 32): string {
  const buf = new Uint8Array(bytes);
  crypto.getRandomValues(buf);
  let bin = "";
  for (const b of buf) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/** Pesan galat database (dari trigger kuota) → kode yang dikenali aplikasi. */
export function mapDbError(code: string | undefined, message: string | undefined): string {
  const m = message ?? "";
  if (m.startsWith("quota_exceeded:")) return m.split(/\s/)[0];
  if (m.startsWith("subscription_inactive:")) return m.split(/\s/)[0];
  if (code === "42501") return "forbidden";
  return "register_failed";
}

export function statusFor(error: string): number {
  if (error === "unauthorized") return 401;
  if (error === "forbidden") return 403;
  if (error.startsWith("invalid_")) return 400;
  if (error.startsWith("quota_exceeded") || error.startsWith("subscription_inactive")) return 409;
  if (error === "device_revoked") return 409;
  return 500;
}
