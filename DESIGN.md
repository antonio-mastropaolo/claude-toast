# Claude Toast — Visual & Motion Spec (v5 — Blueprint / Spine + Idle Motion)

Direction: **Blueprint / Spine, alive.** v5 preserves the entire v4 identity — dark slab, 0.5pt hairline bracket frame, accent corner registration ticks, vertical spine wordmark, asymmetric industrial chip with a 4-dot dot-matrix accent column, bracketed `[ I·NN ]` registration mark, dashed dividers — and layers continuous idle micro-motion onto it so the toast reads as a *working instrument panel*, not a printed card. Every animation is part of the blueprint vocabulary already established. Nothing is bolted on.

The motion is sourced from a **single shared `TimelineView` ticker** at ~30Hz inside `ToastView.body`. There are no `NSTimer`s, no `withAnimation(.repeatForever)` chains, no per-effect timers. One clock drives every effect; SwiftUI coalesces frames when nothing is on-screen.

What's new vs v4:

- **Corner-tick sweep.** The 4 accent corner ticks brighten in sequence, like a radar/registration head moving clockwise around the frame. Each level has its own circuit period.
- **Dot-matrix scan / pulse per level.** The 4 dots inside the chip stop being a static accent column and now have level-specific behavior — descending scan for info, ascending for success, synchronized pulse for warning/error.
- **Live registration counter.** `[ I·NN ]` advances once per second from its initial second-of-minute, reinforcing the read of a "live" instrument.
- **Drifting dashed dividers.** The dashed body and footer dividers march left-to-right (positive only) on success/warning/error, at level-specific speeds.
- **Spine shimmer.** A faint vertical highlight band passes along the spine wordmark every N seconds.
- **Chip-sheen breathing.** The chip's diagonal top sheen drifts by ~2pt on an N-second sine, like a slow specular wobble.
- **Footer dot breathe.** Low-amplitude accent-dot opacity breathe in the footer (period 3s), syncing the visual rhythm across the toast.
- **Progress barber-pole.** When `progress != nil && progress < 1.0`, diagonal white stripes (`+plusLighter @ 18%`) drift across the fill at ~18pt/s, reading as in-progress work.

What stayed exactly the same (DO NOT break):

- Dark slab, `#0B0B0E → #050507` shell, `#0E0F13 → #06070A` sub-card. No glass, no material.
- Single contained contact shadow. No exterior color bloom. `shadowBleed` unchanged at **12pt/side (24 total)**.
- Public `ToastView` API. Same initializer, same `ToastLevel`.
- v4 layout, typography, colors. The motion lives inside the existing geometry — no element moved.
- Reduce-motion and high-contrast paths.
- Entrance: spring `response 0.55, damping 0.72`, offsetX `420 → 0`. Reduce-motion entrance: fade only.

---

## 1. Geometry, Typography, Colors

Unchanged from v4. See sections 1–4 of the v4 spec — they apply verbatim. The motion layer sits *inside* the existing layout and does not change any token, size, or padding.

---

## 2. Motion (rewritten — replaces v4 §10)

### 2.1 Architecture

- **One shared `TimelineView`** inside `ToastView.body`, schedule `.periodic(from: appearedAt, by: 1.0/30.0)`.
- `appearedAt` is set in `onAppear` so `elapsed = ctx.date - appearedAt` is the time-since-first-appearance.
- Every per-frame value (corner alpha, dot opacity, sheen offset, shimmer phase, dash phase, barber-pole phase, registration counter) is derived as a pure function of `elapsed`. No `@State` is updated per frame.
- **Reduce-motion path**: the timeline schedule switches to `.periodic(by: 3600)` (effectively never re-fires) and `elapsed` is hard-coded to `0`. All time-dependent values collapse to their base ("static v4") state.

### 2.2 Effect catalog

| Effect | Driver | Period (info / success / warning / error) | Amplitude |
|---|---|---|---|
| **Corner-tick sweep** | `elapsed / sweepPeriod` | 12s / 8s / 4s / 2s | tick alpha base 0.55 → peak 0.95 (HC: 0.85 → 1.00) |
| **Dot-matrix scan / pulse** | `elapsed / dotScanPeriod` | 4s / 2.4s / 1.6s / 1.0s | dot opacity 0.55–1.0 (info/success scan), 0.65↔1.0 (warning pulse), 0.50↔1.0 (error pulse) |
| **Chip-sheen breathe** | sin(2π·elapsed / P) | 7s / 5s / 3s / 2s | sheen translation ±2pt x, ±1.2pt y |
| **Spine shimmer band** | `elapsed / shimmerPeriod` | 7s / 6s / 4.5s / 3s | band travels y ∈ [-20%, 120%] of column height; white @55% inside accent mask, `+plusLighter` |
| **Dashed-divider drift** | `elapsed × dashDrift` | 0 / 6 / 12 / 22 pt/s (info holds still) | path translation modulo 4pt (dash period) |
| **Footer dot breathe** | sin(2π·elapsed / 3) | 3s (all levels) | accent opacity ~0.55–1.0 (per level) |
| **Live registration counter** | `floor(elapsed)` | 1s tick | `(base + ⌊elapsed⌋) mod 100` formatted `%02d` |
| **Progress barber-pole** | `elapsed × 18` | ~0.44s per stripe across (when `0 < progress < 1`) | white @18% diagonal stripes, `+plusLighter` |

