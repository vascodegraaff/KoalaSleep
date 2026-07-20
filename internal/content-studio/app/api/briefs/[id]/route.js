import { briefStore, newBrief } from "@/lib/ad-db";
import { estimateBriefUsd } from "@/lib/ad-models";

export async function GET(request, { params }) {
  const { id } = await params;
  const brief = await briefStore.get(id);
  if (!brief) return Response.json({ ok: false, error: "Brief not found." }, { status: 404 });
  return Response.json({ ok: true, brief: { ...brief, estimate: estimateBriefUsd(brief) } });
}

export async function PATCH(request, { params }) {
  try {
    const { id } = await params;
    const body = await request.json();
    const brief = await briefStore.update(id, existing => {
      // Normalize through newBrief so segment/broll shapes stay consistent,
      // then preserve identity + analysis which are not client-editable.
      const merged = newBrief({ ...existing, ...body, script: body.script || existing.script });
      return { ...merged, analysis: existing.analysis, source: body.source ? merged.source : existing.source };
    });
    if (!brief) return Response.json({ ok: false, error: "Brief not found." }, { status: 404 });
    return Response.json({ ok: true, brief: { ...brief, estimate: estimateBriefUsd(brief) } });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Brief update failed." },
      { status: 500 }
    );
  }
}

export async function DELETE(request, { params }) {
  const { id } = await params;
  await briefStore.remove(id);
  return Response.json({ ok: true });
}
