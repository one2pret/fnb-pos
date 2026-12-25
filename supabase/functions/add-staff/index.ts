// Edge Function add-staff: owner/manager menambah staf (kasir, dapur, manager) ke satu Cabang.
//
// Alur:
//  1. Verifikasi pemanggil lewat auth.getUser (function di-deploy dengan --no-verify-jwt, sama
//     seperti register-device). Akun perangkat ditolak.
//  2. Idempoten: bila keanggotaan dengan id ini sudah ada (percobaan sebelumnya berhasil tapi
//     jawabannya tidak sampai), langsung kembalikan sukses.
//  3. Pemeriksaan awal hak (callerMayAdd) supaya orang tak berhak tidak bisa membuat user Auth.
//  4. Buat user Auth staf (email sintetis, password acak yang langsung dibuang) + profil nama,
//     memakai kunci rahasia yang hanya ada di environment function ini (CLAUDE.md aturan 6).
//  5. INSERT memberships MEMAKAI JWT PEMANGGIL: RLS (owner → semua; manager → kasir & dapur di
//     Cabangnya) dan trigger kuota user tetap yang menjaga. Gagal → user Auth dihapus lagi.
//
// PIN (opsional) langsung di-hash Argon2id di sini; PIN polos tidak pernah disimpan (ADR-0005).

import { createClient } from "npm:@supabase/supabase-js@2";
import { argon2id } from "npm:hash-wasm@4";
import { hashPin } from "../set-pin/logic.ts";
import { randomPassword } from "../register-device/logic.ts";
import { callerMayAdd, mapDbError, parseAddStaffBody, staffEmail, statusFor } from "./logic.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, apikey, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}
const fail = (error: string) => reply({ error }, statusFor(error));

function namedKey(envName: string, name = "default"): string | undefined {
  const raw = Deno.env.get(envName);
  if (!raw) return undefined;
  try {
    const v = (JSON.parse(raw) as Record<string, string>)[name];
    return typeof v === "string" && v.length > 0 ? v : undefined;
  } catch {
    return undefined;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail("invalid_method");

  const url = Deno.env.get("SUPABASE_URL");
  const publishable = namedKey("SUPABASE_PUBLISHABLE_KEYS") ?? Deno.env.get("SUPABASE_ANON_KEY");
  const secret = namedKey("SUPABASE_SECRET_KEYS") ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !publishable || !secret) return fail("server_misconfigured");

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return fail("unauthorized");

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return fail("invalid_body");
  }
  const parsed = parseAddStaffBody(body);
  if (!parsed.ok) return fail(parsed.error);
  const input = parsed.value;

  const asCaller = createClient(url, publishable, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userError } = await asCaller.auth.getUser(token);
  if (userError || !userData.user) return fail("unauthorized");
  const caller = userData.user;
  if (caller.app_metadata?.kind === "device") return fail("forbidden");

  // 2) Sudah pernah berhasil?
  const { data: existing } = await asCaller
    .from("memberships")
    .select("id, tenant_id, outlet_id, user_id")
    .eq("id", input.membershipId)
    .maybeSingle();
  if (existing) {
    if (existing.tenant_id !== input.tenantId || existing.outlet_id !== input.outletId) return fail("forbidden");
    return reply({ membership_id: existing.id, user_id: existing.user_id });
  }

  // 3) Pemeriksaan awal hak.
  const { data: mine, error: mineError } = await asCaller
    .from("memberships")
    .select("tenant_id, outlet_id, role, is_active")
    .eq("user_id", caller.id);
  if (mineError) return fail("add_staff_failed");
  if (!callerMayAdd(mine ?? [], input)) return fail("forbidden");

  const pinHash = input.pin === null ? null : await hashPin(input.pin, argon2id);

  // 4) Akun Auth + profil staf.
  const admin = createClient(url, secret, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email: staffEmail(input.membershipId),
    password: randomPassword(),
    email_confirm: true,
    app_metadata: { kind: "staff", tenant_id: input.tenantId, membership_id: input.membershipId },
  });
  if (createError || !created.user) return fail("add_staff_failed");
  const userId = created.user.id;
  const rollback = async () => {
    // Profil ikut terhapus (on delete cascade).
    await admin.auth.admin.deleteUser(userId);
  };

  const { error: profileError } = await admin
    .from("profiles")
    .upsert({ user_id: userId, full_name: input.fullName });
  if (profileError) {
    await rollback();
    return fail("add_staff_failed");
  }

  // 5) Keanggotaan atas nama pemanggil.
  const { error: insertError } = await asCaller.from("memberships").insert({
    id: input.membershipId,
    tenant_id: input.tenantId,
    outlet_id: input.outletId,
    user_id: userId,
    role: input.role,
    pin_hash: pinHash,
  });
  if (insertError) {
    await rollback();
    return fail(mapDbError(insertError.code, insertError.message));
  }

  return reply({ membership_id: input.membershipId, user_id: userId });
});
