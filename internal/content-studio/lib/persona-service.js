// Persona operations shared by the persona API routes: portrait generation,
// identity-preserving reference packs, and input-URL resolution for fal calls.

import { AD_MODELS, ttsModelFor } from "./ad-models";
import { personaStore, newPersona } from "./ad-db";
import { runModel, extractMediaUrl } from "./fal";
import { downloadToBucket, toDataUri } from "./media";

const PORTRAIT_TEMPLATE = [
  "Vertical 9:16 smartphone portrait photo of {subject}.",
  "Framed like a UGC creator selfie video first frame: head and shoulders,",
  "looking directly at the camera, natural indoor lighting, realistic skin",
  "texture, soft depth of field, authentic and casual.",
  "Upright orientation: the head is at the top of the frame, eyes level,",
  "face vertical — never rotated or tilted sideways. No text, no watermark."
].join(" ");

export const DEFAULT_REFERENCE_PROMPTS = [
  "sitting on the edge of a bed at night, soft warm lamp light, wearing a cozy hoodie, holding a phone",
  "selfie angle in a bright kitchen in the morning, holding a coffee mug, cheerful energy",
  "lying on a pillow in bed seen from a high phone angle, dim cozy night lighting, sleepy but content",
  "sitting in a parked car talking to the camera, daylight through the window, casual jacket",
  "on a living room couch in the evening, plain t-shirt, relaxed and conversational",
  "walking outside in soft morning light, athleisure outfit, candid vlog feel"
];

export async function createPersona(input, bindings) {
  const persona = newPersona(input);
  if (!persona.voiceId) {
    persona.voiceId = ttsModelFor(persona.voiceProvider).defaultVoiceId;
  }

  if (input.imageUrl) {
    persona.canonicalImage = await importImage(input.imageUrl, persona.name, bindings);
  } else if (input.portraitPrompt || persona.description) {
    persona.canonicalImage = await generatePortrait(input.portraitPrompt, persona, bindings);
  }

  return personaStore.create(persona, bindings);
}

async function importImage(url, name, bindings) {
  const saved = await downloadToBucket(url, "personas", `${name}-canonical`, bindings);
  return { url: saved.url, fileName: saved.fileName, remoteUrl: url };
}

async function generatePortrait(portraitPrompt, persona, bindings) {
  const subject = portraitPrompt || `${persona.description}${persona.identityPrompt ? `, ${persona.identityPrompt}` : ""}`;
  const prompt = PORTRAIT_TEMPLATE.replace("{subject}", subject);
  const { result } = await runModel(AD_MODELS.portrait.id, {
    prompt,
    image_size: { width: 1080, height: 1920 },
    num_images: 1
  });
  const remoteUrl = extractMediaUrl(result, "image");
  if (!remoteUrl) throw new Error("Portrait generation returned no image URL.");
  const saved = await downloadToBucket(remoteUrl, "personas", `${persona.name}-canonical`, bindings);
  return { url: saved.url, fileName: saved.fileName, remoteUrl, prompt };
}

export async function generateReferencePack(personaId, prompts, bindings) {
  const persona = await personaStore.get(personaId, bindings);
  if (!persona) throw new Error("Persona not found.");
  if (!persona.canonicalImage) throw new Error("Persona has no canonical image yet.");

  const scenePrompts = (Array.isArray(prompts) && prompts.length ? prompts : DEFAULT_REFERENCE_PROMPTS).slice(0, 8);
  const sourceUrl = await personaImageInputUrl(persona, persona.canonicalImage, bindings);

  const results = [];
  for (const scenePrompt of scenePrompts) {
    const prompt = buildEditPrompt(persona, scenePrompt);
    const { result } = await runModel(AD_MODELS.personaEdit.id, {
      prompt,
      image_urls: [sourceUrl],
      image_size: { width: 1080, height: 1920 }
    });
    const remoteUrl = extractMediaUrl(result, "image");
    if (!remoteUrl) throw new Error(`Reference edit returned no image URL for: ${scenePrompt}`);
    const saved = await downloadToBucket(remoteUrl, "personas", `${persona.name}-ref`, bindings);
    results.push({ url: saved.url, fileName: saved.fileName, remoteUrl, prompt: scenePrompt });
  }

  return personaStore.update(personaId, existing => ({
    referencePack: [...(existing.referencePack || []), ...results]
  }), bindings);
}

export function buildEditPrompt(persona, scenePrompt) {
  return [
    "Same person as in the reference image — keep the exact same face, hair, and identity.",
    persona.identityPrompt,
    `New scene: ${scenePrompt}.`,
    "Photorealistic vertical 9:16 UGC creator style, looking at the camera. No text, no watermark."
  ]
    .filter(Boolean)
    .join(" ");
}

// Best input URL for fal calls: fal CDN URL when we have one, else the local
// file inlined as a data URI.
export async function personaImageInputUrl(persona, image = persona.canonicalImage, bindings) {
  if (!image) throw new Error("Persona image missing.");
  if (image.remoteUrl && /^https?:\/\//.test(image.remoteUrl)) return image.remoteUrl;
  return toDataUri("personas", image.fileName, bindings);
}
