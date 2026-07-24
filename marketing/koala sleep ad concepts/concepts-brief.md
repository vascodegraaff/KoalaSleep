# Koala Sleep — Meta Ad Concepts Brief

**Prepared:** 2026-06-24
**Mascot:** Kappy, the koala 🐨 (in-app the user names their koala; default seen in builds: "Kobi")
**Positioning:** *A kinder way to track sleep.* No shame, no wearable, just your phone.
**Format default:** 9:16 vertical · 1080×1920 · MP4 · sound-on but legible muted · sub-2s hook · 10–20s

---

## 1. Why these concepts (competitor teardown summary)

We frame-by-frame analyzed 18 competitor assets (Finch, BitePal, Sleep Cycle, two foreign-language sleep apps). They all win with the same **gamified self-care tamagotchi playbook**. Five repeatable formats:

| # | Format | Who runs it | Why it works | Cost |
|---|---|---|---|---|
| A | **Found-audio / found-footage curiosity** — app records something funny, caption bubbles react | Sleep Cycle (ads 7, 8) | Curiosity + social proof, zero production | $ |
| B | **Animated mascot monologue** — 2D pet, pain-point captions, "and it's free" | Finch (ad 10) | Pure brand asset, infinitely remixable | $ |
| C | **Confession hook → app reveal → payoff → end card** | BitePal (ads base, 2–5) | Relatable 3s hook stops the scroll | $$ |
| D | **Fake-interactive demo** — "double tap to…" with tap cursor | Finch (ad 11) | Ad feels like the app | $ |
| E | **Tamagotchi nostalgia product shot** — mascot as a retro toy render | Finch flame static, BitePal star static | Pattern-interrupt + "they built a toy for X" | $$ |

Shared DNA across all of them: cute mascot · anti-shame / mental-health framing · "support should be free" · neurodiversity language · sub-2s hooks · deliberately rough, native-feeling production.

**Koala's unfair advantages against this set:**
1. **Kappy** gives us mascot parity with Finch/BitePal — and the app *already* has tamagotchi mechanics (hearts/lives, a moon streak counter).
2. **Real local sleep-audio recordings** (the "Snoring & talking" card) = the viral Sleep Cycle found-audio format, but it's our native feature.
3. A genuinely ownable wedge in the sleep category: **the anti-shame "no bad grades" sleep score** — nobody else in sleep owns "kind."

---

## 2. Production conventions (applies to every concept)

- **Safe zones:** keep text/CTA out of the top 250px and bottom 320px (Reels/Stories UI). Center captions in the middle third.
- **Hook rule:** the first frame must carry a complete, legible promise — assume zero audio.
- **Caption style:** TikTok-native — white text, black box, rounded; or iMessage-style grey/blue bubbles for found-audio.
- **Pacing:** new visual or caption beat every 1–1.5s. Never hold a static frame >2s in the first half.
- **End card:** 1.5–2.5s. Kappy + logo + one-line value prop + CTA button ("Track tonight, free" / "Meet Kappy"). Pastel Koala night-gradient background.
- **Variants:** every concept ships with 3–5 hook variants (first 2s only) for cheap creative testing.
- **Real screens to record (already in the build):** Home (Good evening + sleeping Kappy, hearts, streak, Start sleep), Sleep Mode (moon + Kappy, Sleep Aid "Rain on Leaves", big timer, slide to stop), Stats (big score "Rough night / right around your average", Time asleep/in bed, Wake-ups, **Snoring & talking** audio card), Trends, Challenges/streak board.

---

## 3. TIER 1 — ship first (cheapest + highest ceiling)

### Concept ① — "What Kappy heard last night" (Format A: found-audio)
**The one to build first.** It's just a screen-recording of Koala's own Snoring & Talking playback with reaction captions. Our exact feature, the proven viral format.

**Length:** 12s · **Sound:** ON (the actual recordings carry it)

| Time | Visual | On-screen text / caption | Audio / VO |
|---|---|---|---|
| 0.0–2.0s | Black screen, single line fades in | "POV: you check what your sleep app recorded last night 😴" | low ambient hum |
| 2.0–3.5s | Cut to Koala Stats → tap the **Snoring & talking** card; first audio clip waveform plays | bubble: "3:14 AM · Snoring 😮‍💨" | actual snore clip |
| 3.5–5.5s | Next clip auto-plays, waveform animates | bubble: "4:02 AM · Sleep talking…" | actual talking clip |
| 5.5–8.0s | Caption escalates over the playing clip | "wait — what did I SAY?? 😭" | clip continues |
| 8.0–10.0s | One more clip, reaction caption | "BRO. who am I at 4am 💀" | clip |
| 10.0–12.0s | Kappy pops up over the card, gentle smile | "no judgment though 🐨 — Koala just listens" | soft chime |
| End card | Kappy + logo | "Hear your nights. Free. No wearable." · **Track tonight →** | — |

