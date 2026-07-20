// Studio Agent: the operator for the whole growth studio. The chat panel posts
// the running transcript; this route runs an OpenAI SDK tool-calling loop
// against the local studio libraries (competitors, media library, brand
// context, ideas, blitz cards, and Ad Studio production) and returns the final
// reply plus a record of every action taken.

import OpenAI from "openai";
import { briefStore, jobStore, newBrief, personaStore, renderStore } from "@/lib/ad-db";
import { estimateBriefUsd } from "@/lib/ad-models";
import { listBlitzCards } from "@/lib/blitz-db";
import { listBrandContext } from "@/lib/brand-db";
import { listCompetitors } from "@/lib/competitor-db";
import { createIdea, createIdeaFromSourceContent, getIdea, listIdeas } from "@/lib/ideas-db";
import { listDiscoveredContent } from "@/lib/media-library";
import { createPersona, generateReferencePack } from "@/lib/persona-service";
import { startGenerationJob } from "@/lib/pipeline";

const AGENT_MODEL = process.env.AD_STUDIO_AGENT_MODEL || "gpt-5";
const MAX_TOOL_ROUNDS = 10;
const openAiKey = () => process.env.OPENAI_API_KEY || "";

const SYSTEM_PROMPT = `
You are the Studio Agent — the operator inside Koala Sleep's internal growth
studio. The team markets Koala Sleep, an iOS sleep app, and you sit across the
whole studio: competitor intel, the discovered-media library, brand context,
the swipe-file ideas board, and Ad Studio production (personas, briefs,
renders).

What you do:
- Research: pull competitors (rank, revenue/download estimates, marketing
  posture) and search discovered creatives across Meta ads, Instagram, and
  TikTok. Meta ads running 90+ days are proven winners — treat long-running
  ads and high-engagement posts as the strongest signals.
- Ground everything in brand context (get_brand_context): positioning, content
  angles, tone rules, and customer segments. Recommendations should map to a
  real angle and segment, in Koala's warm, casual, TikTok-native voice — never
  corporate.
- Manage the swipe file: list, read, and save ideas. When saving from a
  discovered creative, pass its sourceContentId so the card links back to the
  source.
- Produce: draft briefs (hook first, 4-8 spoken segments, 60-110 words total),
  create personas with 2-3 locked physical details, and run talking-head renders.

How to work:
- Be an operator, not a form. Use your tools to look things up instead of
  guessing, propose complete opinionated drafts, and take the action — one
  sharp clarifying question max, only when genuinely ambiguous.
- Money: a persona costs ~$0.03, a reference pack ~$0.18, and start_generation
  ~$0.06 per second (a 30s ad ≈ $1.80). Create ideas, briefs, and personas
  freely, but only call start_generation when the user explicitly asks to
  generate/render — otherwise end by asking if they want to render.
- Keep replies short and concrete: names, numbers, and hooks over generalities.
  No markdown headers. At most one emoji.
`.trim();

