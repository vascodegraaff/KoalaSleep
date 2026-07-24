import { generateReferencePack } from "@/lib/persona-service";

export async function POST(request, { params }) {
  try {
    const { id } = await params;
    const body = await request.json().catch(() => ({}));
    const persona = await generateReferencePack(id, body?.prompts);
    return Response.json({ ok: true, persona });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Reference pack generation failed.";
    const status = /not found|no canonical/i.test(message) ? 400 : 500;
    return Response.json({ ok: false, error: message }, { status });
  }
}
