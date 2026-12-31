# Framer Plugin Marketplace Requirements

Everything needed to ship a plugin to the Framer Marketplace. Docs claims re-verified against the live official pages 2026-07-13; the "observed" notes are first-hand submission experience (2026-06 to 2026-12).

> **How review actually works (2026-07).** The official help article states plugins are "published immediately after you submit them. There is no review process or waiting period" — and publication is indeed immediate. But an **automated post-publication code scan** reads the submitted zip's actual code, typically lands **within hours**, and can flag the plugin ("Needs Changes" + email) or pull a live listing; it also **re-scans periodically after publication**. The official plugin-requirements page frames the quality bar as *recommendations*, not rejection criteria — empirically, review enforces the security/permission subset of them, no code from third-party CDNs (seen 2026-08 to 2026-09), and a listing that says what the plugin sends off-device (seen 2026-11-23). Practical stance: **treat the recommendations as requirements and build for the scan.**

---

## Publishing Workflow

### Pack & Submit

```bash
npm run pack          # Generates plugin.zip at project root
```

1. Go to the Marketplace creator dashboard → **New Plugin** (current site naming: Marketplace → **Post > Plugin**)
2. Upload the generated `plugin.zip`
3. Fill in the listing form and submit

### Updates

Same workflow for updates:
```bash
npm run pack          # Regenerate zip with new code
```
Upload the new zip via the dashboard's **New Version** flow. Per the current docs you can upload new versions and edit plugin details at any time; expect the automated scan to re-read the whole zip on every upload, unchanged code included. Metadata edits (description, images) apply instantly.

What the update flow does in practice (seen first-hand on updates in 2026-11 and 2026-12):

- **The upload form has a field for a note to the reviewer.** Keep it to one short paragraph: what changed in this version, plus one sentence on remote code, credentials, permissions or data sent off-device only when the version touches them. A paid plugin's test license key goes in the same field.
- **A clean update is approved with no email.** The version goes live on upload and nothing arrives. A flag, or an approval with suggestions, comes by email within hours. A day without email means it passed.
- **The dashboard refuses a zip it has already seen**: "This exact plugin has already been uploaded". It is almost always the previous version's `plugin.zip` picked by mistake. Check the file's size or date before uploading.

### Submission identity — manifest id and name (learned live 2026-07-08)

- **The plugin's marketplace name comes from `framer.json`'s `name`, NOT the zip filename.** The New Plugin overlay has a display glitch showing the zip's filename in its "Name" field (Framer confirmed the bug) — don't rename the zip to compensate; upload `pack`'s default `plugin.zip`.
- **"Title failed validation" means the name is already taken** by another marketplace submission (client-side check, fires before any network request).
- **`framer.json`'s `id` (the API `manifestId`) is globally unique and BURNED by every NEW submission attempt that reaches the server, success or fail** (retry = 409 unique-constraint). Each fresh submission attempt needs a new id (`openssl rand -hex 3`) + repack. **Version updates are the exception: the New Version flow reuses the live record's id — never change it for an update**, or you create a different plugin.
- **A partial/failed submission leaves an ORPHAN plugin record** (200 on the API, null `slug`/`submittedAt`, absent from the dashboard) that blocks both the name and the manifestId until an API `DELETE` or Framer support clears it; a fresh id + fresh name sidesteps it.
- The Creator Dashboard list renders server-side and can look stale; confirm real state via `GET https://api.framer.com/site/v1/plugins/<pluginId>` from a logged-in framer.com console.

### The automated scan — what it checks

Publication is immediate; the scan verdict typically lands **within hours** (seen first-hand, 2026-06 to 2026-11), and re-scans hit already-published plugins. The rubric seen so far: `isAllowedTo()` on *every* protected API call, plugin-data size limits (2kB/entry), graceful failure on denied permissions, no commercial/license identifiers in the bundle, no credential read from or written to plugin data, no code from a third-party CDN in the plugin or on published sites, and a listing that names what the plugin sends off-device. Make the guards **explicit and greppable**; implicit/clever handling risks a flag.

