import { test } from "node:test";
import assert from "node:assert/strict";
import { deviceEmail, mapDbError, parseRegisterDeviceBody, randomPassword, statusFor } from "./logic.ts";

const base = {
  device_id: "11111111-1111-4111-8111-111111111111",
  tenant_id: "22222222-2222-4222-8222-222222222222",
  outlet_id: "33333333-3333-4333-8333-333333333333",
  name: " Tablet Kasir 1 ",
  mode: "pos",
};

test("body valid diterima dan dirapikan", () => {
  const r = parseRegisterDeviceBody(base);
  assert.equal(r.ok, true);
  if (r.ok) {
    assert.equal(r.value.name, "Tablet Kasir 1");
    assert.equal(r.value.code, null);
  }
});

test("body tidak valid ditolak dengan kode jelas", () => {
  assert.deepEqual(parseRegisterDeviceBody(null), { ok: false, error: "invalid_body" });
  assert.deepEqual(parseRegisterDeviceBody({ ...base, device_id: "bukan-uuid" }), { ok: false, error: "invalid_device_id" });
  assert.deepEqual(parseRegisterDeviceBody({ ...base, name: "   " }), { ok: false, error: "invalid_name" });
  assert.deepEqual(parseRegisterDeviceBody({ ...base, mode: "admin" }), { ok: false, error: "invalid_mode" });
  assert.deepEqual(parseRegisterDeviceBody({ ...base, code: "abc" }), { ok: false, error: "invalid_code" });
});

test("email perangkat sintetis dan huruf kecil", () => {
  assert.equal(deviceEmail("AAAAAAAA-1111-4111-8111-111111111111"), "device-aaaaaaaa-1111-4111-8111-111111111111@devices.invalid");
});

test("password acak panjang cukup dan tidak berulang", () => {
  const a = randomPassword();
  const b = randomPassword();
  assert.ok(a.length >= 43);
  assert.notEqual(a, b);
  assert.match(a, /^[A-Za-z0-9_-]+$/);
});

test("galat kuota dari database dipetakan ke kode aplikasi", () => {
  assert.equal(mapDbError("P0001", "quota_exceeded:devices"), "quota_exceeded:devices");
  assert.equal(mapDbError("P0001", "subscription_inactive:suspended"), "subscription_inactive:suspended");
  assert.equal(mapDbError("42501", "new row violates row-level security policy"), "forbidden");
  assert.equal(mapDbError(undefined, "apa saja"), "register_failed");
});

test("status HTTP sesuai jenis galat", () => {
  assert.equal(statusFor("unauthorized"), 401);
  assert.equal(statusFor("forbidden"), 403);
  assert.equal(statusFor("invalid_name"), 400);
  assert.equal(statusFor("quota_exceeded:devices"), 409);
  assert.equal(statusFor("register_failed"), 500);
});
