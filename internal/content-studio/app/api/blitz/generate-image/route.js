import { AD_MODELS } from "../../../../lib/ad-models.js";
import { extractMediaUrl, runModel } from "../../../../lib/fal.js";
import { downloadToBucket } from "../../../../lib/media.js";
import { getBlitzGeneration, saveBlitzGeneration } from "../../../../lib/blitz-db.js";

export async function POST(request) {
  try {
    const body = await request.json();
    const card = body?.card && typeof body.card === "object" ? body.card : null;
    const slot = String(body?.slot || "cover").trim() || "cover";
    const force = body?.force === true;
    if (!card?.id) {
      return Response.json({ ok: false, error: "card is required." }, { status: 400 });
    }

    const cached = await getBlitzGeneration(card.id, slot);
    if (cached?.url && !force) {
      return Response.json({ ok: true, generation: cached, cached: true });
    }

    const model = process.env.BLITZ_IMAGE_MODEL || AD_MODELS.portrait.id;
    const prompt = buildBlitzImagePrompt(card);
    const { requestId, result } = await runModel(model, {
      prompt,
      image_size: { width: 1080, height: 1920 },
      num_images: 1
    });
    const remoteUrl = extractMediaUrl(result, "image");
    if (!remoteUrl) {
      throw new Error("fal image generation returned no image URL.");
    }

    const saved = await downloadToBucket(remoteUrl, "blitz", `${card.format || "blitz"}-${card.id}`);
    const generation = await saveBlitzGeneration({
      cardId: card.id,
      slot,
      url: saved.url,
      remoteUrl,
      prompt,
      model,
      format: card.formatType || card.format || "",
      metadata: {
        requestId,
        fileName: saved.fileName,
        popularFormat: card.popularFormat || {},
        vertical: card.vertical || {}
      }
    });

    return Response.json({ ok: true, generation, cached: false });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Blitz image generation failed.";
    const status = /FAL_KEY|FAL_API_KEY|fal 4|card is required/i.test(message) ? 400 : 500;
    return Response.json({ ok: false, error: message }, { status });
  }
}

function buildBlitzImagePrompt(card) {
  const format = card.popularFormat || {};
  const example = format.generatedExample || {};
  const slides = Array.isArray(example.slides) ? example.slides : [];
  const segment = card.segment || "sleep app users";
  const angle = card.koalaAngle || "gentle sleep support";
  const formatType = card.formatType || card.formatLabel || card.format || "single image";
  return [
    "Create a photorealistic vertical 9:16 social media visual for a consumer sleep app named Koala Sleep.",
    `Output format concept: ${formatType}.`,
    `Popular format being remixed: ${format.name || card.formatLabel || "short-form post"}.`,
    `Creative idea: ${format.remixHook || card.hook || card.title}.`,
    `Audience: ${segment}.`,
    `Mood and angle: ${angle}.`,
    "Visual concept: a natural lifestyle scene about a tired person improving their bedtime routine with a calmer evening environment.",
    "Use cozy bedroom lighting, soft morning light, a phone placed face-down or with a blank dark screen, bedding, lamp light, and calm human emotion.",
    "Avoid objects that commonly contain writing: notebooks, sticky notes, posters, signs, app screens, charts, labels, packaging, captions, subtitles, UI, logos, watermarks, speech bubbles, and handwritten notes.",
    "No visible letters, words, numbers, symbols, typography, or readable text anywhere in the image.",
    "The image should be clean, inspectable, and usable as visual content without any text baked into it."
  ].filter(Boolean).join(" ");
}