> **Observed 2026-06 (a *published* plugin auto-pulled by a security re-scan — the same reviewer also runs post-publication):** the email cited "malicious/unsafe code." The actual greppable findings were: (1) **commercial/license identifiers in the client bundle** (LemonSqueezy store/product/variant IDs, checkout URL, and direct `api.lemonsqueezy.com` activate/validate calls) — the bundle is extractable, so move all license logic behind a backend the client calls; (2) the user's **API key stored in shared `collection.setPluginData`** (collaborator-readable) — keep secrets in `localStorage`, and have users re-enter an old key instead of reading it back out of plugin data (see 2026-11 below); (3) **one-time `framer.isAllowedTo()` checks + unwrapped `setPluginData` writes** — check `framer.isAllowedTo()` right next to every protected write, wrap the write in try/catch, and disable the UI with the reactive `useIsAllowedTo` hook. None of it was actually malicious — "harmful code" is the rubric's label for these patterns. Fix them proactively even if currently approved.

> **Observed 2026-07 (first-hand submission, "Needs Changes" within hours — confirms and sharpens the rubric):** the automated code review reads the ZIP's actual code and flagged protected operations "without consistently checking that the required permissions are available beforehand" even though the flows WERE gated at the UI level (reactive `useIsAllowedTo` disabling the CTA, distant early-return in the handler). What satisfies it, per protected call site: (1) an **explicit `framer.isAllowedTo()` check ADJACENT to the call** — not only a reactive hook far upstream; (2) **try/catch around the call** with clear user-facing failure copy (a silent early-return on a blocked click also reads as a failure to "handle gracefully"); (3) UI disabled when the permission is missing. **Dead/unreachable code performing ungated protected calls is review surface too** — the reviewer pattern-matches call sites, not reachability; delete parked code rather than argue it never runs. The same verdict asked to **"submit the original source files alongside the production bundle rather than only a minified build."** Treat that as a requirement, not a suggestion: `framer-plugin-tools pack` zips whatever `dist/` holds after the build script runs, so add `build.sourcemap: true` (Vite) plus a post-build step copying `src/` + configs + a build-repro README into `dist/source/`. Verify before submitting: grep the packed bundle — guards survive minification as `.isAllowedTo` property accesses; confirm zero commercial identifiers (sourcemaps and shipped sources included). A "Needs Changes" verdict is fixed via the dashboard's **New Version** flow on the same plugin record (same `framer.json` id — see "Submission identity" above), then reply to the review email so the team restores the listing.

> **Observed 2026-08 to 2026-09 (one canvas plugin, several review rounds on remote code: the rule narrowed each round, and earlier approvals did not hold):** the plugin previews a third-party runtime in its panel and inserts components that run that runtime on published sites.
> 1. **The plugin UI may run no code fetched at runtime.** A script loaded from a CDN URL pinned to a commit was rejected. Fix: vendor the file into the bundle and serve it same-origin, with its source and hash on record.
> 2. **Code on published sites must not come from a third-party CDN, pinned or not.** A commit-pinned jsDelivr import inside the inserted component was rejected one version after the same mechanism had been approved. Fix: host the code as a code file in a Framer project you own and import its version-pinned module URL.
> 3. **No configurable path to remote code.** A string prop feeding `import()` was rejected ("generated components can execute code from an arbitrary remote module"), whatever URL the plugin wrote into it. Hard-code the pinned URL inside the module and expose no prop or property control for it.
> 4. **A dynamic `import()` of a Framer-hosted, pinned module was rejected next** ("runtime code outside the reviewed package"), after versions using it had been approved. Fix: bundle the dependency into the hosted module itself. For a heavy file most users never need, the reviewer offered and accepted one lazy load from another Framer-hosted pinned module.
> 5. **A CDN load inside a vendored third-party library counts too**, "although the external dependency is version-pinned". The reviewer greps the served module for CDN hosts (`cdn.jsdelivr.net`, `unpkg.com`, `esm.sh`, `cdnjs.cloudflare.com`), comments included, since Framer keeps comments in compiled modules. Patch the library's URL to a Framer-hosted copy, and fail the build if a CDN host survives.
>
> Not every plugin has been held to this: one whose hosted components import a library from a pinned `esm.sh` URL passed in 2026-08 and again in 2026-11. Don't count on it, since the plugin above passed with the same mechanism it was later rejected for. The same reviews recommended **native `<button>` controls** with keyboard and focus support over `role="button"` divs, and wanted a destructive canvas action (replacing the selected node) to be its own explicit action behind a confirmation ([pitfalls.md](pitfalls.md) shows how to style native buttons).