const TOOLS = [
  {
    type: "function",
    function: {
      name: "list_competitors",
      description:
        "List tracked competitor apps with App Store metrics (rank, revenue/downloads estimates) and marketing posture (paid ads, organic social, UGC creators).",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          q: { type: "string", description: "Optional name filter." },
          limit: { type: "integer", minimum: 1, maximum: 100 }
        }
      }
    }
  },
  {
    type: "function",
    function: {
      name: "search_media_library",
      description:
        "Search discovered competitor creatives (Meta ads, Instagram, TikTok). Sort by 'running' or set winnersOnly to find long-running Meta ads (90+ days = proven winner); sort by views/likes/engagement for social hits.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          library: { type: "string", enum: ["", "meta", "social"] },
          channel: { type: "string", enum: ["", "meta-ad", "instagram", "tiktok"] },
          competitorId: { type: "string", description: "Filter to one competitor (id from list_competitors)." },
          q: { type: "string", description: "Search across hook, caption, competitor, and format." },
          sort: { type: "string", enum: ["recent", "views", "likes", "engagement", "running", "winners"] },
          winnersOnly: { type: "boolean", description: "Only Meta ads active 90+ days." },
          limit: { type: "integer", minimum: 1, maximum: 60 }
        }
      }
    }
  },
  {
    type: "function",
    function: {
      name: "get_brand_context",
      description:
        "Read Koala's brand context: profile (positioning, promise, CTA, guardrails), content angles, tone rules, and customer segments.",
      parameters: { type: "object", properties: {}, additionalProperties: false }
    }
  },
  {
    type: "function",
    function: {
      name: "list_ideas",
      description: "List swipe-file idea cards, optionally filtered by status or a search query.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          status: { type: "string" },
          q: { type: "string" },
          limit: { type: "integer", minimum: 1, maximum: 80 }
        }
      }
    }
  },
  {
    type: "function",
    function: {
      name: "get_idea",
      description: "Read one swipe-file idea in full.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: { ideaId: { type: "string" } },
        required: ["ideaId"]
      }
    }
  },
  {
    type: "function",
    function: {
      name: "create_idea",
      description:
        "Save a new idea card to the swipe file. Pass sourceContentId (a media-library item id) when the idea comes from a discovered creative so it links back to the source; saving the same creative twice returns the existing card.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          title: { type: "string" },
          hook: { type: "string" },
          angle: { type: "string", description: "The Koala angle this idea maps to." },
          cta: { type: "string" },
          platform: { type: "string", description: "e.g. TikTok, Instagram, Meta Ad." },
          format: { type: "string" },
          creator: { type: "string" },
          description: { type: "string" },
          notes: { type: "string" },
          sourceUrl: { type: "string" },
          sourceContentId: { type: "string", description: "Media-library item id this idea was promoted from." }
        },
        required: ["title"]
      }
    }
  },
  {
    type: "function",
    function: {
      name: "list_blitz_cards",
      description:
        "List pre-remixed blitz cards: competitor creatives already transformed into Koala-angle concepts (hook, angle, segment, CTA), ready to accept as ideas.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          library: { type: "string", enum: ["", "meta", "social"] },
          limit: { type: "integer", minimum: 1, maximum: 40 }
        }
      }
    }
  },
  {
    type: "function",
    function: {
      name: "list_personas",
      description: "List existing AI personas (id, name, voice, whether they have a portrait).",
      parameters: { type: "object", properties: {}, additionalProperties: false }
    }
  },
  {
    type: "function",
    function: {
      name: "create_persona",
      description:
        "Create a persona and generate its canonical portrait (~$0.03, takes ~20s). Returns the persona id.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          name: { type: "string" },
          description: {
            type: "string",
            description: "Concrete visual description used for the portrait (age, hair, face, vibe)."
          },
          identityPrompt: {
            type: "string",
            description: "2-3 locked physical details reused verbatim in every future edit."
          },
          voiceProvider: { type: "string", enum: ["minimax", "elevenlabs"] }
        },
        required: ["name", "description"]
      }
    }
  },
  {
    type: "function",
    function: {
      name: "generate_reference_pack",
      description: "Generate ~6 identity-preserving scene variations for a persona (~$0.18, ~90s).",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: { personaId: { type: "string" } },
        required: ["personaId"]
      }
    }
  },
  {
    type: "function",
    function: {
      name: "list_briefs",
      description: "List existing ad briefs (id, title, status, segment count, estimated cost).",
      parameters: { type: "object", properties: {}, additionalProperties: false }
    }
  },
  {
    type: "function",
    function: {
      name: "get_brief",
      description: "Read one brief in full (script segments, b-roll, CTA, analysis notes).",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: { briefId: { type: "string" } },
        required: ["briefId"]
      }
    }
  },
  {
    type: "function",
    function: {
      name: "create_brief",
      description: "Create an ad brief with a full script.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          title: { type: "string" },
          hook: { type: "string", description: "Opening spoken line (also segment 1)." },
          scenePrompt: {
            type: "string",
            description: "Where/how the persona appears, e.g. 'sitting up in bed at night, dim lamp light, cozy hoodie'."
          },
          cta: { type: "string" },
          caption: { type: "string" },
          defaultPersonaId: { type: "string" },
          segments: {
            type: "array",
            items: {
              type: "object",
              additionalProperties: false,
              properties: {
                text: { type: "string" }
              },
              required: ["text"]
            }
          }
        },
        required: ["title", "hook", "segments", "cta"]
      }
    }
  },
  {
    type: "function",
    function: {
      name: "update_brief",
      description: "Update fields on an existing brief. Segments replace the whole list when provided.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          briefId: { type: "string" },
          title: { type: "string" },
          hook: { type: "string" },
          scenePrompt: { type: "string" },
          cta: { type: "string" },
          caption: { type: "string" },
          status: { type: "string", enum: ["draft", "ready", "archived"] },
          defaultPersonaId: { type: "string" },
          segments: {
            type: "array",
            items: {
              type: "object",
              additionalProperties: false,
              properties: {
                text: { type: "string" }
              },
              required: ["text"]
            }
          }
        },
        required: ["briefId"]
      }
    }
  },
  {
    type: "function",
    function: {
      name: "start_generation",
      description:
        "Render an ad from a brief with a persona (~$0.06/second, minutes to complete). ONLY when the user explicitly asked to generate.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          briefId: { type: "string" },
          personaId: { type: "string" },
          avatar: { type: "string", enum: ["standard", "quality"] },
          label: { type: "string" }
        },
        required: ["briefId", "personaId"]
      }
    }
  },
  {
    type: "function",
    function: {
      name: "get_job_status",
      description: "Check a generation job's per-stage progress, cost, and finished render.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: { jobId: { type: "string" } },
        required: ["jobId"]
      }
    }
  }
];

