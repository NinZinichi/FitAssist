// Delete account (step 2.10, SPEC section 2). The app sends the signed-in user's token and their
// password; this function checks both, then removes the photos, the account and all its rows.
// People can delete only their own account; admin accounts are always refused (Allen, 2026-12-21).
// Deleting another user from the Web Admin comes in Step 3 and will use delete.ts.
//
// The secret (service role) key is given to the function by Supabase itself; it is never in the app or repo.
import { createClient } from "npm:@supabase/supabase-js@2";
import { deleteAccount, isAdminAccount } from "./delete.ts";

const HEADERS = {
  "Content-Type": "application/json",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function reply(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), { status, headers: HEADERS });
}

/** A friendly problem message the app shows as it is. */
function problem(status: number, code: string, message: string): Response {
  return reply(status, { error: code, message });
}

/** A key Supabase gives the function: the new-style list first, then the older single key. */
function key(listName: string, oldName: string): string {
  const raw = Deno.env.get(listName);
  if (raw) {
    try {
      const keys = JSON.parse(raw);
      const k = keys.default ?? Object.values(keys)[0];
      if (typeof k === "string" && k) return k;
    } catch { /* fall through */ }
  }
  return Deno.env.get(oldName) ?? "";
}

const NOT_DELETED = "Your account was not deleted. Please try again.";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: HEADERS });
  if (req.method !== "POST") return problem(405, "bad_request", NOT_DELETED);

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const options = { auth: { persistSession: false, autoRefreshToken: false } };
  const admin = createClient(url, key("SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY"), options);

  // ---- who is asking: the account to delete always comes from their own token ----
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return problem(401, "signed_out", "Please sign in again.");
  const { data: userData, error: userError } = await admin.auth.getUser(authHeader.slice(7));
  const user = userData?.user;
  if (userError || !user?.email) return problem(401, "signed_out", "Please sign in again.");

  let password: unknown;
  try {
    password = (await req.json())?.password;
  } catch { /* handled below */ }
  if (typeof password !== "string" || !password) {
    return problem(400, "no_password", "Enter your password");
  }

  try {
    // ---- never an admin ----
    if (await isAdminAccount(admin, user.id)) {
      return problem(403, "admin", "Admin accounts cannot be deleted.");
    }

    // ---- the password, checked by signing in with it (on a separate connection) ----
    const check = createClient(url, key("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY"), options);
    const { error: passwordError } = await check.auth.signInWithPassword({ email: user.email, password });
    if (passwordError) {
      if (passwordError.code === "invalid_credentials") {
        return problem(403, "wrong_password", "Your password is wrong.");
      }
      if (passwordError.status === 429) {
        return problem(429, "too_many", "Too many tries. Please wait a few minutes and try again.");
      }
      throw new Error(`checking the password failed: ${passwordError.message}`);
    }

    await deleteAccount(admin, user.id);
  } catch (e) {
    console.error("delete-account:", e instanceof Error ? e.message : e);
    return problem(500, "not_deleted", NOT_DELETED);
  }
  return reply(200, { deleted: true });
});