> **Observed 2026-11 (five rejections across two paid CMS plugins, then two approvals: the credential rule widened and the scan re-reads old code):**
> 1. **A license key in project `framer.setPluginData()` is now rejected** as a credential every collaborator can read and reuse. The same code had passed earlier reviews, so "no credentials in shared plugin data" now covers license keys and activation ids, not only API keys. Fix: keep the license on your backend per Framer project ID, and keep only a non-secret project-ID marker in plugin data (pattern in [pitfalls.md](pitfalls.md#licensed-plugins--project-remix)).
> 2. **Any `getPluginData` / `setPluginData` call on a credential key is flagged, whatever it is for.** A one-time migration that read the old key, sent it to the backend and then deleted it with `setPluginData(key, null)` was rejected exactly like storing it. The reviewer names the minified function and its call sites ("search for X: activate, claim, validate") and asks to remove the reads and writes.
> 3. **Unchanged code is re-reviewed on every submission.** A migration that moved an API key out of collection plugin data into `localStorage`, untouched for three approved versions, was rejected on the fourth. A past approval is not evidence that a pattern is accepted. Grep the bundle for every plugin-data key that ever held a credential, old migrations included, before each submission.
>
> Consequence for users: anyone whose credential only exists in an old version's plugin data enters it again (keep a re-entry screen), unless your backend can find it on its own, which licenses usually allow (see pitfalls.md).
>
> **"Approved, with optional improvements"** is also a verdict: the plugin publishes and the email lists suggestions. Treat them as the next round's requirements. The ones seen so far:
> - Say in the listing what license activation and checks send, and to which host (the license key, the Framer project ID, the account ID, your backend's domain). **Now required: leaving it out got an update rejected on 2026-11-23**, see below. While the plugin is approved, a listing edit is enough. After a rejection, fix the listing and upload a new version.
> - Don't report success when a follow-up protected write failed: a sync whose metadata `setPluginData` failed must not end in a plain success message or a success `closePlugin` toast.
> - Await plugin data writes behind a settings control and roll the control back when the write fails.
> - Check the length of externally sourced strings (titles from a third-party API) before `setPluginData` (2kB per entry), and say clearly when a value can't be saved.
> - Ask for confirmation before a sync removes CMS items, with a summary of what will go.

> **Observed 2026-11-23 (an update rejected minutes after upload, with no code finding):** the plugin sent `framer.getCurrentUser().id` to its own backend for license checks, activation and gated inserts, and the listing did not say so. The fix was listing text only: a short "Data and privacy" paragraph naming each identifier sent off-device (account ID, project ID, license key), when it is sent, to which host, and what is stored. Then a new version, because the dashboard refuses the same zip twice. Check the live listing against what the plugin sends before every submission, not only when the code changes.

### Submission Statuses (Creator Dashboard)

Observed first-hand: **Needs Changes** (revision requested; feedback by email) and **Published** (live on the Marketplace). **In Review** and **Rejected** are plausible but not confirmed against the current dashboard — the full four-status list is documented nowhere official.

### Contact

For questions about submission or review: **creators@framer.com**

---

## Listing Assets — Exact Specs

| Asset | Required Spec |
|-------|--------------|
| Plugin thumbnail | **1600 × 1200 px**, high-quality, clutter-free |
| Plugin icon | 30×30, **SVG or bitmap** (supply bitmaps at 90×90 px for retina), set in `framer.json` |
| Creator avatar | 200 × 200 px |
| Creator banner | 2400 × 400 px |

Thumbnails must be clutter-free and accurately represent the plugin — no misleading visuals.

---

## UI Requirements (officially "recommendations" — build to them anyway)

The current plugin-requirements page frames these as best-practice recommendations, not rejection criteria. Empirically the automated scan enforces at least part of them, and a flagged listing costs a fix-and-resubmit cycle:

| Requirement | Detail |
|-------------|--------|
| **Light + dark mode** | Plugin UI must look correct in both. Framer users switch between them. |
| **English only** | All plugin UI text must be in English. |
| **Intuitive, polished UX** | Aligned with Framer's design language. Clean and minimal. |
| **High-quality icon** | Used in `framer.json` and displayed in the Marketplace (SVG or 90×90 bitmap). |
| **No unrelated ads** | No promotional content for other products inside the plugin. |
| **Accurate description** | Plugin must solve exactly what the listing claims. No feature overpromising. |

---

## Performance Requirements

- Must load **quickly** without blocking Framer content
- Avoid **high memory or CPU consumption** — plugins run inside an iframe alongside a heavy design app
- Must be **extensively tested** to prevent crashes and bugs
- Test across **different project states and browsers**

---

## Security & Legal Requirements

| Rule | Implication |
|------|-------------|
| Use only secure, transparent external services | No hidden/obfuscated endpoints |
| Don't over-rely on third-party services for core features | Core functionality should degrade gracefully if a 3rd-party is down |
| Creators must hold IP rights for all assets | No unlicensed icons, images, or code |
| Properly credit open-source licenses | Follow OSS license terms; display attribution where required |
| No harmful, illegal, or adult content | Instant rejection |
| Write clean, documented, modular code | The automated scan reads the zip's actual code; ship original sources alongside the bundle |

---

## Pricing & Monetisation Rules

- If the plugin has **paid features**, the pricing model must be **clearly explained** in the listing
- All prices must be displayed in **USD only**
- Clearly disclose any **required authentication** (API keys, OAuth, subscription) in the listing description
- Listing fees: **none**
- **Creators keep 100% of plugin revenue**

---

## Post-Publication Obligations

Rejection can also happen to existing published plugins if these obligations aren't met:

- **Keep the plugin updated** alongside Framer platform changes (SDK updates, API changes)
- **Respond promptly** to user-reported issues
- **Set transparent support expectations** (response time, support channels)
- **Maintain accuracy** — update the listing if features change

---

## Pre-Submission Checklist

Before submitting, verify:

- [ ] Plugin icon and name are finalized and accurate
- [ ] All core functionality is tested thoroughly
- [ ] Tested across different project states and browsers
- [ ] UI looks correct in both **dark and light mode**
- [ ] All UI text is in **English**
- [ ] Thumbnail is 1600 × 1200 px and clutter-free
- [ ] Pricing model is clearly explained in the description (if paid)
- [ ] Authentication requirements are disclosed in the description
- [ ] IP rights held for all assets used
- [ ] No unrelated ads or promotional content
- [ ] All features work exactly as described
- [ ] Include test accounts or license keys with the submission (if needed for review)
- [ ] No `getPluginData` / `setPluginData` call touches a credential (API key, license key, token, activation id), old migrations included
- [ ] The listing names every identifier the plugin sends off-device (account ID, project ID, license key) and the host it goes to
- [ ] No code reaches the plugin UI or a published site from a third-party CDN, pinned or not (grep the bundle and every hosted module for `jsdelivr`, `unpkg`, `esm.sh`, `cdnjs`)
- [ ] Interactive controls are native `<button>` elements
- [ ] The zip is this version's build, not the previous `plugin.zip`

---

## Private Plugins

If you need a plugin for **internal team use only** (not listed publicly), contact Framer directly to discuss private plugin options.

---

## Creator Dashboard Analytics

Once published, the dashboard provides:

| Metric | Description |
|--------|-------------|
| **Unique users** | Number of distinct creator accounts using the plugin |
| **Total uses** | Cumulative usage count across all users |

Use these to understand adoption and prioritize improvements.
