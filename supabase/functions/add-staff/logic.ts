// Logika murni add-staff (tanpa Deno/Supabase) supaya bisa dites dengan Node.
//
// Staf (kasir, dapur, manager Cabang) tidak login dengan email: mereka masuk di tablet dengan PIN
// (ADR-0005). Tapi keanggotaan butuh user Auth (memberships.user_id → auth.users), jadi function
// ini membuat user Auth khusus staf dengan email sintetis dan password acak yang tidak pernah
// dikembalikan ke siapa pun.

import { parseSetPinBody } from "../set-pin/logic.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export type StaffRole = "manager" | "cashier" | "kitchen";
const ROLES: readonly StaffRole[] = ["manager", "cashier", "kitchen"];

export interface AddStaffInput {
  membershipId: string;
  tenantId: string;
  outletId: string;
  fullName: string;
  role: StaffRole;
  pin: string | null;
}

export type AddStaffParse = { ok: true; value: AddStaffInput } | { ok: false; error: string };

export function parseAddStaffBody(body: unknown): AddStaffParse {
  if (typeof body !== "object" || body === null) return { ok: false, error: "invalid_body" };
  const b = body as Record<string, unknown>;
  for (const key of ["membership_id", "tenant_id", "outlet_id"]) {
    if (typeof b[key] !== "string" || !UUID.test(b[key] as string)) {
      return { ok: false, error: `invalid_${key}` };
    }
  }
  const fullName = typeof b.full_name === "string" ? b.full_name.trim().replace(/\s+/g, " ") : "";
  if (fullName.length === 0 || fullName.length > 60) return { ok: false, error: "invalid_name" };
  if (typeof b.role !== "string" || !ROLES.includes(b.role as StaffRole)) {
    return { ok: false, error: "invalid_role" };
  }
  let pin: string | null = null;
  if (b.pin !== undefined && b.pin !== null) {
    // Aturan PIN sama persis dengan set-pin.
    const p = parseSetPinBody({ membership_id: b.membership_id, pin: b.pin });
    if (!p.ok) return { ok: false, error: p.error };
    pin = p.value.pin;
  }
  return {
    ok: true,
    value: {
      membershipId: (b.membership_id as string).toLowerCase(),
      tenantId: (b.tenant_id as string).toLowerCase(),
      outletId: (b.outlet_id as string).toLowerCase(),
      fullName,
      role: b.role as StaffRole,
      pin,
    },
  };
}

/** Email sintetis akun staf. Domain .invalid tidak pernah bisa menerima surel. */
export function staffEmail(membershipId: string): string {
  return `staff-${membershipId.toLowerCase()}@staff.invalid`;
}

export interface CallerMembership {
  tenant_id: string;
  outlet_id: string | null;
  role: string;
  is_active: boolean;
}

/**
 * Pemeriksaan awal sebelum membuat user Auth, supaya orang yang tidak berhak tidak bisa membuat
 * akun sama sekali. Penjaga sesungguhnya tetap RLS saat INSERT memberships (memakai JWT pemanggil):
 * owner → semua peran; manager Cabang itu (atau manager tingkat tenant) → kasir & dapur saja.
 */
export function callerMayAdd(mine: CallerMembership[], input: Pick<AddStaffInput, "tenantId" | "outletId" | "role">): boolean {
  return mine.some((m) => {
    if (!m.is_active || m.tenant_id.toLowerCase() !== input.tenantId) return false;
    if (m.role === "owner" && m.outlet_id === null) return true;
    const managesOutlet = m.outlet_id === null || m.outlet_id.toLowerCase() === input.outletId;
    return m.role === "manager" && managesOutlet && input.role !== "manager";
  });
}

/** Galat database (RLS, trigger kuota) → kode yang dikenali aplikasi. */
export function mapDbError(code: string | undefined, message: string | undefined): string {
  const m = message ?? "";
  if (m.startsWith("quota_exceeded:")) return m.split(/\s/)[0];
  if (m.startsWith("subscription_inactive:")) return m.split(/\s/)[0];
  if (code === "42501") return "forbidden";
  return "add_staff_failed";
}

export function statusFor(error: string): number {
  if (error === "unauthorized") return 401;
  if (error === "forbidden") return 403;
  if (error.startsWith("invalid_") || error === "weak_pin") return 400;
  if (error.startsWith("quota_exceeded") || error.startsWith("subscription_inactive")) return 409;
  return 500;
}
