import { test } from "node:test";
import assert from "node:assert/strict";
import { callerMayAdd, mapDbError, parseAddStaffBody, staffEmail, statusFor } from "./logic.ts";

const M = "11111111-1111-4111-8111-111111111111";
const T = "22222222-2222-4222-8222-222222222222";
const O = "33333333-3333-4333-8333-333333333333";
const O2 = "44444444-4444-4444-8444-444444444444";
const body = (extra: Record<string, unknown> = {}) => ({
  membership_id: M, tenant_id: T, outlet_id: O, full_name: "  Rina   Wati ", role: "cashier", ...extra,
});

test("body valid: nama dirapikan, PIN boleh kosong", () => {
  assert.deepEqual(parseAddStaffBody(body()), {
    ok: true,
    value: { membershipId: M, tenantId: T, outletId: O, fullName: "Rina Wati", role: "cashier", pin: null },
  });
  const withPin = parseAddStaffBody(body({ pin: "4821", role: "kitchen" }));
  assert.equal(withPin.ok && withPin.value.pin, "4821");
});

test("body tidak valid", () => {
  assert.deepEqual(parseAddStaffBody(null), { ok: false, error: "invalid_body" });
  assert.deepEqual(parseAddStaffBody(body({ membership_id: "x" })), { ok: false, error: "invalid_membership_id" });
  assert.deepEqual(parseAddStaffBody(body({ outlet_id: null })), { ok: false, error: "invalid_outlet_id" });
  assert.deepEqual(parseAddStaffBody(body({ full_name: "   " })), { ok: false, error: "invalid_name" });
  assert.deepEqual(parseAddStaffBody(body({ full_name: "a".repeat(61) })), { ok: false, error: "invalid_name" });
  assert.deepEqual(parseAddStaffBody(body({ role: "owner" })), { ok: false, error: "invalid_role" });
  assert.deepEqual(parseAddStaffBody(body({ pin: "12" })), { ok: false, error: "invalid_pin" });
  assert.deepEqual(parseAddStaffBody(body({ pin: "0000" })), { ok: false, error: "weak_pin" });
});

test("email sintetis staf tidak bisa menerima surel", () => {
  assert.equal(staffEmail(M.toUpperCase()), `staff-${M}@staff.invalid`);
});

test("siapa boleh menambah staf (pemeriksaan awal)", () => {
  const owner = [{ tenant_id: T, outlet_id: null, role: "owner", is_active: true }];
  const manager = [{ tenant_id: T, outlet_id: O, role: "manager", is_active: true }];
  const kasir = [{ tenant_id: T, outlet_id: O, role: "cashier", is_active: true }];
  const input = { tenantId: T, outletId: O, role: "cashier" as const };
  assert.equal(callerMayAdd(owner, { ...input, role: "manager" }), true);
  assert.equal(callerMayAdd(manager, input), true);
  assert.equal(callerMayAdd(manager, { ...input, role: "kitchen" }), true);
  assert.equal(callerMayAdd(manager, { ...input, role: "manager" }), false, "manager tidak mengangkat manager");
  assert.equal(callerMayAdd(manager, { ...input, outletId: O2 }), false, "manager Cabang lain");
  assert.equal(callerMayAdd(kasir, input), false);
  assert.equal(callerMayAdd([{ ...owner[0], is_active: false }], input), false);
  assert.equal(callerMayAdd(owner, { ...input, tenantId: O2 }), false, "tenant lain");
});

test("galat database → kode aplikasi", () => {
  assert.equal(mapDbError("P0001", "quota_exceeded:users"), "quota_exceeded:users");
  assert.equal(mapDbError("P0001", "subscription_inactive:suspended"), "subscription_inactive:suspended");
  assert.equal(mapDbError("42501", "new row violates row-level security policy"), "forbidden");
  assert.equal(mapDbError("23505", "duplicate"), "add_staff_failed");
});

test("status HTTP", () => {
  assert.equal(statusFor("unauthorized"), 401);
  assert.equal(statusFor("forbidden"), 403);
  assert.equal(statusFor("invalid_name"), 400);
  assert.equal(statusFor("weak_pin"), 400);
  assert.equal(statusFor("quota_exceeded:users"), 409);
  assert.equal(statusFor("add_staff_failed"), 500);
});
