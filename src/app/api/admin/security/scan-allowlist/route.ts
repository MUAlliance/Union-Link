import { cookies } from "next/headers";
import { connection } from "next/server";
import { authorized, COOKIE_NAME } from "@/lib/auth";
import { failure, json, readJson, sameOrigin } from "@/lib/http";
import { createMalwareAllowlist, listMalwareAllowlist } from "@/lib/malware-scan-service";

export async function GET() {
  await connection();
  try {
    const token = (await cookies()).get(COOKIE_NAME)?.value;
    const result = await authorized(token, false, (db, actor) => listMalwareAllowlist(db, actor));
    return json(result);
  } catch (error) {
    return failure(error);
  }
}

export async function POST(request: Request) {
  await connection();
  try {
    sameOrigin(request);
    const token = (await cookies()).get(COOKIE_NAME)?.value;
    const raw = await readJson(request);
    const result = await authorized(token, true, (db, actor) => createMalwareAllowlist(db, actor, raw));
    return json(result, 201);
  } catch (error) {
    return failure(error);
  }
}
