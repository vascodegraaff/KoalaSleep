import path from "node:path";
import { briefStore, newBrief } from "@/lib/ad-db";
import { analyzeAdVideo } from "@/lib/analyze-video";
import { downloadToBucket, getMedia, putMedia, safeFileName } from "@/lib/media";

// POST multipart form-data { file, competitorName?, notes? }
// or JSON { url, competitorName?, notes?, skipAnalysis? }
// → saves the source ad, runs Gemini analysis, creates an editable brief.
export async function POST(request) {
  try {
    const contentType = request.headers.get("content-type") || "";
    let saved = null;
    let meta = {};

    if (contentType.includes("multipart/form-data")) {
      const form = await request.formData();
      const file = form.get("file");
      if (!file || typeof file.arrayBuffer !== "function") {
        return Response.json({ ok: false, error: "Attach a video file field named 'file'." }, { status: 400 });
      }
      const fileName = `${safeFileName(file.name?.replace(/\.[^.]+$/, "") || "ad")}-${Date.now().toString(36)}${extensionOf(file.name)}`;
      saved = await putMedia("source-ads", fileName, file.stream(), file.type || "video/mp4");
      meta = {
        competitorName: String(form.get("competitorName") || ""),
        notes: String(form.get("notes") || ""),
        sourceUrl: String(form.get("sourceUrl") || ""),
        skipAnalysis: String(form.get("skipAnalysis") || "") === "true"
      };
    } else {
      const body = await request.json();
      if (!String(body?.url || "").trim()) {
        return Response.json({ ok: false, error: "Provide a video 'url' or upload a file." }, { status: 400 });
      }
      saved = await downloadToBucket(body.url, "source-ads", "ad");
      meta = {
        competitorName: String(body.competitorName || ""),
        notes: String(body.notes || ""),
        sourceUrl: String(body.url || ""),
        skipAnalysis: Boolean(body.skipAnalysis)
      };
    }

    let analysis = null;
    let analysisError = "";
    if (!meta.skipAnalysis) {
      try {
        const object = await getMedia("source-ads", saved.fileName);
        if (!object) throw new Error("Uploaded source video disappeared from R2.");
        analysis = await analyzeAdVideo({
          fileName: saved.fileName,
          mimeType: object.httpMetadata?.contentType || "video/mp4",
          size: object.size,
          body: object.body,
          arrayBuffer: () => object.arrayBuffer()
        });
      } catch (error) {
        analysisError = error instanceof Error ? error.message : "Analysis failed.";
      }
    }

    const adaptation = analysis?.koalaAdaptation || null;
    const brief = await briefStore.create(
      newBrief({
        title: buildTitle(meta.competitorName, analysis),
        status: "draft",
        source: {
          type: "competitor-ad",
          url: meta.sourceUrl,
          file: { url: saved.url, fileName: saved.fileName },
          competitorName: meta.competitorName,
          notes: meta.notes
        },
        analysis,
        script: {
          hook: adaptation?.hook || analysis?.hook || "",
          scenePrompt: adaptation?.scenePrompt || "",
          segments: (adaptation?.segments || []).map(segment => ({ text: segment.text || "", broll: null })),
          cta: adaptation?.cta || analysis?.cta || ""
        }
      })
    );

    return Response.json({ ok: true, brief, analysisError: analysisError || undefined });
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Analyze failed." },
      { status: 500 }
    );
  }
}

function buildTitle(competitorName, analysis) {
  const hook = String(analysis?.hook || "").slice(0, 60);
  if (competitorName && hook) return `${competitorName}: ${hook}`;
  return competitorName || hook || "Imported ad";
}

function extensionOf(name) {
  const extension = path.extname(String(name || "")).toLowerCase();
  return /^\.[a-z0-9]{2,4}$/.test(extension) ? extension : ".mp4";
}
