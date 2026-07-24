import path from "node:path";
import { getMedia, MEDIA_CONTENT_TYPES } from "@/lib/media";

export async function GET(request, { params }) {
  try {
    const { path: segments } = await params;
    const [bucket, ...fileParts] = segments || [];
    const fileName = fileParts.join("/");
    const object = await getMedia(bucket, fileName, undefined, { range: request.headers });
    if (!object) return Response.json({ ok: false, error: "Media not found." }, { status: 404 });

    const headers = new Headers();
    object.writeHttpMetadata(headers);
    headers.set("etag", object.httpEtag);
    headers.set("Accept-Ranges", "bytes");
    headers.set("Cache-Control", "private, max-age=3600");
    if (object.range) {
      const start = object.range.offset;
      const end = start + object.range.length - 1;
      headers.set("Content-Range", `bytes ${start}-${end}/${object.size}`);
      headers.set("Content-Length", String(object.range.length));
    } else {
      headers.set("Content-Length", String(object.size));
    }
    if (!headers.has("Content-Type")) {
      headers.set("Content-Type", MEDIA_CONTENT_TYPES[path.extname(fileName).toLowerCase()] || "application/octet-stream");
    }
    return new Response(object.body, { status: object.range ? 206 : 200, headers });
  } catch {
    return Response.json({ ok: false, error: "Media not found." }, { status: 404 });
  }
}
