// Web Admin, Users page (step 3.2, SPEC sections 2 and 9). One of two actions, always with the
// signed-in admin's own password:
//   add_admin   {first_name, last_name, email}  makes a new admin account with the default password
//                                               (secret ADMIN_DEFAULT_PASSWORD); answers {default_password}
//   delete_user {user_id, email}                deletes an account with everything in it: a normal user (their
//                                               email must be typed) or another admin (no email needed)
// Who is asking always comes from their own token, and the server checks that they are an admin.
//
// The secret (service role) key is given to the function by Supabase itself; it is never in the app or repo.
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { deleteAccount, isAdminAccount } from "../delete-account/delete.ts";

const HEADERS = {
  "Content-Type": "application/json",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

/** A problem in plain words; the page shows the message as it is. */
class Problem extends Error {
  constructor(readonly status: number, readonly code: string, message: string) {
    super(message);
  }
}

function reply(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), { status, headers: HEADERS });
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

const URL_ = Deno.env.get("SUPABASE_URL") ?? "";
const OPTIONS = { auth: { persistSession: false, autoRefreshToken: false } };
const NOT_DONE = "That did not work. Please try again.";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Text from the request, trimmed; anything else counts as empty. */
function text(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

/** Checks the admin's password by signing in with it on a separate connection, then ends that sign-in. */
async function checkPassword(email: string, password: string): Promise<void> {
  const check = createClient(URL_, key("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY"), OPTIONS);
  const { error } = await check.auth.signInWithPassword({ email, password });
  if (!error) {
    await check.auth.signOut({ scope: "local" });
    return;
  }
  if (error.code === "invalid_credentials") throw new Problem(403, "wrong_password", "Your password is wrong.");
  if (error.status === 429) {
    throw new Problem(429, "too_many", "Too many tries. Please wait a few minutes and try again.");
  }
  throw new Error(`checking the password failed: ${error.message}`);
}

/** An admin who has already replaced the default password. */
async function isWorkingAdmin(admin: SupabaseClient, userId: string): Promise<boolean> {
  const { data, error } = await admin.from("user_roles").select("role, must_change_password")
    .eq("user_id", userId).maybeSingle();
  if (error) throw new Error(`reading the role failed: ${error.message}`);
  return data?.role === "admin" && data.must_change_password === false;
}

/** Returns the default password, for the admin to pass on. */
async function addAdmin(admin: SupabaseClient, actor: string, body: Record<string, unknown>): Promise<string> {
  const defaultPassword = Deno.env.get("ADMIN_DEFAULT_PASSWORD") ?? "";
  if (!defaultPassword) {
    throw new Problem(503, "not_set_up", "The default password is not set on the server yet.");
  }
  const first = text(body.first_name);
  const last = text(body.last_name);
  const email = text(body.email).toLowerCase();
  if (!first || !last || first.length > 50 || last.length > 50) {
    throw new Problem(400, "bad_name", "Enter a first and last name, up to 50 characters each.");
  }
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) throw new Problem(400, "bad_email", "Enter a valid email.");

  // The database gives this account no admin power until the default password is replaced.
  const { data, error } = await admin.auth.admin.createUser({
    email,
    password: defaultPassword,
    email_confirm: true,
    user_metadata: { first_name: first, last_name: last },
  });
  if (error) {
    if (error.code === "email_exists" || error.code === "user_already_exists") {
      throw new Problem(409, "email_taken", "This email already has a FitAssist account. Use another email.");
    }
    if (error.code === "weak_password") {
      throw new Problem(503, "weak_default", "The server refused the default password as too weak.");
    }
    if (error.code === "email_address_invalid" || error.code === "validation_failed") {
      throw new Problem(400, "bad_email", "That email address cannot be used. Try another one.");
    }
    throw new Error(`making the account failed: ${error.message}`);
  }

  const { error: roleError } = await admin.rpc("set_new_account_admin", { p_actor: actor, p_user: data.user.id });
  if (roleError) {
    // Do not leave a half-made account behind.
    const { error: undoError } = await admin.auth.admin.deleteUser(data.user.id);
    if (undoError) console.error("admin-users: removing a half-made account failed:", undoError.message);
    if (roleError.hint === "not_admin") throw notAdmin();
    throw new Error(`giving the admin role failed: ${roleError.message}`);
  }
  return defaultPassword;
}

async function deleteUser(admin: SupabaseClient, actor: string, userId: string, email: string): Promise<void> {
  // So there is always an admin left; the database also refuses to lose the last one.
  if (userId === actor) {
    throw new Problem(403, "own_account", "You can't delete your own account. Ask another admin.");
  }
  const { data, error } = await admin.auth.admin.getUserById(userId);
  if (error?.status === 404) throw new Problem(404, "gone", "This account no longer exists.");
  if (error) throw new Error(`reading the account failed: ${error.message}`);
  // For a normal user the admin typed the email: it must be this account's email right now.
  const isAdmin = await isAdminAccount(admin, userId);
  if (!isAdmin && (!email || data.user.email?.toLowerCase() !== email.toLowerCase())) {
    throw new Problem(409, "wrong_email", "The email doesn't match this account.");
  }
  await deleteAccount(admin, userId);
}

function notAdmin(): Problem {
  return new Problem(403, "not_admin", "This account is not an admin any more.");
}

async function handle(req: Request): Promise<Record<string, unknown>> {
  const admin = createClient(URL_, key("SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY"), OPTIONS);

  // ---- who is asking ----
  const signedOut = new Problem(401, "signed_out", "Please sign in again.");
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) throw signedOut;
  const { data, error } = await admin.auth.getUser(authHeader.slice(7));
  const me = data?.user;
  if (error || !me?.email) throw signedOut;
  if (!await isWorkingAdmin(admin, me.id)) throw notAdmin();

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    throw new Problem(400, "bad_request", NOT_DONE);
  }
  const action = text(body?.action);
  const userId = text(body?.user_id);
  if (!["add_admin", "delete_user"].includes(action) || (action !== "add_admin" && !UUID.test(userId))) {
    throw new Problem(400, "bad_request", NOT_DONE);
  }

  // ---- their password, every time ----
  if (typeof body.password !== "string" || !body.password) {
    throw new Problem(400, "no_password", "Enter your password");
  }
  await checkPassword(me.email, body.password);

  if (action === "add_admin") return { default_password: await addAdmin(admin, me.id, body) };
  await deleteUser(admin, me.id, userId, text(body.email));
  return {};
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: HEADERS });
  if (req.method !== "POST") return reply(405, { error: "bad_request", message: NOT_DONE });
  try {
    return reply(200, { done: true, ...await handle(req) });
  } catch (e) {
    if (e instanceof Problem) return reply(e.status, { error: e.code, message: e.message });
    console.error("admin-users:", e instanceof Error ? e.message : e);
    return reply(500, { error: "not_done", message: NOT_DONE });
  }
});
