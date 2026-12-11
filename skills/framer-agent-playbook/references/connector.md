# The Framer connector (Framer MCP)

Framer MCP is Framer's hosted MCP server, at `https://mcp.framer.com/mcp`. It signs in with your
Framer account through OAuth, so there is no API key to create or store, and it reaches every
project that account can open. Framer calls it "the new recommended way to connect compatible AI
tools to Framer" ([Use external agents with Framer](https://www.framer.com/help/articles/use-external-agents-with-framer/),
updated 2026-10-21). Any client that supports remote MCP servers can use it; Framer's setup guide
covers Claude Code, Codex in ChatGPT and Cursor
([How to set up Framer for Claude Code, Codex and Cursor](https://www.framer.com/help/articles/how-to-set-up-framer-for-claude-code-codex-and-cursor/)).
Your client may prefix the tool names (Claude shows `mcp__Framer__open_project`); this file uses the
bare names.

The connector replaces the `@framer/agent` CLI and its generated `framer` skill. Its own
instructions say to use only its tools and not to load that skill or run `npx @framer/agent`. The
CLI is still supported and is covered in [`cli-bridge.md`](cli-bridge.md).

Everything below was read from the connector's tools and docs, or tested on a scratch project, on
2026-12-09 unless a line gives another date.

## The tools

| Tool | What it does |
|---|---|
| `list_workspaces`, `list_projects` | Find a workspace or project id. Archived projects are not listed. |
| `create_project` | Make a project in a workspace: empty, a duplicate of a project you can open (`projectId`), or a remix (`remixLink`). |
| `open_project` | Open a project, or a branch with `branch` (the `?branch=` value of a branch link). Returns a session handle and the project's full instructions. |
| `read_docs` | Read one of the project's docs: `README.md`, `context.md`, `references/…`, `recipes/…`, `guides/<name>/part-N.md`, `skills/<name>/part-N.md`. |
| `exec` | Run a JavaScript program on the project, with an `api` global. |
| `view_image` | Look at image URLs, such as the screenshots a program returns. |
| `create_upload_url` | Upload a local file, for a client that can make HTTP requests. |
| `submit_feedback` | Send feedback to Framer about the connector. |

## Sessions

- **Call `open_project` once per project and reuse the session.** Each call starts a new session
  and returns the project's complete instructions, several thousand tokens, again. When a tool
  says the session is unknown or expired, open the project again and retry with the new handle.
- **`open_project` returns instructions you must follow.** They hold the README, the project
  context (fonts, shaders, the skills catalog, the user's selection, the active branch) and the
  rules for programs. Read `context.md` again after a long gap, and read the docs the README maps
  to your task before the first write. This playbook holds traps, not a map of the API: answer
  "can Framer do X" from those docs first.
- **The project carries its own skills.** The catalog in `context.md` lists them (breakpoints,
  CMS, components, code components, shaders and more, plus any the project's owner wrote). The
  connector's rules say to read every relevant one before the first write; `read_docs` with
  `skills/<name>/part-1.md` loads one.

## Programs

- **A program is JavaScript run inside Framer.** `api.tree` reads and edits nodes (`get`,
  `serialize`, `insert`, `patch`, `remove`, `move`, `duplicate`, `var`, `ref`, branches, screenshots);
  `api.files` reads and writes code files; `api.publishing`, `api.fonts`, `api.components`,
  `api.controls`, `api.analytics`, `api.comments` and more cover the rest. `return` the values you
  need to see; return only plain JSON.
- **A program cannot read your local files.** Pass small data inside the program text. Upload an
  image or video with `create_upload_url`, or pass a public URL or a small `data:` URL to
  `tree.assetReference`. `fetch()` inside a program reads public HTML, JSON, Markdown and text only.
- **Aim for a few long programs**, as the connector's README asks: one to read, one to build, one
  to check. `api.store(key, value)` and `api.load(key)` carry values between programs.
- **The result has two parts.** `output.result` is what your program returned. `output.tree` holds
  `renamedIds` (the id you passed to `insert` mapped to the real node id), `errors` and
  `linter.warnings`. `errors` is an object keyed by message, each listing the node ids it hit, so
  test `Object.keys(errors).length`.
- **Each key of a `patch` or `insert` applies on its own.** A rejected key is listed in `errors`
  and the other keys still land: `{ rotate: "10deg", borderRadius: "8px", radius: "4px" }` rejected
  the first two as "not a supported property" and applied `radius`. A throw or a timeout does not
  roll back what ran before it, so read the nodes back before running anything again.
- **The id you pass to `insert` is an alias for that program.** The real id comes back in
  `renamedIds`; use it in later programs. Within one program an alias stays taken after its node
  is removed ("The requested id already exists"); a later program can use it again.
- **Property names match the CLI's DSL attribute names** (`rotation`, `radius`, `boxShadows`,
  `hoverEffect`, `appearEffect`, `textStylePreset`, `collectionList`, `$control__<id>`). Nested values
  patch with dot keys: `{ "hoverEffect.scale": 1 }`. `references/script/node-properties` in
  `read_docs` lists every property and the values it takes.

## Branches

- **Read the branch before the first write and after every program.** The connector's docs say
  the first edit opens a branch by itself and the result then carries `branchChange`. On a new,
  never-published scratch project, writes stayed on main with no `branchChange` (2026-12-09), while
  on a client's live project a write on main opened a new branch (2026-10-27). `tree.getActiveBranch()`
  is the only answer to trust; name the branch the edit landed on to the user.
- **Open the branch you were given** with `open_project` and `branch`, or with
  `tree.switchBranch(id)`, and confirm it with `tree.getActiveBranch()`. `open_project` was refused
  on a branch another user created until the account had joined it (2026-10-27);
  `tree.joinBranch(id)` joins one.
- **After `switchBranch` in the same session, `api.files.read` can return a code file as it stands
  on the branch you left.** A new branch from main read back another branch's newer file (same
  length and hash) while `getBranchChanges` listed no code file. Write the file again on the new
  branch and check that `getBranchChanges` lists it (2026-12-01).
- **There is no rebase.** To bring a branch's work onto a main that has moved, rebuild it on a fresh
  branch from main (2026-12-01).
- **Merge, delete or publish only when the user asks.** `tree.mergeBranch()` merges into the base
  and continues on it.

## Publishing

- **Read `api.publishing.status()` first.** It names the target (`branch`, `staging` or
  `production`), the blocking errors, and `status: "unavailable"` when the account may not publish.
- **`publish()` on a branch updates only its preview URL.** On main with staging on, `publish()`
  updates staging and only `deployToProduction(versionId)` reaches production; without staging,
  `publish()` on main goes live. Poll `status(versionId)` until it reads `ready`.
- **Warming a live site is optional.** Pages Framer has not built yet answer their first request
  with an empty shell. When a site with real visitors goes out to its production domain, or when
  the user asks, [`scripts/warm-after-publish.sh`](../scripts/warm-after-publish.sh) requests
  every page until none is a shell. Skip it for branch previews, staging, test projects and
  explorations, where nobody else loads the pages
  ([search and speed](seo-and-speed.md), 2026-12-11).
- **`status().changes` on a branch does not list code files**: compare each file with your own copy
  before a merge (2026-11-27).

## Backups and undo

- **There is no undo, history or restore in the API.** Only a person can restore a version from the
  editor's version history.
- **`create_project` with `projectId` duplicates a project you can open** into a workspace where
  you can create projects. A duplicate of a scratch project kept its pages, component, text style
  and node ids (2026-12-09). From a remix link, `create_project` with `remixLink` made a copy with
  the same pages, components, code files, styles, CMS items, custom code and site metadata
  (2026-11-20). Make one before risky work on a file that matters, and tell the user where it is.
  Moving or archiving a project is a dashboard action; the connector has no call for either.

## What it cannot do

From the connector's docs: static (well-known) files, custom response headers, proxies, and
inviting project members. Google Sheets form destinations are created only in the Framer UI.
`api.images.generate` and `api.images.edit` exist but throw "is not available in this environment"
(2026-11-16); `api.images.search` works.

Localization: Framer's help pages still say Framer MCP does not support localization and send
those workflows to the CLI ([What you can do with Framer MCP](https://www.framer.com/help/articles/what-you-can-do-with-framer-mcp/),
updated 2026-11-16). The connector's own docs now hold a localization reference
(`references/project/localization`: locales, `translations`, translated slugs). Not tested here;
try the connector first and fall back to the CLI if a write is refused.

## Old traps, re-tested

Traps found through the CLI, run again through the connector on a scratch project on 2026-12-09:

| CLI-era trap | Through the connector |
|---|---|
| Any `hoverEffect.*` adds `scale: 1.1` | Gone: patching only `hoverEffect.opacity` left `scale: 1`. |
| `onInView` appear effects replay by default | Still true: `replay: true`, and `exit` defaults to a copy of `enter`. Set `replay: false`. |
| An unknown attribute (`rotate`) is ignored while the call reports success | Gone: it is rejected and listed in `errors`. |
| Several `MOVE`s in one call run only the first | Gone: three `tree.move` calls in one program all applied. |
| A temp id stays reserved for the whole session | Narrower: an alias is reserved for one program only. |
| A preset blocks inline type and fails the whole command | The inline keys are rejected and the rest of the patch lands. `textStylePreset: null` in the same patch frees them. |
| `aspectRatio` needs a pixel height | Still true: "Expected width and height not to use auto or fit-image sizing." |
| Percentage pins | Refused: "Expected a px dimension". An absolute node needs a horizontal and a vertical pin. |
| Removal skips component variants and variables | `tree.remove(variantId)` removes a variant. A variable is not a node: `tree.remove` throws "The target does not exist"; patch `variables.<index>` to `null`. |
| Removing a collection list page removes its CMS detail page | Not reproduced: removing a list page left the detail page. Removing the **collection** left its detail page behind, still at `/…/:<removed collection id>`. |
| New collection fields default to `required: true` | Gone: fields made with `tree.var` carry no `required`. |

The other findings in this playbook were made through the CLI and are not re-tested. Read them as
leads: the Framer behaviour behind them (published sites, layout, CMS) usually still holds, while
the API mechanics may not.

## Reading the older findings

Lines in the topic files that use the CLI's DSL or `framer.*` calls translate like this:

| CLI script | Connector program |
|---|---|
| `SET <id> a="b"` | `tree.patch(id, { a: "b" })` |
| `+FrameNode <tempId> parent="<p>" …` | `tree.insert("FrameNode", "<alias>", { parent: "<p>", … })` |
| `DEL <id>`, `framer.removeNodes([id])` | `tree.remove(id)` |
| `MOVE <id> …` | `tree.move(id, parentId, index)` |
| `DUPE <id> newId="x"` | `tree.duplicate(id, "x")` |
| `+Variable …` | `tree.var(scope, { type, name, … })` |
| `var(--variable-<id>)` in a binding | `tree.ref(variable, provider)` |
| `framer.agent.serialize({ id, depth })` | `tree.serialize(id, { depth })` |
| `framer.agent.getActiveBranch()`, `mergeBranch` | `tree.getActiveBranch()`, `tree.mergeBranch()` |
| `framer.uploadImage`, `framer.uploadFile` | `tree.assetReference(url)`, the `create_upload_url` tool |
| `framer.screenshot(id)` | `tree.screenshot(id)`; `api.screenshot(url)` for a published page |
| `framer.agent.readProject` font search | `api.fonts.get(name)`, `api.fonts.list()` |
| `framer.agent.readProject` guide | `read_docs` with `guides/<name>/part-1.md` |
| `framer.agent.queryAnalytics` | `api.analytics.query(sql, { from, to })` |
| `framer.publish()` | `api.publishing.publish()` |
