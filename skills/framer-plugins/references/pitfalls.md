# Framer Plugin Pitfalls & Workarounds

Known gotchas discovered from official examples, Framer docs, and community experience.

## UI & Styling

### Framer styles `<button>` hard
`framer.css` sets backgrounds on the `button` element (resting, `:hover`, `:focus`, per theme) plus `width`, `height: 30px`, `overflow: hidden`, `flex-shrink: 0`, `border-radius` and `outline: none`, at specificities that beat a single class. Custom backgrounds and text colors get silently overridden, especially in light mode.

**Use native buttons anyway.** Marketplace review recommends native `<button>` controls with keyboard and focus support over `role="button"` divs (seen 2026-08), and Enter, Space and `disabled` come free.

**Fix: import `framer.css` into a cascade layer**, at the top of your own stylesheet and nowhere else, then reset the element:

```css
@import "@framer/plugin/framer.css" layer(framer);

button {
    appearance: none; background: none; border: 0; border-radius: 0; margin: 0; padding: 0;
    width: auto; height: auto; overflow: visible; flex-shrink: 1;
    font: inherit; color: inherit; text-align: inherit;
}
```

Layered rules lose to unlayered ones at any specificity, so every rule of yours wins without `!important`. Three traps:
- Remove `import "@framer/plugin/framer.css"` from `main.tsx`. A second, unlayered copy defeats the layering.
- A layered declaration still applies wherever nothing unlayered sets that property, so the reset must re-declare everything `framer.css` sets on buttons (width, height, overflow, flex-shrink, border-radius). Missing one shows up as 30px-high clipped buttons.
- Keep the reset on the bare `button` selector. `button.my-btn` (0,1,1) would beat single-class rules like `.my-btn-primary` (0,1,0) and strip their backgrounds.

`framer.css`'s custom properties (`--framer-color-*`) still resolve: layers gate the cascade, not variable definitions. Give buttons a visible `:focus-visible` style of your own, since `framer.css` removes the outline.

**Older workaround** (weaker for keyboard users, and what review recommended against): `<div role="button" tabIndex={0}>` with your own key handling, or `!important` on `background` and `color`.

### framer.css conflicts
Importing `"@framer/plugin/framer.css"` provides Framer's base styles (fonts, colors, input styling), but can conflict with custom CSS. The import is optional but recommended for a native look. v4 (Framer 3.0) updated framer.css to the 3.0 styles (new Inter character alternates, selection colors, input element styles). New optional export: `import "@framer/plugin/inter.css"` loads Inter without framer.css.

### showUI flicker
Calling `framer.showUI()` in a `useEffect` causes a visible resize flicker. Always use `useLayoutEffect`:

```typescript
useLayoutEffect(() => {
    framer.showUI({ width: 320, height: hasConfig ? 380 : 340 })
}, [hasConfig])
```

### SVG icon centering
Icons in `framer.json` must use a 30×30 viewBox. Paths drawn at absolute coordinates can end up outside the visible area. Use `<g transform="translate(15 15)">` with centered path coordinates.

### framer.css sets `body { line-height: 1.5 }` — measure gaps against it
Spacing that looks mathematically right from bare-CSS reasoning renders wrong because `@framer/plugin/framer.css` sets a 1.5 body line-height that inflates text boxes. When a vertical gap looks bigger than the CSS says, check the computed line box before touching margins.

### Flex items wrapping a sized canvas need `min-height: 0`
A flex child containing a fixed-size `<canvas>` (or any intrinsically-sized content) won't shrink below the content's size without `min-height: 0` (or `min-width: 0` on the row axis) — the canvas silently forces the layout open.

### `display:none` retriggers CSS `@keyframes` animations
When a hidden element (e.g., a tab toggled via `display:none`) becomes visible again, browsers replay all CSS `@keyframes` animations on it. This causes completion icons, fade-ins, and other one-shot animations to replay every time the user switches tabs.

**Fix**: For one-shot animations on elements inside tabs that toggle via `display:none`, either:
1. Use React state + `useRef` to apply the `animate` class only once, then remove it after the animation completes
2. For static informational states (like a "connected" confirmation), skip animations entirely — use a dedicated static class with no `@keyframes`

