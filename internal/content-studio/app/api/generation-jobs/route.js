import { jobStore } from "@/lib/ad-db";

export async function GET() {
  return Response.json({ ok: true, jobs: await jobStore.list() });
}
