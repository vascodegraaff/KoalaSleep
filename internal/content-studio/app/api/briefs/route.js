import { briefStore, newBrief } from "@/lib/ad-db";
import { estimateBriefUsd } from "@/lib/ad-models";

export async function GET() {
  const briefs = (await briefStore.list()).map(brief => ({ ...brief, estimate: estimateBriefUsd(brief) }));
  return Response.json({ ok: true, briefs });
}

export async function POST(request) {
  try {
    const body = await request.json();
    const brief = await briefStore.create(newBrief(body));
    return Response.json({ ok: true, brief });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Brief creation failed." },
      { status: 500 }
    );
  }
}