Option 2 is simpler and more reliable. Only use animated classes on transient states (like sync completion) where the animation is triggered by a specific event.

---

## SDK Behavior

### "Invoking protected message type" toast warnings
`setPluginData()`, `addManagedCollectionItems()`, `setManagedCollectionFields()`, and other SDK methods trigger visible toast notifications saying "Invoking protected message type ... without checking permissions first."

**What it is**: NOT a bug — it's the Framer permission system telling you to check permissions before calling protected methods. The toast appears when you invoke a protected method without first calling `framer.isAllowedTo()`.

**Fix**: Always call `framer.isAllowedTo()` before any protected method. This is a synchronous call (returns `boolean`, not a Promise):

```typescript
// Check before writing to collection pluginData
if (framer.isAllowedTo("ManagedCollection.setPluginData")) {
    await collection.setPluginData("my-key", "my-value")
}

// Check before sync operations
const canSync = framer.isAllowedTo(
    "ManagedCollection.setFields",
    "ManagedCollection.addItems",
    "ManagedCollection.removeItems",
    "ManagedCollection.setPluginData"
)
```

**Important**: `framer.isAllowedTo()` returns a plain `boolean`, not a `Promise`. Do NOT `await` it.

Source: Framer team confirmed this in community forums — see https://www.framer.com/developers/plugins-permissions

### closePlugin throws internally
`framer.closePlugin()` returns `never` and throws `FramerPluginClosedError`. Any code after it won't execute. The SDK auto-suppresses unhandled rejections of this class, but if you have a `catch` block:

```typescript
try {
    await syncCollection(collection)
    framer.closePlugin("Done", { variant: "success" })
} catch (error) {
    if (error instanceof FramerPluginClosedError) return  // Must ignore
    // Handle real errors
}
```

### addItems is upsert
`collection.addItems()` adds new items AND updates existing ones matched by `id`. You don't need to check whether an item already exists before adding it.

### Slug uniqueness is required
Items in a collection must have unique slugs. If two items share a slug, the sync may fail or produce unexpected results. Always validate before calling `addItems`.

### Slug length limit is 64 characters
Framer CMS collection item slugs have a maximum length of 64 characters. Longer slugs will be silently truncated or cause errors. When generating slugs from titles, always truncate the title portion to leave room for a unique suffix (e.g., an ID) to ensure both uniqueness and the 64-char limit.

### ManagedCollection has no getItems() method
Unlike the regular `Collection` class, `ManagedCollection` only provides `getItemIds()` — you can **only read item IDs, not field data**. This means you cannot read existing field values to compare or merge during sync. Design your sync logic around this constraint.

---

## Data Storage

### pluginData size limits
- `framer.setPluginData()`: 2kB per entry, 4kB total across all keys (project-level)
- `collection.setPluginData()`: 2kB per entry, 4kB per collection
- Values must be strings. Pass `null` to delete a key.

### localStorage is sandboxed — but not durable
`localStorage` is sandboxed per-plugin origin and per-user, synchronous, and has no Framer-imposed size limits — the right place for secrets like API keys (pluginData is collaborator-readable). **But it is not durable storage**: the plugin runs in a cross-origin iframe, so the value is per-browser/per-device, lost on cache/site-data clear, and can be evicted by browser anti-tracking (Safari ITP evicts script-writable storage after ~7 days without a first-party visit). Design for re-entry: only store what you can re-prompt for, tell the user keys are device-local, and **never** put a license key here: it would not survive a cache clear or a second device. Keep licenses on your backend (see "Licensed plugins & project remix" below).

### When to use which storage

| Data | Storage | Reason |
|------|---------|--------|
| API keys, auth tokens | `localStorage` | Per-user, not shared, no size warnings |
| License keys, activation ids | Your backend | `pluginData` is flagged by the marketplace scan; `localStorage` is not durable |
| User preferences | `localStorage` | Per-user, synchronous |
| Data source ID, slug field | `collection.setPluginData()` | Shared across collaborators |
| Last sync timestamp | `collection.setPluginData()` | Shared state for the collection |
| Project-level config | `framer.setPluginData()` | Shared, but tiny (4kB total) |

Per Framer's own docs: `pluginData` should NOT store sensitive data like API keys.