**Hook variants (first 2s):** (a) "POV: you check what your sleep app recorded" · (b) "I didn't know I talked in my sleep until this app 😭" · (c) "things my koala caught me doing at 3am" · (d) "rating my own sleep talking" · (e) "my boyfriend said I snore. so I got receipts."
**Production:** screen-record on device (real audio), add caption bubbles in CapCut/Premiere. No actor, no set. **Can build today.**

---

### Concept ② — "Kappy's hot take" (Format B: animated mascot monologue)
Full-screen animated Kappy on a moonlit branch; caption beats hit a pain point; mascot gets sleepier/cuter. No footage.

**Length:** 15s · **Sound:** soft lo-fi bed + one VO read (optional)

| Time | Visual (animated Kappy) | On-screen caption |
|---|---|---|
| 0.0–1.5s | Kappy sits up on a branch under a big moon, blinks | "hot take for all my can't-sleep girlies 🌙" |
| 1.5–3.5s | Kappy rubs eyes | "if every sleep app makes you feel like you failed…" |
| 3.5–5.5s | Kappy tilts head, sympathetic | "you don't need a worse grade." |
| 5.5–7.5s | Kappy holds up a tiny glowing heart | "you need a kinder one." |
| 7.5–9.5s | Kappy curls a little, content | "so someone built a koala for that." |
| 9.5–12.0s | Kappy yawns, stars drift | "your score is never a punishment." |
| 12.0–13.5s | Kappy lies down, "z z z" floats up | "and it's free. no watch, no ring." |
| 13.5–15.0s | End card: Kappy asleep + logo | "Koala Sleep — sleep a little kinder. **Meet Kappy →**" |

**Hook variants:** swap line 1 for "hot take for all my bed rotting girlies" / "for everyone who dreads their sleep score" / "for people whose brain won't shut up at 2am."
**Production:** rig Kappy from `KoalaCharacter.png` (have idle/yawn/blink/sleep states from `design/koala-animation-state-flow.md`) in After Effects or Rive. Reusable master asset for many ads.

---

### Concept ③ — "A sleep score that doesn't shame you" (Format C: confession hook)
BitePal's exact structure (confession → reveal → payoff → end card), pointed at sleep guilt.

**Length:** 14s · **Sound:** ON, VO confession

| Time | Visual | On-screen text | VO |
|---|---|---|---|
| 0.0–3.0s | Tired person in bed, morning light, looking at phone | "every morning my old sleep app told me I failed 🫠" | "I'd wake up already feeling behind." |
| 3.0–4.0s | Quick flash of a harsh red "62 — Poor" style score (generic mock) | "again." | — |
| 4.0–7.0s | Cut to Koala: gentle big score, "Right around your average", Kappy beside it | "then I tried this one" | "this one doesn't grade me." |
| 7.0–9.0s | Scroll the calm Stats — time asleep, stages, no red shame | "it's just… kind?" | "it shows me what happened, gently." |
| 9.0–11.5s | Person smiles, sets phone down, calmer | "now I start the day calm, not behind." | — |
| 11.5–14.0s | End card: Kappy + logo | "Wake up knowing how you slept — no shame. **Try Koala free →**" | — |

**Hook variants:** "every sleep app makes me feel like I'm doing it wrong" / "POV: a sleep app that's actually nice to you" / "I deleted my sleep app because it stressed me out — got this instead."

---

### Concept ④ — "Don't let Kappy lose a heart" (Format D, app-grounded tamagotchi)
Uses the **real hearts/lives + moon-streak mechanic** already on the Home screen. This is our Finch-killer — a sleep tamagotchi.

**Length:** 12s · **Sound:** playful

| Time | Visual | On-screen text |
|---|---|---|
| 0.0–2.0s | Home screen, Kappy by the moon, 4 hearts + moon streak "10" — finger hovers | "your koala has a 10-night streak 🌙" |
| 2.0–4.0s | Zoom on the hearts | "skip your wind-down… and Kappy loses a heart 💔" |
| 4.0–6.0s | Tap "Start sleep" → Sleep Mode opens, Kappy tucks in | "all you do is start sleep before bed" |
| 6.0–8.0s | Morning: score + Kappy happy, streak ticks 10→11 | "wake up, streak goes up, Kappy's thriving" |
| 8.0–10.0s | Montage of streak/badges board | "tiny wins that actually stick" |
| 10.0–12.0s | End card | "A sleep tracker your koala keeps you honest with. **Free →**" |

