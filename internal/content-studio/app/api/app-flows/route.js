import { cloudflareMedia } from "@/lib/cloudflare";

const INDEX_KEY = "app-flows/index.json";

export async function GET() {
  try {
    const object = await cloudflareMedia().get(INDEX_KEY);
    if (!object) {
      return Response.json(
        { ok: true, flows: [], generatedAt: "", message: "No app flows have been synced yet." },
        { headers: { "Cache-Control": "no-store" } }
      );
    }

    const catalog = await object.json();
    return Response.json(
      { ok: true, ...catalog },
      { headers: { "Cache-Control": "private, max-age=60" } }
    );
  } catch (error) {
    return Response.json(
      { ok: false, flows: [], error: error instanceof Error ? error.message : "App flow catalog unavailable." },
      { status: 500, headers: { "Cache-Control": "no-store" } }
    );
  }
}
