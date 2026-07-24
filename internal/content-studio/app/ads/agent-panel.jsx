"use client";

import { useEffect, useRef, useState } from "react";

const SUGGESTIONS = [
  "Create a persona: a tired new dad in his mid-30s who finally fixed his sleep",
  "Draft a 30s brief about doomscrolling at 2am, with app b-roll cutaways",
  "Rewrite my latest brief's hook — punchier, more specific",
  "Render the latest ready brief with my newest persona"
];

export default function AgentPanel({
  onAction,
  surface = "ads",
  suggestions = SUGGESTIONS,
  title = "Studio Agent",
  description = "Describe the ad you want — personas, scripts, and renders come back.",
  intro = "Skip the forms. Try:",
  placeholder = "Ask for a persona, a script, a render…"
}) {
  const [messages, setMessages] = useState([]);
  const [input, setInput] = useState("");
  const [busy, setBusy] = useState(false);
  const [activity, setActivity] = useState([]);
  const [thinking, setThinking] = useState(false);
  const scrollRef = useRef(null);

  useEffect(() => {
    const el = scrollRef.current;
    if (el) el.scrollTop = el.scrollHeight;
  }, [messages, busy, activity, thinking]);

  async function send(text) {
    const content = String(text || "").trim();
    if (!content || busy) return;
    const nextMessages = [...messages, { role: "user", content }];
    setMessages(nextMessages);
    setInput("");
    setBusy(true);
    setActivity([]);
    setThinking(true);
    const turnActivity = [];
    try {
      const response = await fetch("/api/agent", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          surface,
          messages: nextMessages.map(m => ({ role: m.role, content: m.content }))
        })
      });
      const contentType = response.headers.get("content-type") || "";
      if (!response.ok || contentType.includes("application/json")) {
        // Pre-stream validation errors (and any JSON fallback) land here.
        const data = await response.json().catch(() => ({}));
        if (!response.ok || data?.ok === false) {
          throw new Error(data?.error || `Agent failed (${response.status})`);
        }
        finishTurn(data.reply, data.actions || [], turnActivity);
        return;
      }

      // Activity-feed stream: newline-delimited JSON events.
      const reader = response.body.getReader();
      const decoder = new TextDecoder();
      let buffer = "";
      let reply = null;
      let done = false;
      while (!done) {
        const chunk = await reader.read();
        done = chunk.done;
        buffer += decoder.decode(chunk.value || new Uint8Array(), { stream: !done });
        const lines = buffer.split("\n");
        buffer = done ? "" : lines.pop();
        for (const line of lines) {
          if (!line.trim()) continue;
          let event = null;
          try {
            event = JSON.parse(line);
          } catch {
            continue;
          }
          if (event.type === "status") {
            turnActivity.push(event);
            setActivity([...turnActivity]);
            setThinking(false);
          } else if (event.type === "thinking") {
            setThinking(true);
          } else if (event.type === "reply") {
            reply = event;
          } else if (event.type === "error") {
            throw new Error(event.error || "Agent request failed.");
          }
        }
      }
      if (!reply) throw new Error("The agent stream ended before a reply arrived.");
      finishTurn(reply.reply, reply.actions || [], turnActivity);
    } catch (error) {
      setMessages(current => [
        ...current,
        {
          role: "assistant",
          error: true,
          activity: turnActivity,
          content:
            /quota|billing|OPENAI_API_KEY/i.test(error.message)
              ? `${error.message}\n\nThe agent runs on your OpenAI key — top up credits at platform.openai.com and try again.`
              : error.message
        }
      ]);
    } finally {
      setBusy(false);
      setActivity([]);
      setThinking(false);
    }
  }

  function finishTurn(reply, actions, turnActivity) {
    setMessages(current => [
      ...current,
      { role: "assistant", content: reply, actions, activity: turnActivity }
    ]);
    if (actions?.length && onAction) onAction(actions);
  }

  return (
    <>
      <aside className="agentDock" aria-label={title}>
        <header className="agentHead">
          <span className="agentBadge" aria-hidden="true">✦</span>
          <div>
            <h2>{title}</h2>
            <p>{description}</p>
          </div>
        </header>

        <div className="agentScroll" ref={scrollRef}>
          {messages.length === 0 ? (
            <div className="agentIntro">
              <p className="agentIntroLead">{intro}</p>
              {suggestions.map(suggestion => (
                <button key={suggestion} type="button" className="agentSuggestion" onClick={() => send(suggestion)}>
                  {suggestion}
                </button>
              ))}
            </div>
          ) : (
            messages.map((message, index) => (
              <div key={index} className={message.role === "user" ? "agentTurn fromUserTurn" : "agentTurn"}>
                {message.activity?.length ? <ActivityFeed steps={message.activity} /> : null}
                <div
                  className={`agentMsg ${message.role === "user" ? "fromUser" : "fromAgent"}${message.error ? " isError" : ""}`}
                >
                  <div className="agentBubble">
                    <p>{message.content}</p>
                    {message.actions?.length ? (
                      <div className="agentActions">
                        {message.actions.map((action, actionIndex) => (
                          <span key={actionIndex} className="agentActionChip">✓ {action.summary}</span>
                        ))}
                      </div>
                    ) : null}
                  </div>
                </div>
              </div>
            ))
          )}
          {busy ? (
            <div className="agentTurn" aria-label="Agent is working">
              {activity.length ? <ActivityFeed steps={activity} /> : null}
              {thinking || !activity.length ? (
                <div className="agentFeedLine agentThinkingLine">
                  <span className="agentSpinner" aria-hidden="true" />
                  <span className="agentThinkingText">Thinking…</span>
                </div>
              ) : null}
            </div>
          ) : null}
        </div>

        <form
          className="agentComposer"
          onSubmit={event => {
            event.preventDefault();
            send(input);
          }}
        >
          <input
            value={input}
            onChange={event => setInput(event.target.value)}
            placeholder={busy ? "Working…" : placeholder}
            disabled={busy}
            aria-label="Message the Studio Agent"
          />
          <button type="submit" className="agentSend" disabled={busy || !input.trim()}>
            ↑
          </button>
        </form>
      </aside>
      <style>{agentPanelCss}</style>
    </>
  );
}

