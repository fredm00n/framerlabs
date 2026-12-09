# Destructive operations: read before deleting anything

**There is no undo, history, revert or restore call in the API**, through the connector or the
CLI. Checked across the CLI's API on 2026-08-01 and in the connector's docs on 2026-12-09. Once an
edit lands, the only exact restore is the editor's version history or Cmd+Z, which only a person
can use, and Cmd+Z degrades as more API edits pile onto its stack. Whatever you delete, assume it
is gone.

**Make a copy first when the file matters.** Through the connector, `create_project` with the
project's id duplicates it into a workspace you can create in, or with its remix link remixes it
([`connector.md`](connector.md) § Backups and undo). The copy is the file to restore from.

## Removing a page or a collection takes more than it shows

- **Deleting a collection list page once removed its CMS detail page too.** Through the CLI,
  `removeNodes(["<id of /blog>"])` removed both `/blog` and the detail page `/blog/:slug`, which was
  meant to stay (2026-08-01, a template project). The API suggested they were independent: every
  page, the detail page included, reported `getParent()` as none. Through the connector, removing a
  list page built with `tree.insert` left its detail page in place (2026-12-09), so the coupling may
  depend on how the pages were made. Treat it as possible every time.
- **Removing a collection leaves its detail page behind.** Through the connector, `tree.remove` on a
  collection removed it and its items, and its detail page stayed, still at
  `/…/:<removed collection id>` (2026-12-09). Remove or repoint the detail page in the same change,
  with the user's word.

Rules that follow:

- Before deleting any page or collection, tell the user which other pages might go with it or be
  left broken, and name them. A CMS detail page is invisible in the hierarchy but attached in
  practice.
- `tree.serialize(id, { depth: 8 })` anything adjacent before the delete, not after. A captured
  structure is the difference between "recreate it in a minute" and "reconstruct it from memory".
- Confirm every delete with the user, even when they approved the general cleanup. Approval of a
  plan is not approval of its collateral.

## Removal calls that do less than they say

- **Read the parent back after every removal.** Through the CLI, `DEL <pageId>` reported success
  and left the page, `framer.removeNodes` left component variants, variables and some form selects
  in place, and each needed the other call (2026-08-24 to 2026-10-09). Through the connector,
  `tree.remove` removed a page and a component variant (2026-12-09).
- **A variable is not a node.** `tree.remove(variableId)` throws "The target does not exist". Remove
  it by patching its entry in the scope's `variables` array to `null`:
  `tree.patch(scopeId, { "variables.2": null })` for the third variable (2026-12-09).
- **`tree.remove` on a replica descendant hides it** instead of removing it, as the connector's
  docs say. Remove the node from the primary variant or breakpoint to remove it everywhere.

## Overwriting a CMS item is just as final

Through the CLI, `collection.addItems([{ id, fieldData }])` replaced every field it named
**wholesale**: no merge and no version history on CMS items. Through the connector, patch only the
`$control__<fieldId>` keys you mean to change. Either way, **never use a live item as a test
fixture**; make throwaway edits on a field you have already copied, or not at all. If one does get
clobbered, the recovery route is the **last published deployment**, which still serves the old
content until the next publish: fetch the live HTML and rebuild the item from it *before*
publishing anything else. Field-level detail is in [`cms.md`](cms.md).
