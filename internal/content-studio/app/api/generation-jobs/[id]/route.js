import { jobStore, renderStore } from "@/lib/ad-db";

export async function GET(request, { params }) {
  const { id } = await params;
  const job = await jobStore.get(id);
  if (!job) return Response.json({ ok: false, error: "Job not found." }, { status: 404 });
  const render = job.renderId ? await renderStore.get(job.renderId) : null;
  return Response.json({ ok: true, job, render });
}

export async function DELETE(request, { params }) {
  const { id } = await params;
  await jobStore.remove(id);
  return Response.json({ ok: true });
}
