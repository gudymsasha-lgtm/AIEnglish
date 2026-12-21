// HTTP layer of the `delete-account` Edge Function (Google Play asks every app with
// sign-in to let people delete their account). The two dependencies come in from
// index.ts, so this file can be tested with fakes.
//
// POST with the user's own token → 200 {deleted: true}.
// Errors: 401 unauthorized (no token, or not a signed-in user), 405, 500 server_error.

export interface Deps {
  /** The signed-in user behind this Authorization header, or null. */
  userIdFor(authorization: string): Promise<string | null>;
  /** Deletes the user; every table row of theirs goes with it (on delete cascade). */
  deleteUser(userId: string): Promise<void>;
}

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

export function createHandler(deps: Deps): (req: Request) => Promise<Response> {
  return async (req) => {
    if (req.method !== "POST") return json(405, { error: "method_not_allowed" });
    const authorization = req.headers.get("Authorization");
    if (!authorization) return json(401, { error: "unauthorized" });

    const userId = await deps.userIdFor(authorization).catch(() => null);
    if (!userId) return json(401, { error: "unauthorized" });

    try {
      await deps.deleteUser(userId);
    } catch (error) {
      console.error("delete-account: delete failed", error);
      return json(500, { error: "server_error" });
    }
    return json(200, { deleted: true });
  };
}
