import { applyBrandAction, brandErrorStatus, listBrandContext } from "../../../lib/brand-db";

export async function GET() {
  try {
    return Response.json(await listBrandContext());
  } catch (error) {
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Brand database read failed."
      },
      { status: 500 }
    );
  }
}

export async function POST(request) {
  try {
    const body = await request.json();

    // Supported actions:
    // - update_profile: { action, profile }
    // - upsert_angle / delete_angle: { action, angle } or { action, id }
    // - upsert_tone_rule / delete_tone_rule: { action, toneRule } or { action, id }
    // - upsert_segment / delete_segment: { action, segment } or { action, id }
    return Response.json(await applyBrandAction(body));
  } catch (error) {
    const status = brandErrorStatus(error);
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Brand database write failed."
      },
      { status }
    );
  }
}