// Superscale-style live activity feed: one line per finished tool call with a
// muted verb phrase, a bold count, and a strip of overlapping thumbnails.
function ActivityFeed({ steps }) {
  return (
    <div className="agentFeed">
      {steps.map((step, index) => (
        <div className="agentFeedLine" key={index}>
          <span className="agentFeedLabel">{step.label}</span>
          {Number.isFinite(step.count) ? <span className="agentFeedCount">· {step.count} items</span> : null}
          {step.thumbs?.length ? (
            <span className="agentFeedThumbs">
              {step.thumbs.map((thumb, thumbIndex) => (
                <img
                  key={thumbIndex}
                  src={thumb}
                  alt=""
                  loading="lazy"
                  onError={event => {
                    event.currentTarget.style.display = "none";
                  }}
                />
              ))}
            </span>
          ) : null}
        </div>
      ))}
    </div>
  );
}

const agentPanelCss = `
.agentDock { position: sticky; top: var(--nav-h); align-self: start; height: calc(100dvh - var(--nav-h)); display: grid; grid-template-rows: auto minmax(0, 1fr) auto; border-left: 1px solid var(--line); background: var(--ink); color: #f2f2ef; }
.agentHead { display: flex; gap: 11px; align-items: center; padding: 17px 17px 14px; border-bottom: 1px solid rgba(242,242,239,.12); }
.agentBadge { width: 34px; height: 34px; display: grid; place-items: center; font-size: 15px; border-radius: 10px; background: rgba(242,242,239,.1); border: 1px solid rgba(242,242,239,.18); color: #fff; }
.agentHead h2 { font-size: 15px; font-weight: 640; color: #fff; letter-spacing: 0; }
.agentHead p { color: rgba(242,242,239,.55); font-size: 11.5px; line-height: 1.4; margin-top: 2px; }
.agentScroll { overflow-y: auto; padding: 15px 13px; display: grid; gap: 10px; align-content: start; }
.agentIntro { display: grid; gap: 7px; }
.agentIntroLead { color: rgba(242,242,239,.55); font-size: 12px; margin-bottom: 2px; }
.agentSuggestion { text-align: left; border: 1px solid rgba(242,242,239,.14); background: rgba(242,242,239,.05); color: #e9e9e5; border-radius: 10px; padding: 10px 12px; font-size: 12.5px; line-height: 1.45; transition: border-color 130ms ease, background 130ms ease; animation: fadeUp .3s ease both; }
.agentSuggestion:hover { border-color: rgba(242,242,239,.4); background: rgba(242,242,239,.1); }
.agentMsg { display: flex; animation: fadeUp .2s ease both; }
.agentMsg.fromUser { justify-content: flex-end; }
.agentBubble { max-width: 88%; border-radius: 12px; padding: 9px 12px; font-size: 13px; line-height: 1.5; }
.fromAgent .agentBubble { background: rgba(242,242,239,.07); border: 1px solid rgba(242,242,239,.1); color: #eceae4; border-bottom-left-radius: 4px; }
.fromUser .agentBubble { background: #f2f2ef; color: var(--ink); font-weight: 500; border-bottom-right-radius: 4px; }
.agentMsg.isError .agentBubble { border-color: rgba(217,106,87,.5); color: #f0aa9b; white-space: pre-line; }
.agentBubble p { margin: 0; white-space: pre-line; }
.agentActions { display: grid; gap: 5px; margin-top: 8px; }
.agentActionChip { font-size: 11px; font-family: var(--font-mono); color: #9fd8c9; background: rgba(13,117,102,.18); border: 1px solid rgba(13,117,102,.4); border-radius: 7px; padding: 4px 8px; width: fit-content; }
.agentTurn { display: grid; gap: 6px; }
.agentTurn.fromUserTurn { justify-items: end; }
.agentFeed { display: grid; gap: 5px; padding: 1px 2px; }
.agentFeedLine { display: flex; align-items: center; gap: 6px; min-height: 20px; font-size: 12px; line-height: 1.4; animation: agentFeedIn 200ms ease both; }
.agentFeedLabel { color: rgba(242,242,239,.58); }
.agentFeedCount { color: #f2f2ef; font-weight: 640; font-variant-numeric: tabular-nums; white-space: nowrap; }
.agentFeedThumbs { display: inline-flex; align-items: center; margin-left: 2px; }
.agentFeedThumbs img { width: 20px; height: 20px; object-fit: cover; border-radius: 6px; border: 1.5px solid var(--ink); background: rgba(242,242,239,.1); animation: agentFeedIn 200ms ease both; }
.agentFeedThumbs img + img { margin-left: -7px; }
.agentThinkingLine { color: rgba(242,242,239,.58); }
.agentThinkingText { animation: agentThinkingPulse 1.4s ease-in-out infinite; }
.agentSpinner { width: 12px; height: 12px; flex-shrink: 0; border-radius: 50%; border: 1.5px solid rgba(242,242,239,.25); border-top-color: rgba(242,242,239,.85); animation: agentSpin 700ms linear infinite; }
@keyframes agentFeedIn { from { opacity: 0; transform: translateY(4px); } to { opacity: 1; transform: translateY(0); } }
@keyframes agentSpin { to { transform: rotate(360deg); } }
@keyframes agentThinkingPulse { 0%, 100% { opacity: .55; } 50% { opacity: 1; } }
.agentComposer { display: flex; gap: 8px; padding: 12px 13px 15px; border-top: 1px solid rgba(242,242,239,.12); }
.agentComposer input { flex: 1; border: 1px solid rgba(242,242,239,.18); border-radius: 10px; background: rgba(242,242,239,.06); color: #f2f2ef; padding: 10px 12px; font-size: 13px; min-height: 40px; outline: none; transition: border-color 130ms ease; }
.agentComposer input::placeholder { color: rgba(242,242,239,.4); }
.agentComposer input:focus { border-color: rgba(242,242,239,.5); box-shadow: none; }
.agentSend { width: 40px; height: 40px; flex-shrink: 0; border-radius: 10px !important; border: none !important; background: #f2f2ef !important; color: var(--ink) !important; font-size: 16px; font-weight: 700; }

@media (max-width: 1180px) {
  .agentDock { position: relative; top: 0; height: auto; max-height: 500px; border-left: none; border-top: 1px solid var(--line); }
}
`;
