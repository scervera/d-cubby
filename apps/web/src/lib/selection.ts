/**
 * Selection rules for the library, as in Finder and Photos. Pure functions over the ids
 * shown, in their order on the page.
 */

export interface Selection {
  ids: Set<string>
  /** Where a Shift-click range starts: the last asset clicked without Shift. */
  anchor: string | null
}

export const emptySelection = (): Selection => ({ ids: new Set(), anchor: null })

export interface ClickKeys {
  /** Cmd (Mac) or Ctrl: add or remove one asset. */
  toggle?: boolean
  /** Shift: select the range from the anchor. */
  range?: boolean
}

/** The assets from the anchor to id, inclusive, in page order. */
function rangeIds(order: string[], anchor: string | null, id: string): string[] {
  const end = order.indexOf(id)
  const start = anchor === null ? -1 : order.indexOf(anchor)
  if (end === -1) return []
  if (start === -1) return [id]
  const [from, to] = start <= end ? [start, end] : [end, start]
  return order.slice(from, to + 1)
}

/**
 * A click on an asset:
 * - plain: select only it
 * - Cmd/Ctrl: add or remove it
 * - Shift: select the range from the anchor (replacing the rest)
 * - Cmd/Ctrl-Shift: add the range to the selection
 */
export function clickSelection(selection: Selection, order: string[], id: string, keys: ClickKeys = {}): Selection {
  if (keys.range) {
    const range = rangeIds(order, selection.anchor, id)
    const ids = keys.toggle ? new Set([...selection.ids, ...range]) : new Set(range)
    return { ids, anchor: selection.anchor ?? id }
  }
  if (keys.toggle) return toggleSelection(selection, id)
  return { ids: new Set([id]), anchor: id }
}

/** Adds or removes one asset (Cmd/Ctrl-click, a checkbox, a tap while selecting). */
export function toggleSelection(selection: Selection, id: string): Selection {
  const ids = new Set(selection.ids)
  if (ids.has(id)) ids.delete(id)
  else ids.add(id)
  return { ids, anchor: id }
}

export function selectAll(order: string[]): Selection {
  return { ids: new Set(order), anchor: order[0] ?? null }
}

/**
 * Keeps only the assets still shown. A new page, filter or search shows other assets, so the
 * selection empties; a reload of the same page (after tagging, say) keeps it.
 */
export function pruneSelection(selection: Selection, order: string[]): Selection {
  const shown = new Set(order)
  const ids = new Set([...selection.ids].filter((id) => shown.has(id)))
  const anchor = selection.anchor !== null && shown.has(selection.anchor) ? selection.anchor : null
  if (ids.size === selection.ids.size && anchor === selection.anchor) return selection
  return { ids, anchor }
}