**Hook variants:** "I'm only sleeping on time to keep my koala alive 😭" / "this app turned my bedtime into a tamagotchi" / "rate my 10-night koala streak."

---

### Concept ⑤ — "We built a tamagotchi for your sleep" (Format E: nostalgia render — STATIC + carousel)
**Length:** static image + optional 6s animated version

- **Visual:** photoreal 90s tamagotchi/keychain render on a pastel night-gradient background; on the pixel screen sits sleeping Kappy with "z z z" and a tiny sleep score.
- **Headline (on toy or above):** "The gentlest sleep app." 
- **Body:** "Track your nights, grow your koala, build calmer mornings. No shame. No wearable. Free."
- **Carousel variants:** 3 colorways (lavender night / sage / blush) + slide 2 = the real score screen + slide 3 = the Snoring & talking card.
- **Production:** 3D render (Blender/Spline) or AI-render of the toy, composite Kappy on screen. Mirrors BitePal's star-tamagotchi and Finch's flame-tamagotchi statics.

---

## 4. TIER 2 — additional angles grounded in our real features

### Concept ⑥ — "No $300 ring required" (objection-killer)
**Length:** 12s · Format: UGC + screen demo

| Time | Visual | Caption |
|---|---|---|
| 0.0–2.5s | Hand holds an Oura-style ring / a smartwatch, then tosses it on the bed | "you don't need a $300 ring to understand your sleep" |
| 2.5–4.5s | Phone placed face-down on the pillow, Sleep Mode glowing | "just put your phone here" |
| 4.5–7.0s | Morning: Stats score + sleep-stage curve (Deep/REM/Light) | "it maps your whole night from sound" |
| 7.0–9.5s | Snoring & talking card playback | "even catches snoring + sleep talk" |
| 9.5–12.0s | End card with Kappy | "Sleep tracking with the phone you already own. **Free →**" |

**Hooks:** "tossing my smart ring, here's why" / "the $0 alternative to a sleep wearable" / "I tracked my sleep with zero gadgets."

### Concept ⑦ — "Bed rotting but make it intentional" (trend-jack, Finch's exact audience)
**Length:** 13s · Format: animated Kappy or UGC-in-bed

| Time | Visual | Caption |
|---|---|---|
| 0.0–2.0s | Cozy duvet POV / Kappy burrowed in a blanket | "hot take for all my bed rotting girlies 🛌" |
| 2.0–4.0s | hold | "rotting is fine. being exhausted and not knowing why isn't." |
| 4.0–6.5s | Koala Stats, gentle score + wake-ups | "this just shows you why you're tired — kindly" |
| 6.5–9.0s | Wind-down habit check-in, Kappy approves | "one tiny habit a night, that's it" |
| 9.0–11.0s | Streak/heart payoff | "calmer mornings, no guilt trip" |
| 11.0–13.0s | End card | "Koala Sleep — rest without the pressure. **Free →**" |

### Concept ⑧ — "Rain on Leaves" (ASMR sleep-sound scroll-stopper)
**Length:** 10s · **Sound:** ON is the point

| Time | Visual | Caption |
|---|---|---|
| 0.0–2.0s | Macro rain-on-leaves footage, Sleep Aid picker overlay "Rain on Leaves ✓" | "the sound that puts me to sleep in 4 minutes 🌧️" |
| 2.0–5.0s | Sleep Mode active, Kappy by the moon, timer ticking | "Koala plays it, tracks your night, dims everything" |
| 5.0–8.0s | Slow zoom on sleeping Kappy | "and wakes you in your lightest sleep" |
| 8.0–10.0s | End card | "Sleep sounds + gentle tracking, free. **Meet Kappy →**" |

**Hooks:** rotate the sound ("brown noise" / "ocean" / "fan") to test which audio thumbnail wins.

### Concept ⑨ — "Other sleep apps vs Koala" (split-screen comparison)
**Length:** 12s · Format: side-by-side

- Left (red, stressful): generic harsh score, "POOR", 3am math, a wearable to charge. Right (calm, lavender): Kappy, gentle score, "right around your average", just a phone.
- Caption beats: "shames you ↔ encourages you" · "needs a $300 device ↔ just your phone" · "makes you feel behind ↔ makes you feel okay."
- End card: "Pick the kind one. **Koala Sleep, free →**"

