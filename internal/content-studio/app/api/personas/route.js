import { personaStore } from "@/lib/ad-db";
import { createPersona } from "@/lib/persona-service";

export async function GET() {
  return Response.json({ ok: true, personas: await personaStore.list() });
}

export async function POST(request) {
  try {
    const body = await request.json();
    if (!String(body?.name || "").trim()) {
      return Response.json({ ok: false, error: "Persona needs a name." }, { status: 400 });
    }
    const persona = await createPersona(body);
    return Response.json({ ok: true, persona });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Persona creation failed." },
      { status: 500 }
    );
  }
}