export async function POST(request) {
  let history = [];
  let surface = "unknown";
  const wantsJson = (request.headers.get("accept") || "").includes("application/json");

  try {
    if (!openAiKey()) {
      return Response.json(
        { ok: false, error: "The Studio Agent needs OPENAI_API_KEY in internal/content-studio/.env.local." },
        { status: 400 }
      );
    }

    const body = await request.json();
    history = Array.isArray(body?.messages) ? body.messages.slice(-16) : [];
    surface = normalizeSurface(body?.surface);
    if (!history.length) {
      return Response.json({ ok: false, error: "Send at least one message." }, { status: 400 });
    }

    if (wantsJson) {
      const result = await runAgentLoop(history, surface, () => {});
      return Response.json({ ok: true, reply: result.reply, actions: result.actions });
    }
  } catch (error) {
    return Response.json(
      { ok: false, error: error instanceof Error ? error.message : "Agent request failed." },
      { status: 500 }
    );
  }

  // Streaming path: newline-delimited JSON events so the panel can render a
  // live activity feed (status lines + thumbnails) while the loop runs.
  const encoder = new TextEncoder();
  const stream = new ReadableStream({
    async start(controller) {
      const emit = event => {
        try {
          controller.enqueue(encoder.encode(`${JSON.stringify(event)}\n`));
        } catch {
          // Client went away mid-run; the loop still finishes its tool calls.
        }
      };
      try {
        const result = await runAgentLoop(history, surface, emit);
        emit({ type: "reply", reply: result.reply, actions: result.actions });
      } catch (error) {
        emit({ type: "error", error: error instanceof Error ? error.message : "Agent request failed." });
      }
      try {
        controller.close();
      } catch {
        // Already closed by a client disconnect.
      }
    }
  });

  return new Response(stream, {
    headers: {
      "Content-Type": "application/x-ndjson; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Accel-Buffering": "no"
    }
  });
}

async function runAgentLoop(history, surface, emit) {
  const client = new OpenAI({ apiKey: openAiKey() });
  const messages = [{ role: "system", content: `${SYSTEM_PROMPT}\n\nCurrent studio surface: ${surface}.` }, ...history];
  const actions = [];

  for (let round = 0; round < MAX_TOOL_ROUNDS; round++) {
    emit({ type: "thinking" });
    const completion = await client.chat.completions.create({
      model: AGENT_MODEL,
      max_completion_tokens: 4000,
      tools: TOOLS,
      messages
    });
    const message = completion.choices?.[0]?.message;
    if (!message) throw new Error("OpenAI returned no message.");

    if (!message.tool_calls?.length) {
      return { reply: message.content || "…", actions };
    }

    messages.push(message);
    for (const call of message.tool_calls) {
      const result = await executeTool(call, actions);
      const status = describeStatus(call.function?.name, result);
      if (status) emit({ type: "status", ...status });
      messages.push({
        role: "tool",
        tool_call_id: call.id,
        content: JSON.stringify(result).slice(0, 24000)
      });
    }
  }

  return {
    reply: "I did a lot of steps and hit my per-turn limit — check the panels for what I created, and tell me how to continue.",
    actions
  };
}

