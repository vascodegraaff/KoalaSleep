import path from "node:path";
import { listBrollAssets } from "@/lib/broll";
import { putMedia, safeFileName } from "@/lib/media";

export async function GET() {
  try {
    return Response.json({ ok: true, assets: await listBrollAssets() });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Could not list b-roll." },
      { status: 500 }
    );
  }
}

// Upload a screen recording or clip to the b-roll library.
export async function POST(request) {
  try {
    const form = await request.formData();
    const file = form.get("file");
    if (!file || typeof file.arrayBuffer !== "function") {
      return Response.json({ ok: false, error: "Attach a file field named 'file'." }, { status: 400 });
    }
    const extension = path.extname(file.name || "").toLowerCase() || ".mp4";
    const fileName = `${safeFileName(file.name?.replace(/\.[^.]+$/, "") || "broll")}-${Date.now().toString(36)}${extension}`;
    const stored = await putMedia("broll", fileName, file.stream(), file.type || undefined);
    return Response.json({ ok: true, asset: { source: stored.url, fileName: stored.fileName } });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Upload failed." },
      { status: 500 }
    );
  }
}
