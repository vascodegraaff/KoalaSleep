import { startGenerationJob } from "@/lib/pipeline";
import { assertFalConfigured } from "@/lib/fal";

export async function POST(request) {
  try {
    assertFalConfigured();
    const body = await request.json();
    if (!String(body?.briefId || "").trim()) {
      return Response.json({ ok: false, error: "briefId is required." }, { status: 400 });
    }
    const job = await startGenerationJob({
      briefId: body.briefId,
      personaId: body.personaId,
      options: body.options || {}
    });
    return Response.json({ ok: true, job }, { status: 202 });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Could not start generation.";
    const status = /not found|no script|no canonical|pick a persona|FAL_KEY/i.test(message) ? 400 : 500;
    return Response.json({ ok: false, error: message }, { status });
  }
}