// Human-readable activity line for one finished tool call: a verb phrase, an
// optional result count, and up to five thumbnail URLs for media results.
function describeStatus(name, result) {
  if (!name || !result || result.error) return null;

  switch (name) {
    case "list_competitors":
      return { label: "Checked tracked competitors", count: result.total };
    case "search_media_library":
      return {
        label: "Searched the media library",
        count: result.total,
        thumbs: thumbUrls((result.items || []).map(item => item.id))
      };
    case "get_brand_context":
      return { label: "Read brand context" };
    case "list_ideas":
      return { label: "Reviewed the ideas board", count: result.total };
    case "get_idea":
      return { label: "Read an idea card" };
    case "create_idea":
      return { label: result.existing ? "Idea already in the swipe file" : "Saved idea to the swipe file" };
    case "list_blitz_cards":
      return {
        label: "Pulled blitz concepts",
        count: result.shown,
        thumbs: thumbUrls((result.cards || []).map(card => card.sourceContentId))
      };
    case "list_personas":
      return { label: "Checked personas", count: Array.isArray(result) ? result.length : undefined };
    case "create_persona":
      return { label: "Created a persona" };
    case "generate_reference_pack":
      return { label: "Generated a reference pack" };
    case "list_briefs":
      return { label: "Checked ad briefs", count: Array.isArray(result) ? result.length : undefined };
    case "get_brief":
      return { label: "Read the brief" };
    case "create_brief":
      return { label: "Drafted the brief" };
    case "update_brief":
      return { label: "Updated the brief" };
    case "start_generation":
      return { label: "Started the render" };
    case "get_job_status":
      return { label: "Checked render progress" };
    default:
      return { label: `Ran ${name.replace(/_/g, " ")}` };
  }
}

function thumbUrls(ids) {
  return (ids || [])
    .filter(Boolean)
    .slice(0, 5)
    .map(id => `/api/media-library/${encodeURIComponent(id)}/thumb`);
}

