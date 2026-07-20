import { renderStore } from "@/lib/ad-db";

export async function GET() {
  return Response.json({ ok: true, renders: await renderStore.list() });
}
