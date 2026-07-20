import { dealBlitzCards, decideBlitzCard, listBlitzCards, listBlitzDecisions } from "../../../lib/blitz-db.js";

export async function GET(request) {
  try {
    const params = new URL(request.url).searchParams;
    return Response.json({
      ...await listBlitzCards({
        limit: params.get("limit") || 24,
        includeDecided: params.get("includeDecided") === "1",
        library: params.get("library") || ""
      }),
      recentDecisions: await listBlitzDecisions({ limit: 12 })
    });
  } catch (error) {
    return serverError(error, "Blitz deck failed to load.");
  }
}

export async function POST(request) {
  try {
    const body = await request.json();
    const action = String(body?.action || "").trim().toLowerCase();

    if (action === "deal") {
      return Response.json(await dealBlitzCards({
        count: body.count,
        library: String(body.library || "")
      }));
    }

    if (["decide", "accept", "reject", "edit"].includes(action)) {
      const verdict =
        action === "accept" ? "accepted" :
        action === "reject" ? "rejected" :
        action === "edit" ? "edited" :
        body.verdict;

      return Response.json(await decideBlitzCard({
        card: body.card,
        verdict,
        editedCard: body.editedCard || body.patch || null
      }));
    }

    return Response.json({ ok: false, error: `Unknown action "${action}".` }, { status: 400 });
  } catch (error) {
    return serverError(error, "Blitz action failed.");
  }
}

function serverError(error, fallback) {
  return Response.json(
    { ok: false, error: error instanceof Error ? error.message : fallback },
    { status: Number.isInteger(error?.statusCode) ? error.statusCode : 500 }
  );
}
