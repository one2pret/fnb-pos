// Logika murni set-pin (ADR-0005). Fungsi hash Argon2id disuntikkan supaya modul ini
// bisa dites dengan Node tanpa Deno, dan memakai implementasi yang sama di keduanya (hash-wasm).

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// Layar PIN di tablet memakai tepat 4 digit (PinLoginCubit.pinLength).
const PIN = /^\d{4}$/;

/** Parameter OWASP untuk Argon2id; harus sama dengan PinHashParams di apps/pos (pin_hash.dart). */
export const PIN_HASH_PARAMS = { memory: 19456, iterations: 2, parallelism: 1, hashLength: 32 } as const;

export type Argon2id = (args: {
  password: string;
  salt: Uint8Array;
  parallelism: number;
  iterations: number;
  memorySize: number;
  hashLength: number;
  outputType: "binary";
}) => Promise<Uint8Array>;

export type SetPinParse =
  | { ok: true; value: { membershipId: string; pin: string } }
  | { ok: false; error: string };

export function parseSetPinBody(body: unknown): SetPinParse {
  if (typeof body !== "object" || body === null) return { ok: false, error: "invalid_body" };
  const b = body as Record<string, unknown>;
  if (typeof b.membership_id !== "string" || !UUID.test(b.membership_id)) {
    return { ok: false, error: "invalid_membership_id" };
  }
  if (typeof b.pin !== "string" || !PIN.test(b.pin)) return { ok: false, error: "invalid_pin" };
  if (/^(\d)\1+$/.test(b.pin)) return { ok: false, error: "weak_pin" };
  return { ok: true, value: { membershipId: b.membership_id.toLowerCase(), pin: b.pin } };
}

function b64(bytes: Uint8Array): string {
  let bin = "";
  for (const x of bytes) bin += String.fromCharCode(x);
  return btoa(bin);
}

/** Format ADR-0005: `argon2id$m=..,t=..,p=..$<salt base64>$<hash base64>` (base64 standar, ber-padding). */
export async function hashPin(pin: string, argon2id: Argon2id, salt?: Uint8Array): Promise<string> {
  const s = salt ?? crypto.getRandomValues(new Uint8Array(16));
  const p = PIN_HASH_PARAMS;
  const hash = await argon2id({
    password: pin,
    salt: s,
    parallelism: p.parallelism,
    iterations: p.iterations,
    memorySize: p.memory,
    hashLength: p.hashLength,
    outputType: "binary",
  });
  return `argon2id$m=${p.memory},t=${p.iterations},p=${p.parallelism}$${b64(s)}$${b64(hash)}`;
}

export function statusFor(error: string): number {
  if (error === "unauthorized") return 401;
  if (error === "forbidden") return 403;
  if (error.startsWith("invalid_") || error === "weak_pin") return 400;
  return 500;
}