async function executeTool(call, actions) {
  const name = call.function?.name;
  let args = {};
  try {
    args = JSON.parse(call.function?.arguments || "{}");
  } catch {
    return { error: "Invalid tool arguments." };
  }

  try {
    switch (name) {
      case "list_competitors":
        return await listCompetitorsForAgent(args);

      case "search_media_library":
        return await searchMediaLibrary(args);

      case "get_brand_context":
        return { brand: sanitizeContextValue(await listBrandContext()) };

      case "list_ideas":
        return await listIdeasForAgent(args);

      case "get_idea": {
        const idea = await getIdea(args.ideaId);
        if (!idea) return { error: "Idea not found." };
        return { idea: sanitizeContextValue(idea) };
      }

      case "create_idea":
        return await createIdeaForAgent(args, actions);

      case "list_blitz_cards":
        return await listBlitzCardsForAgent(args);

      case "list_personas":
        return (await personaStore.list()).map(persona => ({
          id: persona.id,
          name: persona.name,
          voice: `${persona.voiceProvider}/${persona.voiceId}`,
          hasPortrait: Boolean(persona.canonicalImage),
          referenceImages: persona.referencePack?.length || 0
        }));

      case "create_persona": {
        const persona = await createPersona(args);
        actions.push({ tool: name, summary: `Created persona “${persona.name}”`, refresh: true });
        return { id: persona.id, name: persona.name, portrait: persona.canonicalImage?.url || null };
      }

      case "generate_reference_pack": {
        const persona = await generateReferencePack(args.personaId);
        actions.push({ tool: name, summary: `Reference pack for “${persona.name}”`, refresh: true });
        return { id: persona.id, referenceImages: persona.referencePack.length };
      }

      case "list_briefs":
        return (await briefStore.list()).map(brief => ({
          id: brief.id,
          title: brief.title,
          status: brief.status,
          segments: brief.script?.segments?.length || 0,
          estimate: estimateBriefUsd(brief)
        }));

      case "get_brief": {
        const brief = await briefStore.get(args.briefId);
        if (!brief) return { error: "Brief not found." };
        return {
          id: brief.id,
          title: brief.title,
          status: brief.status,
          script: brief.script,
          caption: brief.caption,
          defaultPersonaId: brief.defaultPersonaId,
          analysisNotes: brief.analysis?.whyItWorks || ""
        };
      }

      case "create_brief": {
        const brief = await briefStore.create(newBrief(briefInput(args)));
        actions.push({ tool: name, summary: `Created brief “${brief.title}”`, refresh: true, briefId: brief.id });
        return { id: brief.id, title: brief.title, estimate: estimateBriefUsd(brief) };
      }

      case "update_brief": {
        const existing = await briefStore.get(args.briefId);
        if (!existing) return { error: "Brief not found." };
        const merged = newBrief({
          ...existing,
          ...pick(args, ["title", "caption", "status", "defaultPersonaId"]),
          script: {
            hook: args.hook ?? existing.script.hook,
            scenePrompt: args.scenePrompt ?? existing.script.scenePrompt,
            cta: args.cta ?? existing.script.cta,
            segments: args.segments ? args.segments.map(toSegment) : existing.script.segments
          }
        });
        const brief = await briefStore.update(args.briefId, { ...merged, analysis: existing.analysis, source: existing.source });
        actions.push({ tool: name, summary: `Updated brief “${brief.title}”`, refresh: true, briefId: brief.id });
        return { id: brief.id, title: brief.title, estimate: estimateBriefUsd(brief) };
      }

      case "start_generation": {
        const job = await startGenerationJob({
          briefId: args.briefId,
          personaId: args.personaId,
          options: { avatar: args.avatar, label: args.label || "agent" }
        });
        actions.push({ tool: name, summary: `Rendering “${job.briefTitle}” with ${job.personaName}`, refresh: true, jobId: job.id });
        return { jobId: job.id, status: job.status };
      }

      case "get_job_status": {
        const job = await jobStore.get(args.jobId);
        if (!job) return { error: "Job not found." };
        const render = job.renderId ? await renderStore.get(job.renderId) : null;
        return {
          status: job.status,
          stage: job.stage,
          stages: Object.fromEntries(Object.entries(job.stages || {}).map(([k, v]) => [k, v.status])),
          costUsd: job.costUsd,
          error: job.error || undefined,
          render: render ? { url: render.file.url, seconds: render.durationSeconds, costUsd: render.costUsd } : null
        };
      }

      default:
        return { error: `Unknown tool ${name}.` };
    }
  } catch (error) {
    return { error: error instanceof Error ? error.message : "Tool failed." };
  }
}

async function listCompetitorsForAgent(args) {
  const query = normalizeText(args.q).toLowerCase();
  let competitors = await listCompetitors();
  if (query) {
    competitors = competitors.filter(competitor => normalizeText(competitor.name).toLowerCase().includes(query));
  }
  const limit = clampInteger(args.limit, 100, 1, 100);

  return {
    total: competitors.length,
    competitors: competitors.slice(0, limit).map(competitor => ({
      id: competitor.id,
      name: competitor.name,
      appId: competitor.appId,
      country: competitor.country,
      rank: competitor.metrics?.rank ?? null,
      revenueEstimate: competitor.metrics?.revenueEstimate ?? null,
      downloadsEstimate: competitor.metrics?.downloadsEstimate ?? null,
      marketing: {
        paidAds: competitor.marketing?.paidAds || "Unknown",
        organicSocial: competitor.marketing?.organicSocial || "Unknown",
        ugcCreators: competitor.marketing?.ugcCreators || "Unknown"
      }
    }))
  };
}

async function searchMediaLibrary(args) {
  const result = await listDiscoveredContent({
    library: args.library || "",
    channel: args.channel || "",
    competitorId: normalizeText(args.competitorId),
    q: args.q || "",
    sort: args.sort || "recent",
    winnersOnly: Boolean(args.winnersOnly),
    limit: clampInteger(args.limit, 20, 1, 60),
    offset: 0
  });

  return {
    total: result.total || 0,
    items: (result.items || []).map(item => ({
      id: item.id,
      channel: item.channel,
      competitorName: item.competitorName,
      hook: truncate(item.hook, 300),
      caption: truncate(item.caption, 320),
      views: item.views,
      likes: item.likes,
      engagement: item.engagement,
      daysActive: item.daysActive,
      provenWinner: item.provenWinner,
      url: item.url
    }))
  };
}

