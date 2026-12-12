import { test } from "node:test";
import assert from "node:assert/strict";
import { argon2id } from "hash-wasm";
import { hashPin, parseSetPinBody, statusFor } from "./logic.ts";

// Vektor kontrak lintas bahasa: string ini juga diverifikasi oleh apps/pos
// (test/features/pin_login/pin_hash_test.dart). Dicek silang dengan argon2-cffi (Python).
const VECTOR =
  "argon2id$m=19456,t=2,p=1$AQIDBAUGBwgJCgsMDQ4PEA==$nktjF+E2PWwprhl6qG9dnTeIj0c3WSWS/aEyH3DBrgM=";

test("hash PIN 1234 dengan salt tetap = vektor kontrak (sama dengan verifikasi di tablet)", async () => {
  const salt = Uint8Array.from([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]);
  assert.equal(await hashPin("1234", argon2id as never, salt), VECTOR);
});

test("salt acak: dua hash PIN yang sama berbeda", async () => {
  const a = await hashPin("4821", argon2id as never);
  const b = await hashPin("4821", argon2id as never);
  assert.notEqual(a, b);
  assert.match(a, /^argon2id\$m=19456,t=2,p=1\$[A-Za-z0-9+/=]+\$[A-Za-z0-9+/=]+$/);
});

test("validasi body", () => {
  const id = "11111111-1111-4111-8111-111111111111";
  assert.equal(parseSetPinBody({ membership_id: id, pin: "4821" }).ok, true);
  assert.deepEqual(parseSetPinBody({ membership_id: id, pin: "482193" }), { ok: false, error: "invalid_pin" });
  assert.deepEqual(parseSetPinBody({ membership_id: id, pin: "123" }), { ok: false, error: "invalid_pin" });
  assert.deepEqual(parseSetPinBody({ membership_id: id, pin: "12a4" }), { ok: false, error: "invalid_pin" });
  assert.deepEqual(parseSetPinBody({ membership_id: id, pin: "1111" }), { ok: false, error: "weak_pin" });
  assert.deepEqual(parseSetPinBody({ membership_id: "x", pin: "4821" }), { ok: false, error: "invalid_membership_id" });
  assert.deepEqual(parseSetPinBody(null), { ok: false, error: "invalid_body" });
});

test("status HTTP", () => {
  assert.equal(statusFor("unauthorized"), 401);
  assert.equal(statusFor("forbidden"), 403);
  assert.equal(statusFor("weak_pin"), 400);
  assert.equal(statusFor("set_pin_failed"), 500);
});