The marketplace scan enforces this for license keys too, and it flags **any** `getPluginData` / `setPluginData` call on a credential key, including a one-time migration that reads an old value, moves it elsewhere and deletes it with `setPluginData(key, null)` (2026-11-19). The purpose of the call doesn't matter; the call site does. Users whose credential only exists in an old version's plugin data have to enter it again, so keep a re-entry path (or, for licenses, find them server-side: see below). Details in [marketplace.md](marketplace.md#the-automated-scan--what-it-checks).

### Licensed plugins & project remix

When a Framer project is remixed, both `framer.setPluginData()` and `collection.setPluginData()` values carry over to the new project unchanged. Anything project-bound stored there appears valid in the remix.

**Detection**: `framer.getProjectInfo()` returns `{ id: string, name: string }` where `id` is a hashed project ID unique to each project. A remix gets a new one.

**Never keep the license key or the provider's activation id in `pluginData`.** The marketplace scan rejects it as a credential every collaborator can read and reuse, even where earlier reviews of the same code had passed (2026-11-19). Keep both on your backend, keyed by what a license covers:

- **Per project:** one row per Framer project ID (license key + activation id). The plugin sends the key once, with the project ID, to activate; after that it sends only the project ID to validate.
- **Per account:** see "Strongest model" below.

**Pattern for per-project licenses.** The only license value in project `pluginData` is a non-secret marker: the ID of the project the license was activated in, written at activation. It does two jobs. A marker that doesn't match the current project means a remix. No marker means nobody activated here, so free users never call the backend.

```typescript
const { id: currentProjectId } = await framer.getProjectInfo()
const licensedProject = await framer.getPluginData(PD_LICENSE_PROJECT) // a project ID, not a secret

if (licensedProject && licensedProject !== currentProjectId) {
    // Remixed project: drop the marker and any project-bound config so the new owner starts fresh.
    // The backend has no license for the new project ID anyway.
    if (framer.isAllowedTo("setPluginData")) {
        try {
            await framer.setPluginData(PD_LICENSE_PROJECT, null)
        } catch (error) {
            console.warn("Couldn't clear the license marker", error)
        }
    }
    setLicenseActive(false)
    setScreen("splash")
    return
}

if (licensedProject === currentProjectId) {
    try {
        setLicenseActive(await validateLicense(currentProjectId)) // the backend looks the license up by project ID
    } catch {
        setLicenseActive(false) // fail closed, see below
    }
} else {
    setLicenseActive(false)
}
```

Skip the clear when `isAllowedTo` is false: `licenseActive = false` is correct regardless, and the clear succeeds on a later load. If your license provider supports a per-activation label (e.g. LemonSqueezy's `instance_name`), set it to the project ID: it shows per-project activations in the provider's dashboard, and it is what makes the migration below possible. Whichever provider you use (Polar, LemonSqueezy, ...), wrap validation server-side: the plugin should never call the payment provider directly.

**Moving customers off a version that kept the key in `pluginData`.** Don't read the old key to move it, not even once: the scan flags the read-and-delete too (2026-11-19). Find the license server-side instead, on the first validate that finds no row for the project ID. With LemonSqueezy, and an old version that set `instance_name` to the project ID (verified on a real older project, 2026-11-19):

1. List the store's activations with a store API key, kept as a backend secret: `GET https://api.lemonsqueezy.com/v1/license-key-instances?page[size]=100`, following `links.next`, and keep the ones whose `attributes.name` is the project ID.
2. Fetch each match's key: `GET /v1/license-keys/{attributes.license_key_id}`. Check `attributes.product_id` is your product, then validate `attributes.key` with the activation's `attributes.identifier` as the instance id, as usual.
3. Save the row, so the lookup runs once per project.

This only reaches customers the plugin still sends to the backend, so the old version must have stored the project-ID marker too; otherwise the plugin can't tell an old customer from a free user without calling the backend for everyone. Activations labelled with anything else can't be matched, and those customers activate again. The lookup reads the whole activation list, one request per 100 activations, and answers "couldn't reach the license server" if the provider fails, rather than "unlicensed".

**Backend-relayed validation is a per-load hard dependency** — decide its failure mode deliberately. Fail-closed (treat as unlicensed when the backend is unreachable) is safest against piracy but downgrades paying users during an outage or a serverless cold-start. Mitigate by caching the last-valid result (in project `framer.setPluginData()`, a timestamp, never the key) for an offline grace period. Keep the activation instance label (e.g. LemonSqueezy `instance_name` = project ID) so "1 activation per project" still holds after the move to a backend.

**Strongest model — fully server-side, keyed on the Framer account (shipped in production 2026-07):** skip client-side license state entirely. `framer.getCurrentUser().id` is a 64-char hex id, stable per account across projects, devices, and browsers — the backend maps it to entitlement (`activate` once: user id + license key → provider; `status` on every open, throttled, fail-open on provider outages / fail-closed on activation). The client stores nothing but an optional non-authoritative localStorage hint to avoid a free-tier flash at boot. This makes the remix problem vanish (nothing project-bound to carry over), keeps every commercial identifier out of the bundle (the marketplace reviewer greps for those), and licensing survives cache clears. Per-seat limits delegate to the provider's activation limits (one activation consumed per Framer account). The tradeoff: the plugin needs a backend and gates entitlement-granting content server-side (serve the paid payload only to entitled user ids — client-side flags alone are trivially bypassed).

---

## Framer Environment

### Cmd+Z / Ctrl+Z captures globally
Framer captures undo globally. Users may accidentally undo the plugin instantiation when they expect to undo text input within the plugin. This is NOT interceptable from within the plugin iframe.

### Console logs
`console.log` output appears in the browser devtools, not the terminal. To see logs:
1. Right-click the plugin iframe in Framer
2. "Inspect Element"
3. Switch to Console tab

The `npm run dev` terminal only shows Vite build/HMR output.

### Plugins run in an iframe
All plugins execute inside a sandboxed iframe. This means:
- CORS restrictions apply to external API calls
- `window.parent` access is limited
- Storage is sandboxed per-origin

### Permission errors
When a plugin attempts a protected operation without permission, the SDK throws `FramerPluginError` and shows a toast: "Insufficient permissions." Always check with `framer.isAllowedTo()` before attempting protected operations.

---

## Common Mistakes

### Not attempting silent sync
The most common mistake in CMS plugins: always showing UI in `syncManagedCollection` mode. The correct pattern is to try syncing silently first and close the plugin on success. Only fall through to UI if sync fails or no config exists.

### Forgetting field data type wrapper
Field values must include explicit type:
```typescript
// WRONG
fieldData: { title: "Hello" }

// CORRECT
fieldData: { title: { type: "string", value: "Hello" } }
```

### Using setPluginData without permission checks
`setPluginData()` and other protected methods require a `framer.isAllowedTo()` check first. Without it, you get toast warnings. With the check, `pluginData` works cleanly for shared settings. Use `localStorage` only when you need per-user, non-shared data.

### Not handling FramerPluginClosedError
If you have try/catch around async operations that end with `closePlugin()`, you must explicitly ignore `FramerPluginClosedError` or your error handling will catch it.

### Hardcoding UI dimensions
Plugin UI should resize based on the current screen state. Use `useLayoutEffect` to call `showUI` with appropriate dimensions when the state changes.

### Not checking permissions before sync
Always call `framer.isAllowedTo()` at the start of sync operations. Without it, users see unhelpful "Insufficient permissions" toasts mid-sync.

---

## Debugging Tips

- **Toast debugging**: If you see "Invoking protected message type" toasts, you're missing a `framer.isAllowedTo()` check before the protected method call. Add the check and the toast goes away.
- **Invisible button text**: If button text disappears in light mode, Framer is overriding your color. Layer `framer.css` (see "Framer styles `<button>` hard" above), or as a quick fix add `color: #fff !important`.
- **Plugin won't load**: Check `framer.json` for valid mode names and icon paths. Icons must exist in `public/`.
- **Sync runs but nothing appears**: Check that `fieldData` values have the `{ type, value }` wrapper. Raw values are silently ignored.
- **Items disappear after sync**: If you call `removeItems` with all IDs before `addItems`, there's a race condition window. Use the unsynced-items pattern instead.
- **"setPluginData" quota exceeded**: You hit the 4kB limit. Use fewer keys or store structured data as a single JSON string.
