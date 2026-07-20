import { listCompetitors, replaceCompetitors } from "../../../lib/competitor-db";

export async function GET() {
  try {
    return Response.json({
      ok: true,
      storage: {
        type: "d1",
        path: "koala-growth-studio"
      },
      competitors: await listCompetitors()
    });
  } catch (error) {
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Competitor database read failed."
      },
      { status: 500 }
    );
  }
}

export async function PUT(request) {
  try {
    const body = await request.json();
    if (!Array.isArray(body?.competitors)) {
      return Response.json({ ok: false, error: "Expected a competitors array." }, { status: 400 });
    }

    return Response.json({
      ok: true,
      storage: {
        type: "d1",
        path: "koala-growth-studio"
      },
      competitors: await replaceCompetitors(body.competitors)
    });
  } catch (error) {
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Competitor database write failed."
      },
      { status: 500 }
    );
  }
}
