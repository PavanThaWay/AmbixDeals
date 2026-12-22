# AmbixDeals

The Foundation-only deals wire codec shared between **Ambix Station** and **Ambix
Daisho** (and, later, other Ambix apps). It has zero dependencies — no Firebase, no
UIKit/SwiftUI, no app-module imports — so it compiles and unit-tests on any platform,
including Linux CI.

## What's in here

Extracted **byte-identical** from `AmbixStationCore` (Ambix Station repo) on
2026-07-28, via `git show origin/main:<path>` so every moved file is a provable
copy of the Station blob at extraction time:

| File | Moved from (Station, `origin/main`) |
|---|---|
| `Sources/AmbixDeals/Money.swift` | `Sources/AmbixStationCore/Money.swift` |
| `Sources/AmbixDeals/FirestoreValue.swift` | `Sources/AmbixStationCore/Relay/FirestoreValue.swift` |
| `Sources/AmbixDeals/MirrorWrite.swift` | `Sources/AmbixStationCore/Relay/MirrorWrite.swift` |
| `Sources/AmbixDeals/Deal.swift` | `Sources/AmbixStationCore/Offers/Deal.swift` |
| `Sources/AmbixDeals/DealDraft.swift` | `Sources/AmbixStationCore/Offers/DealDraft.swift` |
| `Sources/AmbixDeals/DealDraft+MirrorEmitting.swift` | `Sources/AmbixStationCore/Offers/DealDraft+MirrorEmitting.swift` |
| `Sources/AmbixDeals/DraftValidation.swift` | `Sources/AmbixStationCore/Offers/DraftValidation.swift` |
| `Sources/AmbixDeals/DealsSettings.swift` | `Sources/AmbixStationCore/Contracts/DealsSettings.swift` |
| `Sources/AmbixDeals/CostFloorPolicy.swift` | **split out** of `Sources/AmbixStationCore/Offers/DealEvaluation.swift` (the `CostFloorPolicy` struct + its doc comment only — the engine file itself, and everything else in it, stays in Station) |

`CostFloorPolicy.swift` is the one file in this package with any hand-authored
content beyond a straight copy: it is the exact `CostFloorPolicy` type + doc comment
block lifted out of `DealEvaluation.swift`, wrapped only in `import Foundation`.
Nothing else changed.

Test files moved alongside their types (import line changed to
`@testable import AmbixDeals`; no other edits):

| File | Moved from |
|---|---|
| `Tests/AmbixDealsTests/MoneyTests.swift` | `Tests/AmbixStationCoreTests/MoneyTests.swift` |
| `Tests/AmbixDealsTests/DealCodecTests.swift` | `Tests/AmbixStationCoreTests/Offers/DealCodecTests.swift` |
| `Tests/AmbixDealsTests/DealDraftTests.swift` | `Tests/AmbixStationCoreTests/Offers/DealDraftTests.swift` (includes the 65-test encode↔decode lockstep sweep) |
| `Tests/AmbixDealsTests/DealsSettingsTests.swift` | `Tests/AmbixStationCoreTests/DealsSettingsTests.swift` |

Engine-adjacent tests (`DealEngine*Tests.swift`, `DealTraceTests.swift`,
`RefundMoneyTests.swift`) stay in Station — they exercise types (`DealEngine`,
`RefundMoney`, `DealCartLine`, …) that are not part of this package.

## Grouped promotions (0.9.0)

Five kinds are read into `Deal.grouped` (a `GroupedPromotion`): `itemOffer`,
`quantityGroup`, `mixGroup`, `buyGetGroup`, `slotBundle`. `Deal.discount` stays
`.unsupported(kind:)` for all five, so every existing "never fire, never edit, never
offer" gate keeps working; `Deal.groupedKind` names the kind even when `grouped` is nil.
`Deal.revision` is the edit counter the server's write path bumps (nil when absent or unusable).

