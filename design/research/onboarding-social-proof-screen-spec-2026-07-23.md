# Onboarding subtask 08 — verified social-proof screen

Date: 2026-07-23

Status: implementation-ready shell; intentionally blocked from flow integration until Koala-specific evidence is supplied and approved.

## Evidence audit

No repository source currently supports a Koala testimonial, Koala App Store rating, user count, download count, or measured sleep outcome.

- `marketing/appstore-copy.md` contains product positioning and a “WHY PEOPLE LOVE KOALA” feature list. It does not contain customer quotations, rating data, or outcomes.
- `DEPLOYMENT_CHECKLIST.md` still lists the App Store Connect app record and beta recruitment as incomplete.
- `marketing/appstore-review/` contains subscription-review screenshots, not customer reviews or ratings.
- `COMPETITOR-INTELLIGENCE-REPORT.md` contains ratings and review counts for competitors. Those figures must never be attributed to Koala.
- Generated UGC concepts and fictional personas under `marketing/ai-creative-system/` are creative references, not testimonials.
- Existing App Store screenshots, product screenshots, mascot art, and Rive files prove only that product surfaces/assets exist. They do not substantiate adoption or outcomes.

## Safe publication protocol

The production flow must omit this step unless exactly one evidence package passes review. Never show a “coming soon,” zero-review, fake quote, seeded number, or competitor statistic in its place.

An evidence package must contain:

1. Final, concise display copy.
2. Evidence kind: permissioned testimonial, App Store rating snapshot, or measured outcome report.
3. A retained source artifact/reference.
4. Evidence date and applicable storefront/cohort.
5. Written publication approval. Testimonials additionally need an attribution choice and release/permission record.
6. Product/legal review for claims that imply sleep or health improvement.

The implementation exposes only provenance-specific factories:

- `permissionedTestimonial(...)`
- `appStoreRating(...)`
- `measuredOutcome(...)`

Each rejects blank copy/references and invalid rating values/counts. There is no default initializer, demo fixture, preview quote, or fallback proof. The factories improve auditability but cannot establish truth; the retained evidence and human approval remain required.

## Recommended screen

Placement: after the product mechanism has been explained and before the commitment ask. In the current sequence, insert it after `sleepAid` and before `commitment`. This makes proof answer “does this feel credible?” immediately before the user is asked to commit.

Copy structure:

- Eyebrow, evidence-specific: for example, an approved label such as “APP STORE RATING” or “SHARED WITH PERMISSION.”
- Headline: one short approved framing line, ideally no more than 45 characters.
- Proof: exactly one concise testimonial, one rating plus review count/storefront, or one measured outcome plus cohort.
- Disclosure: always visible, generated from provenance.
- CTA: owned by `OnboardingView`, not the standalone proof component.

Do not mix multiple proof types, show fractional stars that disagree with the numeric rating, use “verified” as a decorative badge, or translate a testimonial without approval of the translated quote.

## Layout and behavior

- Use `VerifiedSocialProofView(content:)` inside the existing onboarding scroll area.
- Keep the existing onboarding progress header, ambient background, transition, and primary CTA.
- The component uses semantic fonts, scalable graphic dimensions, vertical expansion, and no forced line limits on proof copy.
- VoiceOver combines the proof and its disclosure into one ordered label. Decorative graphic elements are hidden.
- Reduce Motion freezes the gentle halo/orbit state at a clean first frame.
- Long copy should scroll through the parent onboarding `ScrollView`; do not shrink testimonial text to unreadable sizes.

## Exact graphic/animation asset request

Ask the user to generate or approve this asset after the evidence type is chosen, because the hero composition must reflect the real proof rather than a generic claim.

Canvas and export:

- Master: 1536 × 1536 px, square, transparent background, Display P3 if available.
- Static fallback: transparent PNG, same canvas, clean first frame.
- Motion: transparent Rive artboard named `SocialProof`, 2.8–3.6 second seamless loop, 60 fps authoring.
- Safe area: keep all meaningful art inside the central 1,260 × 1,260 px; no text, ratings, numbers, logos, or source badges baked into art.
- Visual weight: composition must remain readable at approximately 156 points wide on iPhone.

Composition by approved evidence:

- Testimonial: Kobi/Kappy centered, gently holding a single warm paper/message card; two abstract lavender/teal quote shapes orbit behind it. Do not depict a real reviewer unless their likeness is explicitly licensed.
- App Store rating: Kobi/Kappy beneath five abstract golden star lights; no Apple logo, rating number, review count, or App Store badge inside the illustration.
- Measured outcome: Kobi/Kappy walking toward a soft sunrise along three stepping stones; avoid charts or upward arrows that imply a stronger result than the approved statement.

Motion:

- Mascot breathes/blinks once.
- Supporting shapes drift no more than 8–12 px and settle.
- One soft highlight travels across the focal object.
- No bounce loop, confetti, particle shower, rapidly rotating stars, or fabricated UI.
- Reduce Motion uses the static PNG/first frame with no opacity pulsing.

Suggested filenames:

- `onboarding_social_proof_testimonial.riv` / `.png`
- `onboarding_social_proof_rating.riv` / `.png`
- `onboarding_social_proof_outcome.riv` / `.png`

## Integration points

Once evidence is approved:

1. Add a `socialProof` case after `sleepAid` in the private `OnboardingStep`.
2. Add `socialProofStep` to `currentStepView`.
3. Construct `VerifiedSocialProofContent` from the approved evidence package. If construction returns `nil`, omit the step; do not force unwrap.
4. Add `social_proof` to `analyticsName`, approved CTA copy to `ctaTitle`, and a palette adjacent to `sleepAid`.
5. Update onboarding snapshot coverage and expected step counts.
6. Add the final art through the project’s generated source/resource path. Do not hardcode testimonial or rating text into the graphic.

This subtask intentionally does not edit `OnboardingView.swift` or `project.pbxproj`.
