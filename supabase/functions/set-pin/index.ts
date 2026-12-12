// Edge Function set-pin (ADR-0005): owner/manager mengatur PIN staf.
//
// PIN polos hanya hidup di memori function ini; yang disimpan hanya hash Argon2id.
// Penulisan memakai JWT PEMANGGIL, jadi RLS yang memutuskan siapa boleh mengatur PIN siapa:
// owner → semua staf tenant; manager → kasir & dapur di Cabangnya. Tidak memakai kunci rahasia.

import { createClient } from "npm:@supabase/supabase-js@2";
import { argon2id } from "npm:hash-wasm@4";
import { hashPin, parseSetPinBody, statusFor } from "./logic.ts";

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
  if (!url || !publishable) return fail("server_misconfigured");

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return fail("unauthorized");

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return fail("invalid_body");
  }
  const parsed = parseSetPinBody(body);
  if (!parsed.ok) return fail(parsed.error);

  const asCaller = createClient(url, publishable, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userError } = await asCaller.auth.getUser(token);
  if (userError || !userData.user) return fail("unauthorized");
  // Akun perangkat (tablet) tidak boleh mengatur PIN siapa pun.
  if (userData.user.app_metadata?.kind === "device") return fail("forbidden");

  const pinHash = await hashPin(parsed.value.pin, argon2id);
  const { data, error } = await asCaller
    .from("memberships")
    .update({ pin_hash: pinHash })
    .eq("id", parsed.value.membershipId)
    .select("id");
  if (error) return fail(error.code === "42501" ? "forbidden" : "set_pin_failed");
  // 0 baris = keanggotaan tidak ada, atau RLS menolak (bukan pengelola staf ini).
  if (!data || data.length !== 1) return fail("forbidden");

  return reply({ ok: true });
});