The decode is strict. One invalid field makes `grouped` nil; the `Deal` still decodes
and lists. S1's TypeScript `wire.ts` copies this table exactly.

| kind | mode | required (non-null) | must be null or absent | `perPurchaseCap` |
|---|---|---|---|---|
| itemOffer | salePrice, amountOff | cents, unitCount, targets | percent, groupSize, buyQuantity, getQuantity, slots | null or absent |
| itemOffer | percentOff | percent, targets | cents, unitCount, groupSize, buyQuantity, getQuantity, slots | null or absent |
| quantityGroup, mixGroup | percentOff | percent, groupSize, targets | cents, unitCount, buyQuantity, getQuantity, slots | optional |
| quantityGroup, mixGroup | fixedTotal | cents, unitCount, groupSize, targets | percent, buyQuantity, getQuantity, slots | optional |
| buyGetGroup | percentOff | percent, buyQuantity, getQuantity, targets | cents, unitCount, groupSize, slots | optional |
| slotBundle | fixedTotal | cents, slots | percent, unitCount, groupSize, buyQuantity, getQuantity, targets | optional |

Any other (kind, mode) pair, or an unknown mode, is invalid. Ranges: `cents` 1...10,000,000;
`percent` 1...99; `unitCount`, `buyQuantity`, `getQuantity`, `perPurchaseCap`, slot
`quantity` and slot `unitCount` 1...999; `groupSize` 2...999; `slots` 1...20 entries.
Numbers must be JSON integers. `targets` carries all four keys (`productIds`, `categories`,
`allProducts`, `excludedProductIds`) with exactly one selector active. A slot needs a
non-empty `label`, its own `unitCount` and its own `targets`.

Rules S1's TypeScript copy must also follow:

- No `targets` key may be null (`productIds`, `categories`, `allProducts` and
  `excludedProductIds` are all required, and a null or missing one is refused).
- Unknown keys are ignored at every level: `discount`, `targets`, a category and a slot.
- "Non-empty" means length above 0. A whitespace-only id, label or category name is
  accepted, and nothing is trimmed.
- A whole-number double (`10.0`, `1e1`) counts as an integer. `12.5` and `"3"` do not.
- An empty-string category `docId` is accepted.
- A missing `mode` is refused, like an unknown one.

A grouped doc stays decodable and inert under 0.8.0 when S3 writes it the way spec 8.1
says: `name` is a string, `isActive` is a boolean, `marginFloorOverrideCents` is `null`,
there is no `memberDiscount`, top-level `scope` is `{type: "products", ids: []}`, and
`print` is absent. On BOTH versions a wrong-typed top-level field, or an unknown
`channel` or `audience`, drops the whole row. A `channel` of `both`, `online` or absent,
an `audience` of `employee`, and a lowercase `couponCode` all still list, and stay inert,
on 0.8.0.

Plain-words phrases for lists: `displayName`, `offerPhrase` and `targetPhrase`.

Source-compatible with 0.8.0: no new `DealDiscount` or `DraftDiscount` cases, and the new
`Deal` init parameters are defaulted. Rebuilding a `Deal` field by field still compiles, but
silently drops `grouped` and `revision`.

## Stored-number bounds (0.10.0)

`Deal`'s decode holds every number a v1 discount carries to what the promotion editors
(the Portal composer and `DealDraft`) accept:

- Money (`fixedPrice.price`, `flatAmountOff.amount`, `unlockAmountOffCart.amount`,
  `bundle.bundlePrice`, every `tieredQty` tier `unitPrice`): $0.00 to $100,000.00, judged on
  the rounded cents.
- Counts (`buyQty`, `bonusQty`, `tieredQty`/`mixedCase` tier `minQty`, `bundle` component
  `qty`): a whole number from 1 to 1,000,000 (`DraftValidation.maxQuantity`, the Portal's
  `MAX_QUANTITY`). A count is read as a number first, so `2.5` or `1e20` reaches the check.

