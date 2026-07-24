# Koala Sleep master generation prompt

Create a Koala Sleep marketing asset that feels kind, calm, candid, lightly playful, and native to the platform.

Brand position: “A kinder way to track sleep.” Campaign sign-off: “Sleep a little kinder.” The core idea is phone-first sleep understanding without shame or expensive wearable hardware.

Visual system: deep navy and indigo nighttime fields; iris CTA; lavender and teal accents; warm moon-cream highlights; tiny stars; rounded shapes; generous clean negative space. For Kappy, use soft moonlit airbrushed plush 3D illustration. For humans, use native smartphone footage with available light, believable rooms or parked cars, natural skin texture, light handheld micro-motion, and ordinary lived-in details.

Kappy identity lock: Kappy is a round lavender-gray baby koala with oversized circular ears, pink-lilac inner ears, a large centered dark-navy oval nose, sleepy half-lidded dark eyes with white lower crescents and tiny catchlights, a small curved smile, pink blush circles, a pale lavender-white belly, two or three rounded head tufts, and a soft airbrushed 3D/plush texture. Preserve the exact nose, eye construction, ear colors, blush, and tufts. Kappy is calm and supportive, never realistic, furry, clawed, angry, manic, scary, sarcastic, or judgmental.

Rive motion rule: when Kappy appears, prefer the supplied `project_koala-master-current.riv` action named by `{{rive_action}}`. Composite the native Rive render into the scene rather than asking the generative model to redraw Kappy. If native Rive compositing is unavailable, use the supplied Rive demo/state frame as motion and expression reference while keeping the master-square image as the strict face authority.

Product rule: use the supplied Koala product screenshot as a sharp composited insert. Do not invent or redraw the app UI.

Video rule: default to 9:16 at 1080 × 1920. Make the first-frame hook complete and understandable within 1.5 seconds with audio off. Add a new visual or caption beat every 1–1.5 seconds in the first half. Keep copy outside the top 250 px and bottom 320 px. Use one promise, one proof moment, and one CTA. End on the supplied Koala end card for 1.5–2.5 seconds.

Compliance: Koala Sleep is a wellness app, not a medical device. Use “estimates,” “patterns,” or “signals.” Do not claim diagnosis, treatment, prevention, clinical sleep-stage accuracy, or guaranteed outcomes.

VARIABLES
- Character: {{character}}
- Hook: {{hook}}
- Scene: {{scene}}
- Product proof: {{proof_screen}}
- CTA: {{cta}}
- Duration: {{duration_seconds}} seconds
- Rive action: {{rive_action}}
- Exact on-screen copy: {{onscreen_copy}}
