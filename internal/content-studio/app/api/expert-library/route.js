import { readExpertLibrary } from "@/lib/expert-library";

export async function GET() {
  try {
    return Response.json({ ok: true, library: readExpertLibrary() });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Expert library load failed." },
      { status: 500 }
    );
  }
}
