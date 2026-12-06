// Edge Function register-device (ADR-0006).
//
// Dipanggil aplikasi dengan JWT owner/manager. Alur:
//  1. Verifikasi pemanggil (JWT diverifikasi di sini lewat auth.getUser, bukan oleh gateway,
//     karena project memakai kunci penandatangan JWT baru → function di-deploy dengan --no-verify-jwt).
//  2. Masukkan baris `devices` MEMAKAI JWT PEMANGGIL: RLS (hanya owner/manager Cabang itu)
//     dan trigger kuota perangkat tetap yang menjaga. Function ini tidak menambah izin.
//  3. Buat akun Auth perangkat (kunci rahasia hanya ada di environment function ini).
//  4. Isi devices.auth_user_id, kembalikan email + password SATU KALI.
//
// Idempoten: bila baris devices dengan id yang sama sudah ada (percobaan sebelumnya putus di
// tengah jalan) dan pemanggil berhak mengelolanya, password akun perangkat diganti baru dan
// dikembalikan. Perangkat yang sudah dicabut tidak bisa didaftarkan ulang.

import { createClient } from "npm:@supabase/supabase-js@2";
import {
  deviceEmail,
  mapDbError,
  parseRegisterDeviceBody,
  randomPassword,
  statusFor,
} from "./logic.ts";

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

function namedKey(envName: string, name = "default"): string | undefined {
  const raw = Deno.env.get(envName);
  if (!raw) return undefined;
  try {
    const value = (JSON.parse(raw) as Record<string, string>)[name];
    return typeof value === "string" && value.length > 0 ? value : undefined;
  } catch {
    return undefined;
  }
}

function fail(error: string): Response {
  return reply({ error }, statusFor(error));
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail("invalid_method");

  const url = Deno.env.get("SUPABASE_URL")!;
  // Kunci baru (sb_publishable_/sb_secret_) disuntikkan sebagai JSON {"default": ...};
  // kunci lama (anon/service_role) dipakai hanya bila yang baru tidak ada.
  const anonKey = namedKey("SUPABASE_PUBLISHABLE_KEYS") ?? Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = namedKey("SUPABASE_SECRET_KEYS") ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) return fail("server_misconfigured");

  const authHeader = req.headers.get("Authorization") ?? "";
  const token = authHeader.replace(/^Bearer\s+/i, "");
  if (!token) return fail("unauthorized");

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return fail("invalid_body");
  }
  const parsed = parseRegisterDeviceBody(body);
  if (!parsed.ok) return fail(parsed.error);
  const input = parsed.value;

  // Klien atas nama pemanggil: semua aturan RLS + kuota berlaku.
  const asCaller = createClient(url, anonKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userError } = await asCaller.auth.getUser(token);
  if (userError || !userData.user) return fail("unauthorized");
  const caller = userData.user;
  // Akun perangkat tidak boleh mendaftarkan perangkat lain.
  if (caller.app_metadata?.kind === "device") return fail("forbidden");

  // Klien admin: hanya untuk membuat/mengubah akun Auth perangkat dan mengisi auth_user_id.
  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // 1) Daftarkan perangkat atas nama pemanggil.
  let created = false;
  const { error: insertError } = await asCaller.from("devices").insert({
    id: input.deviceId,
    tenant_id: input.tenantId,
    outlet_id: input.outletId,
    name: input.name,
    mode: input.mode,
    code: input.code,
    registered_by: caller.id,
  });
  if (insertError) {
    if (insertError.code !== "23505") {
      return fail(mapDbError(insertError.code, insertError.message));
    }
    // 2) Sudah ada: pastikan itu perangkat yang sama dan pemanggil berhak mengelolanya.
    const { data: existing } = await asCaller
      .from("devices")
      .select("id, tenant_id, outlet_id, is_active, auth_user_id")
      .eq("id", input.deviceId)
      .maybeSingle();
    if (!existing || existing.tenant_id !== input.tenantId || existing.outlet_id !== input.outletId) {
      return fail("forbidden");
    }
    if (!existing.is_active) return fail("device_revoked");
    // Hak kelola dibuktikan lewat RLS update (hanya owner/manager Cabang itu yang lolos).
    const { data: touched } = await asCaller
      .from("devices")
      .update({ name: input.name })
      .eq("id", input.deviceId)
      .select("id");
    if (!touched || touched.length !== 1) return fail("forbidden");
  } else {
    created = true;
  }

  // 3) Akun Auth perangkat: buat baru, atau ganti password bila sudah ada.
  const password = randomPassword();
  const email = deviceEmail(input.deviceId);
  const { data: row } = await admin
    .from("devices")
    .select("auth_user_id")
    .eq("id", input.deviceId)
    .single();

  let authUserId: string | null = row?.auth_user_id ?? null;
  if (authUserId) {
    const { error } = await admin.auth.admin.updateUserById(authUserId, { password });
    if (error) return fail("register_failed");
  } else {
    const { data, error } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      app_metadata: {
        kind: "device",
        device_id: input.deviceId,
        tenant_id: input.tenantId,
        outlet_id: input.outletId,
      },
    });
    if (error || !data.user) {
      if (created) await admin.from("devices").delete().eq("id", input.deviceId);
      return fail("register_failed");
    }
    authUserId = data.user.id;
    const { error: linkError } = await admin
      .from("devices")
      .update({ auth_user_id: authUserId })
      .eq("id", input.deviceId);
    if (linkError) {
      await admin.auth.admin.deleteUser(authUserId);
      if (created) await admin.from("devices").delete().eq("id", input.deviceId);
      return fail("register_failed");
    }
  }

  // 4) Kredensial dikembalikan satu kali; tidak disimpan di server.
  return reply({ device_id: input.deviceId, email, password });
});