A value outside its range makes THAT discount `.unsupported(kind:)`: the engine never fires
it and the Studio never edits it, while the deal still decodes and lists, so it is fixed or
paused in the Portal. A `memberDiscount` is read the same way (the base deal still applies).
A required key that is absent or not a number still fails the decode, as before.
`unlockBonusProduct.quantity` keeps its own 0...100,000 dormant reading. A stored
`minSubtotal` condition is clamped to $0.00...$100,000.00; `minQuantity` is unchanged.

Authoring: a count above 1,000,000 on any count field (the `minQuantity` condition included)
blocks the save with the new `DraftError.quantityTooLarge`, worded as the Portal words it:
"That number must be at most 1,000,000." **`DraftError` gains a case**, so a host's
exhaustive `switch` over it must add one (Station routes it to the discount section in the
same commit as its pin bump).

`DealsSettings.decode`: `allowBelowCost` and `dealsEngineEnabled` are on only for a genuine
boolean `true` (a number, even `1`, reads off), as the Portal and the server read them.
`bonusUnitFloorCents` is read as the Portal reads it: an exact integer >= 1 is kept, a
whole finite double >= 1 is kept (saturating at `Int.max` past Int64), anything else is 1.

No new wire key and no key removed: AmbixServer's `shapeGuard.ts` (key lists only) needs no
change. Release: minor bump to 0.10.0; Station and Daisho both re-pin to it.

## The case deal (0.11.0)

A new mode on `mixGroup`, `samePriceTotal`: any mix of packs at ONE shelf price fills a
group for a typed price.

| kind | mode | required (non-null) | must be null or absent | `perPurchaseCap` |
|---|---|---|---|---|
| mixGroup | samePriceTotal | cents, shelfCents, unitCount, groupSize, targets | percent, buyQuantity, getQuantity, slots | optional |

- `shelfCents` is the shelf price of one pack when the deal was made, 1 to 10,000,000. It
  is null or absent on every other kind and mode; a payload that carries it elsewhere is refused.
- `targets` must be a hand-picked list (`productIds` non-empty). A case deal on a category
  or on all products is refused.
- `offerPhrase` reads "Any 6 at $11.99 for $59.99 · 4-pack".

**`GroupedPromotionMode` gains a case**, so a host's exhaustive `switch` over it must add
one. A consumer on 0.10.0 throws "Unknown grouped mode": `grouped` is nil, the `Deal` still
decodes and lists, and the promotion prices nothing there. AmbixServer's `wire.ts` carries
the same row; its `shapeGuard.ts` (top-level key lists only) needs no change.
Release: minor bump to 0.11.0; Station and Daisho both re-pin to it.

## Mix & match or more (0.12.0)

A new mode on `mixGroup`, `percentOffOrMore`: once a sale holds `groupSize` of the list, every
one of them takes `percent` off. Plain `percentOff` counts in increments: with a group of 6, a
7th pays shelf price until the 12th.

| kind | mode | required (non-null) | must be null or absent | `perPurchaseCap` |
|---|---|---|---|---|
| mixGroup | percentOffOrMore | percent, groupSize, targets | cents, unitCount, shelfCents, buyQuantity, getQuantity, slots | **refused** |

- The deal is taken once, by every bottle, so it carries no most-times-in-one-sale.
- `offerPhrase` reads "Any 6 or more from this group, 10% off every one".

**`GroupedPromotionMode` gains a case**, so a host's exhaustive `switch` over it must add one.
A consumer on 0.11.0 throws "Unknown grouped mode": `grouped` is nil, the `Deal` still decodes
and lists, and the promotion prices nothing there. AmbixServer's `wire.ts` carries the same row.
Release: minor bump to 0.12.0; Station re-pins to it.

## Lockstep rules

- **This package is the single source of truth for the deals wire shape.** Station
  and Daisho must consume the *same* tagged version, never hand-copy these files
  again.
- The `DealDraftTests` encode→decode lockstep sweep lives here specifically so
  encode and decode can never silently drift from each other across a version bump.
