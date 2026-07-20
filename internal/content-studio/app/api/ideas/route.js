import {
  IDEA_STATUSES,
  createIdea,
  createIdeaFromSourceContent,
  deleteIdea,
  importIdeas,
  listIdeas,
  moveIdea,
  updateIdea
} from "../../../lib/ideas-db.js";

const LOCAL_STORAGE_KEYS = [
  "koala.contentStudio.v1",
  "koala.contentIdeasCanvas.v1"
];

export async function GET(request) {
  try {
    const params = new URL(request.url).searchParams;
    const ideas = await listIdeas({
      status: params.get("status") || "",
      search: params.get("search") || params.get("q") || ""
    });

    return Response.json({
      ok: true,
      ideas,
      total: ideas.length,
      statuses: IDEA_STATUSES
    });
  } catch (error) {
    return serverError(error, "Ideas read failed.");
  }
}

export async function POST(request) {
  try {
    const body = await request.json();
    const action = actionFor(body);

    if (action === "create") {
      const result = await createIdea(objectPayload(body?.idea ?? body?.fields ?? body));
      return Response.json({ ok: true, ...result }, { status: result.existing ? 200 : 201 });
    }

    if (["createfromsourcecontent", "createfromsource", "promote", "promotesourcecontent"].includes(action)) {
      const sourceContentId = text(body?.sourceContentId || body?.source_content_id || body?.id);
      if (!sourceContentId) return badRequest("sourceContentId is required.");

      const result = await createIdeaFromSourceContent(
        sourceContentId,
        objectPayload(body?.idea ?? body?.fields ?? body?.overrides ?? {})
      );
      if (!result) return Response.json({ ok: false, error: "Source content not found." }, { status: 404 });
      return Response.json({ ok: true, ...result }, { status: result.existing ? 200 : 201 });
    }

    if (action === "update") {
      const id = text(body?.id || body?.idea?.id || body?.fields?.id || body?.patch?.id);
      if (!id) return badRequest("id is required.");

      const idea = await updateIdea(id, objectPayload(body?.patch ?? body?.fields ?? body?.idea ?? body));
      if (!idea) return Response.json({ ok: false, error: "Idea not found." }, { status: 404 });
      return Response.json({ ok: true, idea });
    }

    if (action === "move") {
      const id = text(body?.id || body?.idea?.id || body?.fields?.id || body?.patch?.id);
      if (!id) return badRequest("id is required.");

      const idea = await moveIdea(id, objectPayload(body?.patch ?? body?.fields ?? body));
      if (!idea) return Response.json({ ok: false, error: "Idea not found." }, { status: 404 });
      return Response.json({ ok: true, idea });
    }

    if (action === "delete") {
      const id = text(body?.id || body?.idea?.id);
      if (!id) return badRequest("id is required.");

      const deleted = await deleteIdea(id);
      if (!deleted) return Response.json({ ok: false, error: "Idea not found." }, { status: 404 });
      return Response.json({ ok: true, deleted: true, id });
    }

    if (action === "import") {
      const items = collectImportIdeas(body);
      if (!items.length) {
        return badRequest("Expected one or more idea arrays from koala.contentStudio.v1 or koala.contentIdeasCanvas.v1.");
      }

      const result = await importIdeas(items);
      return Response.json({ ok: true, ...result });
    }

    return badRequest(`Unknown action "${body?.action || ""}".`);
  } catch (error) {
    return serverError(error, "Ideas action failed.");
  }
}

function actionFor(body) {
  const explicit = !Array.isArray(body) && body && typeof body === "object" ? body.action : "";
  if (explicit) return canonicalAction(explicit);
  if (Array.isArray(body) || hasImportPayload(body)) return "import";
  return "create";
}

function canonicalAction(value) {
  return text(value).toLowerCase().replace(/[-_\s]+/g, "");
}

function hasImportPayload(body) {
  if (!body || typeof body !== "object" || Array.isArray(body)) return false;
  return Boolean(
    body.ideas ||
      body.items ||
      body.contentStudio ||
      body.contentStudioIdeas ||
      body.contentIdeasCanvas ||
      body.contentIdeasCanvasIdeas ||
      body.canvasIdeas ||
      LOCAL_STORAGE_KEYS.some(key => body[key] || body.stores?.[key] || body.localStorage?.[key])
  );
}

function collectImportIdeas(body) {
  const items = [];
  const seenArrays = new Set();

  function add(value) {
    const array = coerceIdeaArray(value);
    if (!array || seenArrays.has(array)) return;
    seenArrays.add(array);
    items.push(...array);
  }

  if (Array.isArray(body)) {
    add(body);
    return items;
  }

  if (!body || typeof body !== "object") return items;
  addKnownProperties(body);

  for (const containerKey of ["stores", "localStorage", "storage", "payload", "data"]) {
    const container = parseMaybeJson(body[containerKey]);
    if (!container || typeof container !== "object") continue;
    add(container);
    addKnownProperties(container);
  }

  return items;

  function addKnownProperties(source) {
    for (const key of [
      "ideas",
      "items",
      "contentStudio",
      "contentStudioIdeas",
      "contentIdeasCanvas",
      "contentIdeasCanvasIdeas",
      "canvasIdeas"
    ]) {
      add(source[key]);
    }
    for (const key of LOCAL_STORAGE_KEYS) {
      add(source[key]);
    }
  }
}

function coerceIdeaArray(value) {
  const parsed = parseMaybeJson(value);
  if (Array.isArray(parsed)) return parsed;
  if (!parsed || typeof parsed !== "object") return null;
  if (Array.isArray(parsed.ideas)) return parsed.ideas;
  if (Array.isArray(parsed.items)) return parsed.items;
  return null;
}

function parseMaybeJson(value) {
  if (typeof value !== "string") return value;
  const raw = value.trim();
  if (!raw) return null;
  try {
    return JSON.parse(raw);
  } catch {
    return null;
  }
}

function objectPayload(value) {
  return value && typeof value === "object" && !Array.isArray(value) ? value : {};
}

function text(value) {
  return value === null || value === undefined ? "" : String(value).trim();
}

function badRequest(error) {
  return Response.json({ ok: false, error }, { status: 400 });
}

function serverError(error, fallback) {
  return Response.json(
    { ok: false, error: error instanceof Error ? error.message : fallback },
    { status: 500 }
  );
}