### 2.3 Per-level character (summary)

- **Info — calm.** 12s corner sweep, descending dot scan, no dash drift, slowest chip breathe, slowest shimmer. Reads as steady, idle telemetry.
- **Success — confirming.** 8s sweep, ascending dot scan (bottom → top, like a check climbing), gentle dash drift @ 6pt/s, mid-paced shimmer.
- **Warning — urgent.** 4s sweep, synced dot pulse (1.0 ↔ 0.65 @ 1.6s — same as v4), dash drift @ 12pt/s. The full set runs faster but stays under "alarm" threshold.
- **Error — alarming.** 2s sweep (head visibly racing around the frame), fast synced dot pulse (1.0 ↔ 0.50 @ 1.0s), dash drift @ 22pt/s, fastest shimmer. Everything is operating at the upper edge of "barely-tasteful-motion".

### 2.4 Entrance / interaction motion (unchanged from v4)

- Entrance: offsetX `420 → 0`, opacity `0 → 1`, spring `response 0.55, damping 0.72`.
- Hover: scale → 1.012.
- Press: scale → 0.985, release → `onDismiss`.
- Exit: caller-managed (offsetX → 120, opacity → 0, scale → 0.98, ease-in 0.22s).

### 2.5 Reduce-motion behavior

When `accessibilityReduceMotion` is on:

- Timeline schedule effectively disabled (`.periodic(by: 3600)`), `elapsed` clamped to `0`.
- Corner ticks at flat base alpha (no sweep).
- Dot-matrix at flat opacity 1.0 (no scan or pulse).
- Chip sheen static (no breathe).
- Spine shimmer **not rendered** at all.
- Dashed dividers static (no drift).
- Footer dot static at 1.0.
- Registration counter frozen at initial second-of-minute (deterministic per toast, as v4).
- Progress barber-pole **not rendered**; the fill is a flat gradient.
- Entrance falls back to a 0.18s fade (already wired).
- Hover scale change suppressed.

The static fallback is visually identical to v4. Nothing is missing; everything just stops.

---

## 3. Material Stack (unchanged)

Same back-to-front order as v4 §4. The motion modifies values on existing layers; it does not add new layers to the stack.

---

## 4. New / modified Swift types

| Type | Conformance | Notes |
|---|---|---|
| `DriftingDashedRule` | `Shape` (`animatableData: Double`) | New. Phase-shifted horizontal line. Stroked with `StrokeStyle(dash:[2,2])` to produce a marching dashed rule. Path is extended ±2 periods beyond the visible rect so endpoint pop is never visible. |
| `BarberPole` | `Shape` (`animatableData: Double`) | New. Diagonal stripe fill used inside the progress trough. Phase shifts the stripe origin; the stripe slant equals the rect's height. |
| `AsymRoundedRect` | `InsettableShape` | Carried from v4 with the fix in place: `var insetAmount: CGFloat = 0`, `func inset(by:) -> AsymRoundedRect` returns a copy with accumulated inset. `path(in:)` clamps radii to half the inset rect's smaller side. |
| `NoiseOverlay` | `View` | Unchanged from v4. |

No new tokens, no new colors, no new fonts.

---

## 5. Accessibility (rewritten — replaces v4 §11/§13 motion notes)

- `@Environment(\.accessibilityReduceMotion)` gates every continuous effect.
- High-contrast (`colorSchemeContrast == .increased`) keeps v4 contrast behavior: brackets `8.5% → 22%`, ticks `accent @ 55% → 85%`, spine `92% → 100%`, dashed dividers `12% → 26%`, dots `2.5pt → 3.5pt`. The spine shimmer is suppressed under high-contrast (it relies on a soft white overlay that would muddy a high-contrast read).
- VoiceOver: accessibility label/hint unchanged — animations don't add semantic noise.

---

## 6. Performance / budget

- One `TimelineView` per `ToastView`. Inside the closure: a handful of `sin`/`mod`/`abs` calls per frame plus path geometry that SwiftUI's diff already handles efficiently.
- No `@State` mutations per frame → no view-graph invalidation cascade.
- 30Hz target. At 4 stacked toasts, total work is ~120 closure invocations/sec — well within budget.
- Reduce-motion path is effectively zero ongoing cost (the schedule fires once per hour).

---

## 7. ToastView Contract (UNCHANGED public API)

```swift
public struct ToastView: View {
    public init(
        title: String,
        body: String? = nil,
        level: ToastLevel = .info,
        iconSystemName: String? = nil,
        progress: Double? = nil,
        meta: String? = nil,
        onDismiss: (() -> Void)? = nil
    )
}

public enum ToastLevel { case info, success, warning, error }
```

Behavior delta vs v4:
- The `[ I·NN ]` registration mark now advances once per second from the initial second-of-minute. Under reduce-motion it stays frozen at the initial value (same behavior as v4).
- When `progress` is non-nil and `< 1.0`, the progress fill animates with a barber-pole overlay (suppressed under reduce-motion).
- All other behavior identical to v4.

---

## 8. Host-side notes (UNCHANGED)

- `shadowBleed` stays at **12pt/side (24 total)**. The motion layer does not extend visual bounds.
- Frame width: `360 + 24`. Min content height `92pt`.
- Window: `.clear` background, `isOpaque = false`, `hasShadow = false`, level `.floating`.
- Anchor: top-right of `visibleFrame`, 20pt from top, 20pt from trailing.
