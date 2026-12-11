import { cookies } from "next/headers";
import { connection } from "next/server";
import { authorized, COOKIE_NAME } from "@/lib/auth";
import { failure, json, sameOrigin } from "@/lib/http";
import { uuid } from "@/lib/input";
import { revokeMalwareAllowlist } from "@/lib/malware-scan-service";

type Context = { params: Promise<{ id: string }> };

export async function DELETE(request: Request, context: Context) {
  await connection();
  try {
    sameOrigin(request);
    const { id } = await context.params;
    const token = (await cookies()).get(COOKIE_NAME)?.value;
    const result = await authorized(token, true, (db, actor) => revokeMalwareAllowlist(db, actor, uuid(id)));
    return json(result);
  } catch (error) {
    return failure(error);
  }
}
