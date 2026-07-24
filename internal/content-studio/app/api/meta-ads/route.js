import { fetchMetaAds } from "../../../lib/meta-ads";

export const runtime = "nodejs";

export async function POST(request) {
  try {
    const body = await request.json();
    const result = await fetchMetaAds(body || {});
    return Response.json(result);
  } catch (error) {
    const status = Number.isInteger(error?.status) ? error.status : missingInputError(error) ? 400 : 500;
    return Response.json(
      {
        ok: false,
        error: error instanceof Error ? error.message : "Meta Ad Library fetch failed.",
        details: error?.details
      },
      { status }
    );
  }
}

function missingInputError(error) {
  return /search term|access_token|apify_token|meta_ads_access_token/i.test(String(error?.message || ""));
}