### Concept ⑩ — "POV: a smart alarm that wakes you right" (feel-rested angle)
**Length:** 11s

| Time | Visual | Caption |
|---|---|---|
| 0.0–2.0s | Jarring alarm clock, person jolts awake (rough) | "tired of waking up feeling hit by a truck?" |
| 2.0–4.5s | Koala wake-window slider "06:50–07:15", Kappy | "Koala finds your lightest sleep in your wake window" |
| 4.5–7.5s | Gentle morning Sleep Mode → soft score | "wakes you gently, then shows your night" |
| 7.5–9.0s | Person stretches, actually rested | "I wake up… human now" |
| 9.0–11.0s | End card | "Smart wake, no wearable. **Free →**" |

### Concept ⑪ — "Rate my koala streak" (social-proof / streak flex)
**Length:** 10s · Screen-record. Show a long moon streak + full badge/Challenges board, hearts maxed. Caption: "30 nights of actually going to bed on time, all to keep a cartoon koala happy 😭 — rate the streak." Ends on Challenges board + CTA. (Mirrors Finch's "doing push-ups for my finch" absurd-devotion humor.)

### Concept ⑫ — "Why I built a gentle sleep app" (founder/authenticity)
**Length:** 18s · Talking-head or handwritten-notes-app screen-record. Honest story: "every sleep tracker I tried made my insomnia worse by grading me. so we built one that's kind — meet Kappy." Ends with the app + CTA. Authenticity angle that the polished competitors aren't running; good for retargeting / warm audiences.

### Concept ⑬ — Localized confessions (ES / PT / FR)
The competitors actively run Spanish ("mi mapache", "bajé 5 kilos") and French ("thérapie sonore avec la pluie"). Translate Concepts ① and ③ into ES + FR to hunt cheap CPMs. Keep Kappy, swap captions/VO. Start with ES (largest cheap-reach) then FR.

---

## 5. Build order & test plan

**Sprint 1 (this week, near-zero cost):** ① found-audio, ④ tamagotchi-hearts, ⑪ streak flex — all are screen-recordings of real features + captions.
**Sprint 2 (needs Kappy rig):** ② animated monologue, ⑦ bed-rotting, ⑧ Rain on Leaves.
**Sprint 3 (needs render/shoot):** ⑤ tamagotchi static, ③ confession UGC, ⑥ no-wearable, ⑨ comparison, ⑩ smart alarm, ⑫ founder.
**Always-on:** ⑬ localize the two best performers.

**Testing:** launch 3–5 concepts × 3–5 hook variants each as separate ad sets; judge on 3-sec hold rate + cost-per-install; kill bottom half at 48h; scale winners and spin new hook variants off them. Keep production deliberately native/rough — over-polished loses to this category.

---

## 6. Caption / hook bank (mix-and-match, sub-2s)

- "POV: you check what your sleep app recorded last night 😴"
- "I didn't know I talked in my sleep until this app 😭"
- "things my koala caught me doing at 3am 💀"
- "hot take for all my can't-sleep girlies 🌙"
- "every sleep app makes me feel like I failed. this one doesn't."
- "I'm only going to bed on time to keep my koala alive 😭"
- "you don't need a $300 ring to track your sleep"
- "rotting in bed is fine. not knowing why you're exhausted isn't."
- "the sound that puts me to sleep in 4 minutes 🌧️"
- "rate my 30-night koala streak"
- "a sleep app that's actually… nice to you?"
- "I deleted my sleep tracker because it stressed me out. got this instead."

---

## 7. Idea parking lot

### “Duolingo for sleep”

**Raw hook (saved verbatim):** “I love genz because what do you mean somebody made duolingo for sleep”

**Polished hook:** “I love Gen Z because what do you mean somebody made Duolingo for sleep?”

**Angle:** A creator-led observation that makes Koala Sleep feel like a charmingly absurd internet discovery: a mascot, streaks, emotional accountability, and tiny bedtime wins—essentially “Duolingo for sleep.” Open on the creator delivering the full hook quickly, then reveal Kobi and a populated sleep dashboard. Keep it observational and native rather than sounding like a brand claim.

**Status:** Saved for later.

---

## 8. TikTok slideshow concepts

**Format rule:** 6 slides · 9:16 · one short thought per slide · large text inside TikTok's safe zone · product reveal no later than slide 3 · use a currently trending low-key sound. The first slide should read like a post, not an ad.

### Slideshow A — “Duolingo for sleep” (build first)

| Slide | Visual | On-screen copy |
|---|---|---|
| 1 | Casual selfie or expressive creator photo | “I love Gen Z because what do you mean somebody made Duolingo for sleep?” |
| 2 | Kobi alone on a clean background | “like yes this tiny koala is emotionally invested in my bedtime” |
| 3 | Koala Sleep home screen | “he waits for me to start sleep 😭” |
| 4 | Streak/hearts detail | “and apparently I care more about his streak than my own health” |
| 5 | Populated dashboard showing **7h 50m** | “anyway… we got 7h 50m last night” |
| 6 | Kobi + app screen, small logo | “the app is Koala Sleep if you also need a bedtime supervisor 🐨” |

**Caption:** “not me being held accountable by a cartoon koala”  
**Comment prompt:** “what would your sleep mascot be?”

### Slideshow B — “Things that got me to sleep earlier”

| Slide | Visual | On-screen copy |
|---|---|---|
| 1 | Notes-app or camera-roll style cover | “things that got me to sleep earlier (none of them are melatonin)” |
| 2 | Phone outside the bed / dim room | “1. making bedtime feel like a tiny ritual” |
| 3 | Kobi home screen | “2. a koala who looks disappointed when I keep scrolling” |
| 4 | Start-sleep screen | “3. pressing one button so my brain knows the day is over” |
| 5 | Populated results screen | “4. seeing what actually happened instead of guessing” |
| 6 | Cozy Kobi visual | “unfortunately the cartoon koala worked” |

**Caption:** “the least serious solution was the one that stuck”

### Slideshow C — “My screen time has a natural predator”

| Slide | Visual | On-screen copy |
|---|---|---|
| 1 | Bright phone in a dark room | “my screen time finally has a natural predator” |
| 2 | Dramatic crop of Kobi | “this 4-inch koala” |
| 3 | Home screen / bedtime prompt | “every night he appears like ‘are we done here?’” |
| 4 | Start-sleep interaction | “and somehow that gets me to put my phone down” |
| 5 | Morning dashboard | “I hate that this is working” |
| 6 | Kobi asleep | “Koala Sleep: 1 · revenge scrolling: 0” |

**Caption:** “publicly defeated by a marsupial”  
**Comment prompt:** “what time does revenge bedtime procrastination get you?”

### Slideshow D — “The $300 ring alternative”

| Slide | Visual | On-screen copy |
|---|---|---|
| 1 | Hand holding an expensive-looking smart ring | “before you buy a $300 ring to tell you that you slept badly…” |
| 2 | Existing phone on bedside table | “try the phone you already own” |
| 3 | Koala Sleep start screen | “start sleep. put it down. that's it.” |
| 4 | Populated dashboard | “wake up to the useful part” |
| 5 | Kobi beside the results | “with significantly less judgment” |
| 6 | Product + mascot | “Koala Sleep — no wearable required” |

**Caption:** “keeping the ring money actually”

### Slideshow E — “Sleep app red flags / green flags”

| Slide | Visual | On-screen copy |
|---|---|---|
| 1 | Red flag graphic | “sleep app red flags that make me sleep worse” |
| 2 | Harsh generic score mockup | “calling one rough night a failure 🚩” |
| 3 | Wearable charging photo | “needing another device to charge 🚩” |
| 4 | Koala's gentle populated screen | “showing me what happened without scolding me ✅” |
| 5 | Kobi + streak | “making consistency feel like a game ✅” |
| 6 | App screen | “I picked the one with the koala” |

**Caption:** “sleep tracking should not give you performance anxiety”

### Slideshow F — “POV: your sleep app has lore”

| Slide | Visual | On-screen copy |
|---|---|---|
| 1 | Kobi close-up | “POV: your sleep app has lore now” |
| 2 | Another Kobi state | “he has moods” |
| 3 | Hearts/streak screen | “he has emotional stakes” |
| 4 | Sleeping state | “he has a bedtime” |
| 5 | Populated sleep results | “and somehow better sleep data than me” |
| 6 | Character + app | “meet Kobi, your sleep accountability koala” |

**Caption:** “apps peaked when they started giving us little guys”  
**Comment prompt:** “should we give him more lore?”

### First test batch

Produce **A, C, and E** first. They test three different sharing impulses: cultural observation, absurd mascot humor, and useful comparison. For each, test two covers while keeping slides 2–6 identical. Judge the organic posts on slide-2 continuation, full-carousel completion, saves, shares, and comments—not likes alone.