- The grouped decode table above is part of that wire shape: change it only with a version bump here and in `wire.ts`.
- Any wire-shape change (new discount kind, new field, changed defaulting/clamping
  behavior) is a **version bump** here, not a silent edit downstream. Consumers pin
  by exact version or a narrow range — see Semver discipline below.
- Station keeps a contract test pinning the projector-facing shape
  (`discount.kind`, `payload`) so a package bump that changes the wire fails
  Station's CI, not the live store.
- The **ABSENT-vs-NULL** semantics in `DealDraft.mirrorWrite()` assume the caller
  writes with Firestore `setData(merge: true)`. Any consumer (Daisho included) that
  writes drafts through a plain `setData` or `updateData` will get different stored
  documents from the same `MirrorWrite` — build (or reuse) a merge-true renderer,
  don't assume.
- The decode engine matters as much as the codec: identical `Deal.init(from:)`
  behavior requires feeding it through an equivalent JSON bridge. That bridge now
  lives HERE, in `DealDocumentSanitizer` — see **Host-adapter contract** below.

## Host-adapter contract (READ THIS BEFORE WIRING UP A NEW APP)

`Deal` is a plain `Decodable`, so any host *could* feed it any `Decoder`. In practice
exactly one bridge is correct, and getting it wrong is **silent**: it yields a `Deal`
that decodes without error and carries a subtly wrong number.

```swift
// The whole contract, per document:
guard let deal = DealDocumentSanitizer.decodeDeal(rawDict, id: snapshot.documentID) else {
    continue   // skip this ONE doc — never drop the whole list
}
```

- **Always go through `DealDocumentSanitizer.decodeDeal(_:id:)`.** The Firestore SDK
  returns every number as an `NSNumber`, and serializing a *floating* `NSNumber`
  through `JSONSerialization` expands a clean `33.33` into the JSON text
  `33.329999999999998`. Money fields hide it (they round to the cent); **percent
  fields do not** — `flatPercentOff.percent`, `buyXGetYPercentOff.percentOff`,
  `unlockPercentOffCart.percent` and a `mixedCase` tier's `discountPercent` decode a
  dirty double into an equally dirty `Decimal`, echo it back into the editor, and
  persist it on the next save. This guard was an empirically confirmed production
  defect in Station before it moved here.
- **`doc.data(as: Deal.self)` is NOT equivalent.** Firestore's native decoder is not
  guaranteed to produce identical `Decimal`-typed fields. Don't use it for `Deal`.
- **Convert `Timestamp` → ISO-8601 string *before* calling.** This package has no
  Firebase dependency and cannot see a `Timestamp`; `JSONSerialization` cannot
  serialize one at all, so a document still carrying one decodes to `nil`. Use
  `FirestoreValue.iso8601` — the same formatter this package's writes emit.
- **A `nil` return means "skip this one document,"** never "drop the list." Deals are
  independent; one malformed doc must not take the store's whole pricing with it.
- **Writes:** every `MirrorWrite` this package produces assumes the host writes with
  `setData(fields, merge: true)`. See the ABSENT-vs-NULL rule above.

Station still owns its own copy of this bridge (`App/Deals/DealsStore.swift`) because
it also handles `Timestamp`. That copy once formatted its reboxing step via
`String(describing: NSNumber)` (`%0.16g` rather than shortest-round-trip, reboxing
`99.99` as `99.98999999999999`); Station fixed that in `483a8ad`, and both copies now
format through `String(Double)`/`String(Float)` and pass an already-exact
`NSDecimalNumber` straight through. The only remaining difference is that this
package's acceptance guard additionally requires the decimal's own text to round-trip
— belt-and-braces, not a wire difference. Folding Station onto
`DealDocumentSanitizer` is a follow-up, gated on the same owner-approved re-pin as any
other version bump.

## Local-override workflow (day-to-day Station/Daisho dev)

