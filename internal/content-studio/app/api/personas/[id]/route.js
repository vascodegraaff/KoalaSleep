import { personaStore } from "@/lib/ad-db";

export async function GET(request, { params }) {
  const { id } = await params;
  const persona = await personaStore.get(id);
  if (!persona) return Response.json({ ok: false, error: "Persona not found." }, { status: 404 });
  return Response.json({ ok: true, persona });
}

export async function PATCH(request, { params }) {
  try {
    const { id } = await params;
    const body = await request.json();
    const editable = ["name", "description", "identityPrompt", "voiceProvider", "voiceId", "notes"];
    const patch = {};
    for (const key of editable) {
      if (key in body) patch[key] = body[key];
    }
    const persona = await personaStore.update(id, patch);
    if (!persona) return Response.json({ ok: false, error: "Persona not found." }, { status: 404 });
    return Response.json({ ok: true, persona });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Persona update failed." },
      { status: 500 }
    );
  }
}

export async function DELETE(request, { params }) {
  const { id } = await params;
  await personaStore.remove(id);
  return Response.json({ ok: true });
}
