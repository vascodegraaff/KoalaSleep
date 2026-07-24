import { fetchAppStoreSnapshot } from "../../../lib/appstore-tracker";

export const runtime = "nodejs";

export async function POST(request) {
  try {
    const body = await request.json();
    const app = await fetchAppStoreSnapshot({
      url: body?.url,
      appId: body?.appId,
      country: body?.country
    });
    return Response.json({ ok: true, app });
  } catch (error) {
    const message = error instanceof Error ? error.message : "App Store Tracker fetch failed.";
    const status = /paste an app store tracker/i.test(message) ? 400 : 502;
    return Response.json({ ok: false, error: message }, { status });
  }
}