While iterating on both a consumer app and this package in the same session, don't
fight the pinned version — use SPM's local package override so edits here are
picked up immediately without a publish/tag/bump cycle:

**Xcode (Daisho, or Station's App target via its `.xcodeproj`):**
File → Packages → “AmbixDeals” → *Edit* (or drag a local checkout into
File → Add Package Dependencies… → *Add Local*). Xcode will build against your
local working copy instead of the pinned tag until you remove the override.

**Swift Package Manager CLI (Station's `Package.swift`, `swift build`/`swift test`):**
Add a local override in `~/Desktop/AmbixDeals` (or wherever you've checked it out)
via a `Package.swift` `dependencies` override, or use
`swift package edit AmbixDeals --path /path/to/local/AmbixDeals` inside the
consuming package to switch it to local-edit mode; `swift package unedit
AmbixDeals` to switch back to the pinned version.

**Before landing on `main` in any consumer**, remove the local override and confirm
the consumer still builds/tests green against the pinned tag — local overrides are
for active co-development only, never committed state.

## Semver discipline

- Tags are semver (`vMAJOR.MINOR.PATCH`), starting at `v0.1.0` for the initial
  extraction. This is a break from AmbixCore's history (milestone-string tags only,
  no version-based pinning) — a deliberate fix, not an oversight.
- Consumers pin by **exact version** (`.package(url:, exact: "0.1.0")`) or a narrow
  range once the API stabilizes. Never a floating branch or an unpinned local path
  on `main` — that's the exact failure mode (`../AmbixCore` symlink drift) this
  package exists to avoid.
- Any change to a wire-visible default, discriminator, or field name is at minimum a
  **minor** bump (and almost certainly needs a corresponding AmbixServer
  `shapeGuard` review, since the server polices the same `deals` documents
  server-side). Breaking a decode/encode contract is a **major** bump.
- Bump the tag only after `swift test` is green locally for this package; consumer
  repos re-pin and re-test on their own schedule, they do not float automatically.

## Mix & match or more at a sale price (0.14.0)

A new mode on `mixGroup`, `salePriceOrMore`: once a sale holds `groupSize` of the list in the deal's
pack size (`unitCount`), every one of them rings at `cents`. A product already at or under that price
saves nothing, so it is not in the deal and does not count toward `groupSize`.

| kind | mode | required (non-null) | must be null or absent | `perPurchaseCap` |
|---|---|---|---|---|
| mixGroup | salePriceOrMore | cents, unitCount, groupSize, targets | percent, shelfCents, buyQuantity, getQuantity, slots | **refused** |

- The deal is taken once, by every bottle, so it carries no most-times-in-one-sale.
- `offerPhrase` reads "Any 2 or more from this group, $10.00 each" (plus " · 4-pack" above one unit).

**`GroupedPromotionMode` gains a case**, so a host's exhaustive `switch` over it must add one.
A consumer on 0.13.0 throws "Unknown grouped mode": `grouped` is nil, the `Deal` still decodes
and lists, and the promotion prices nothing there. AmbixServer's `wire.ts` carries the same row.
Release: minor bump to 0.14.0; Station re-pins to it.

## Who funds a deal (0.13.0)

`Deal.paidBy` (`DealPaidBy?`) reads the top-level `paidBy` map: `{by:"store"}` or
`{by:"maker", maker, program}` with `program` one of `multiPack`, `buydown`, `coupon`,
`other`. The maker is trimmed and must be 1...40 characters. Anything malformed or absent
is nil (dropped, never refused: the deal still decodes); callers treat nil as the store.
The new `Deal.init` parameter is defaulted, so 0.13.0 is source-compatible with 0.12.0.

## Build

```
swift build --jobs 4
swift test --jobs 4
```

No dependencies, no Firebase, no unsafe compiler flags — this package is safe to
consume as a **remote** (git-pinned) SPM dependency, unlike `AmbixStationCore`
(which uses `-strict-concurrency=complete` via `unsafeFlags`, tolerated only for
local/Xcode package references).
