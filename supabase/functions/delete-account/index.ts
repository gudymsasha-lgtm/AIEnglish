// Supabase Edge Function `delete-account`: deletes the signed-in user.
// SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are provided by
// Supabase itself; the service key never leaves the server and is not in the code.

import { createClient } from "@supabase/supabase-js";
import { createHandler } from "./handler.ts";

function env(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`missing environment variable ${name}`);
  return value;
}

const url = env("SUPABASE_URL");
const publicKey = Deno.env.get("SUPABASE_ANON_KEY") || env("SUPABASE_PUBLISHABLE_KEY");
const admin = createClient(url, env("SUPABASE_SERVICE_ROLE_KEY"), {
  auth: { persistSession: false, autoRefreshToken: false },
});

Deno.serve(createHandler({
  async userIdFor(authorization) {
    const token = authorization.replace(/^Bearer\s+/i, "");
    const client = createClient(url, publicKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await client.auth.getUser(token);
    if (error || !data.user) return null;
    return data.user.id;
  },
  async deleteUser(userId) {
    const { error } = await admin.auth.admin.deleteUser(userId);
    if (error) throw error;
  },
}));