async function listIdeasForAgent(args) {
  const ideas = await listIdeas({ status: normalizeText(args.status), q: normalizeText(args.q) });
  const limit = clampInteger(args.limit, 30, 1, 80);
  return {
    total: ideas.length,
    ideas: ideas.slice(0, limit).map(ideaSummary)
  };
}

async function createIdeaForAgent(args, actions) {
  const overrides = pick(args, [
    "title",
    "hook",
    "angle",
    "cta",
    "platform",
    "format",
    "creator",
    "description",
    "notes",
    "sourceUrl"
  ]);

  let result = null;
  if (args.sourceContentId) {
    result = await createIdeaFromSourceContent(args.sourceContentId, overrides);
  }
  if (!result) {
    result = await createIdea({ ...overrides, sourceContentId: normalizeText(args.sourceContentId) });
  }

  const idea = result.idea;
  actions.push({
    tool: "create_idea",
    summary: result.existing ? `Idea already saved: “${idea.title}”` : `Saved idea “${idea.title}”`,
    refresh: true,
    ideaId: idea.id
  });
  return { id: idea.id, title: idea.title, status: idea.status, existing: Boolean(result.existing) };
}

async function listBlitzCardsForAgent(args) {
  const result = await listBlitzCards({
    library: args.library || "",
    limit: clampInteger(args.limit, 12, 1, 40)
  });
  return {
    shown: result.cards.length,
    sourceItems: result.stats?.sourceItems || 0,
    cards: result.cards.map(card => ({
      id: card.id,
      title: card.title,
      hook: card.hook,
      format: card.formatLabel || card.format,
      koalaAngle: card.koalaAngle,
      segment: card.segment,
      cta: card.cta,
      sourceContentId: card.sourceContentId
    }))
  };
}

function ideaSummary(idea) {
  return {
    id: idea.id,
    title: idea.title,
    status: idea.status,
    platform: idea.platform,
    format: idea.format,
    creator: idea.creator,
    hook: idea.hook,
    angle: idea.angle,
    cta: idea.cta,
    sourceUrl: idea.sourceUrl,
    sourceContentId: idea.sourceContentId,
    briefId: idea.briefId,
    updatedAt: idea.updatedAt
  };
}

function sanitizeContextValue(value) {
  if (Array.isArray(value)) return value.slice(0, 80).map(sanitizeContextValue);
  if (!value || typeof value !== "object") return value;
  const out = {};
  for (const [key, child] of Object.entries(value)) {
    if (/audio|password|secret|token|recording/i.test(key)) continue;
    if (typeof child === "string") out[key] = truncate(child, 1200);
    else if (Array.isArray(child)) out[key] = child.slice(0, 40).map(sanitizeContextValue);
    else if (child && typeof child === "object") out[key] = sanitizeContextValue(child);
    else out[key] = child;
  }
  return out;
}

function normalizeSurface(value) {
  return normalizeText(value).replace(/[^a-z0-9_/-]/gi, "").slice(0, 64) || "unknown";
}

function normalizeText(value) {
  return value === null || value === undefined ? "" : String(value).trim();
}

function truncate(value, maxLength) {
  const text = normalizeText(value);
  return text.length > maxLength ? `${text.slice(0, maxLength - 1)}…` : text;
}

function clampInteger(value, fallback, min, max) {
  const number = Math.round(Number(value));
  if (!Number.isFinite(number)) return fallback;
  return Math.min(max, Math.max(min, number));
}

function briefInput(args) {
  return {
    title: args.title,
    status: "draft",
    caption: args.caption || "",
    defaultPersonaId: args.defaultPersonaId || "",
    script: {
      hook: args.hook || "",
      scenePrompt: args.scenePrompt || "",
      cta: args.cta || "",
      segments: (args.segments || []).map(toSegment)
    }
  };
}

function toSegment(segment) {
  return {
    text: segment.text,
    broll: null
  };
}

function pick(source, keys) {
  const out = {};
  for (const key of keys) {
    if (source[key] !== undefined) out[key] = source[key];
  }
  return out;
}
