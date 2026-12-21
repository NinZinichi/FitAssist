// Deletes one account with everything it has. Kept apart from index.ts so the Web Admin's Users page
// (Step 3) can use the same steps for another user.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

const BUCKET = "avatars";

/** Every file in a folder of the photo storage, also in folders inside it. */
async function filesIn(admin: SupabaseClient, folder: string): Promise<string[]> {
  const files: string[] = [];
  const page = 100;
  for (let offset = 0;; offset += page) {
    const { data, error } = await admin.storage.from(BUCKET).list(folder, { limit: page, offset });
    if (error) throw new Error(`listing photos failed: ${error.message}`);
    for (const item of data) {
      const path = `${folder}/${item.name}`;
      if (item.id === null) files.push(...await filesIn(admin, path)); // a folder
      else files.push(path);
    }
    if (data.length < page) return files;
  }
}

/** True when the account has the admin role. Throws when that cannot be checked. */
export async function isAdminAccount(admin: SupabaseClient, userId: string): Promise<boolean> {
  const { data, error } = await admin.from("user_roles").select("role").eq("user_id", userId).maybeSingle();
  if (error) throw new Error(`reading the role failed: ${error.message}`);
  return data?.role === "admin";
}

/**
 * Removes the photos, then the account. All database rows go with the account (on delete cascade).
 * The caller must first check who is asking and that the account is not an admin.
 */
export async function deleteAccount(admin: SupabaseClient, userId: string): Promise<void> {
  const files = await filesIn(admin, userId);
  for (let i = 0; i < files.length; i += 100) {
    const { error } = await admin.storage.from(BUCKET).remove(files.slice(i, i + 100));
    if (error) throw new Error(`removing photos failed: ${error.message}`);
  }
  const { error } = await admin.auth.admin.deleteUser(userId);
  if (error) throw new Error(`deleting the account failed: ${error.message}`);
}
