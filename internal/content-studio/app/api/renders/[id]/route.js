import { renderStore } from "@/lib/ad-db";

export async function PATCH(request, { params }) {
  try {
    const { id } = await params;
    const body = await request.json();
    const patch = {};
    if ("reviewStatus" in body) {
      const allowed = ["pending", "approved", "rejected"];
      if (!allowed.includes(body.reviewStatus)) {
        return Response.json({ ok: false, error: `reviewStatus must be one of ${allowed.join(", ")}.` }, { status: 400 });
      }
      patch.reviewStatus = body.reviewStatus;
    }
    if ("label" in body) patch.label = String(body.label || "");
    if ("notes" in body) patch.notes = String(body.notes || "");
    const render = await renderStore.update(id, patch);
    if (!render) return Response.json({ ok: false, error: "Render not found." }, { status: 404 });
    return Response.json({ ok: true, render });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Render update failed." },
      { status: 500 }
    );
  }
}

export async function DELETE(request, { params }) {
  const { id } = await params;
  await renderStore.remove(id);
  return Response.json({ ok: true });
}
