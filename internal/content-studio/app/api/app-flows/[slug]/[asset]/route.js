import { cloudflareMedia } from "@/lib/cloudflare";

const ASSETS = {
  board: "flow.html",
  preview: "preview.png",
  manifest: "manifest.json"
};

export async function GET(request, { params }) {
  const { slug, asset } = await params;
  if (!/^[a-z0-9][a-z0-9-]*$/.test(slug || "") || !ASSETS[asset]) {
    return Response.json({ ok: false, error: "Unknown app flow asset." }, { status: 404 });
  }

  try {
    const key = `app-flows/${slug}/${ASSETS[asset]}`;
    const object = await cloudflareMedia().get(key, { range: request.headers });
    if (!object) {
      return Response.json({ ok: false, error: "App flow asset not found." }, { status: 404 });
    }

    const headers = new Headers();
    object.writeHttpMetadata(headers);
    headers.set("etag", object.httpEtag);
    headers.set("Accept-Ranges", "bytes");
    headers.set("Cache-Control", "private, max-age=3600");
    headers.set("Content-Disposition", `inline; filename="${ASSETS[asset]}"`);
    if (asset === "board") {
      headers.set("Content-Type", "text/html; charset=utf-8");
      headers.set("X-Frame-Options", "SAMEORIGIN");
    } else if (asset === "manifest") {
      headers.set("Content-Type", "application/json; charset=utf-8");
    } else {
      headers.set("Content-Type", "image/png");
    }

    if (object.range) {
      const start = object.range.offset;
      const end = start + object.range.length - 1;
      headers.set("Content-Range", `bytes ${start}-${end}/${object.size}`);
      headers.set("Content-Length", String(object.range.length));
    } else {
      headers.set("Content-Length", String(object.size));
    }

    return new Response(object.body, { status: object.range ? 206 : 200, headers });
  } catch {
    return Response.json({ ok: false, error: "App flow asset not found." }, { status: 404 });
  }
}
