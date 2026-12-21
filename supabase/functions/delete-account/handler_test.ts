import { assertEquals } from "@std/assert";
import { createHandler, type Deps } from "./handler.ts";

function setup(userId: string | null = "user-1", failDelete = false) {
  const deleted: string[] = [];
  const seenAuth: string[] = [];
  const deps: Deps = {
    userIdFor(authorization) {
      seenAuth.push(authorization);
      return Promise.resolve(userId);
    },
    deleteUser(id) {
      if (failDelete) return Promise.reject(new Error("boom"));
      deleted.push(id);
      return Promise.resolve();
    },
  };
  return { handler: createHandler(deps), deleted, seenAuth };
}

function post(auth: string | null = "Bearer user-token", method = "POST"): Request {
  const headers: Record<string, string> = {};
  if (auth) headers.Authorization = auth;
  return new Request("http://localhost/delete-account", { method, headers });
}

Deno.test("no token gives 401 and deletes nothing", async () => {
  const { handler, deleted } = setup();
  const res = await handler(post(null));
  assertEquals(res.status, 401);
  assertEquals(deleted, []);
});

Deno.test("a token that is not a signed-in user gives 401 and deletes nothing", async () => {
  const { handler, deleted } = setup(null);
  const res = await handler(post("Bearer public-key"));
  assertEquals(res.status, 401);
  assertEquals(deleted, []);
});

Deno.test("a good token deletes exactly that user", async () => {
  const { handler, deleted, seenAuth } = setup("user-1");
  const res = await handler(post());
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { deleted: true });
  assertEquals(deleted, ["user-1"]);
  assertEquals(seenAuth, ["Bearer user-token"]);
});

Deno.test("a failed delete gives 500", async () => {
  const { handler } = setup("user-1", true);
  const res = await handler(post());
  assertEquals(res.status, 500);
});

Deno.test("GET gives 405", async () => {
  const { handler, deleted } = setup();
  const res = await handler(post("Bearer user-token", "GET"));
  assertEquals(res.status, 405);
  assertEquals(deleted, []);
});
