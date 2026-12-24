import { describe, expect, it } from 'vitest'

import { clickSelection, emptySelection, pruneSelection, selectAll, toggleSelection, type Selection } from './selection'

const order = ['a', 'b', 'c', 'd', 'e']
const ids = (s: Selection) => [...s.ids].sort()

describe('clickSelection', () => {
  it('selects only the clicked asset on a plain click', () => {
    const s = clickSelection({ ids: new Set(['a', 'b']), anchor: 'a' }, order, 'd')
    expect(ids(s)).toEqual(['d'])
    expect(s.anchor).toBe('d')
  })

  it('adds and removes with Cmd/Ctrl', () => {
    let s = clickSelection(emptySelection(), order, 'a')
    s = clickSelection(s, order, 'c', { toggle: true })
    expect(ids(s)).toEqual(['a', 'c'])
    s = clickSelection(s, order, 'a', { toggle: true })
    expect(ids(s)).toEqual(['c'])
  })

  it('selects the range from the anchor with Shift, in either direction', () => {
    const s = clickSelection(emptySelection(), order, 'b')
    expect(ids(clickSelection(s, order, 'd', { range: true }))).toEqual(['b', 'c', 'd'])
    const back = clickSelection(clickSelection(emptySelection(), order, 'd'), order, 'a', { range: true })
    expect(ids(back)).toEqual(['a', 'b', 'c', 'd'])
  })

  it('keeps the anchor, so a second Shift-click changes the range', () => {
    let s = clickSelection(emptySelection(), order, 'c')
    s = clickSelection(s, order, 'e', { range: true })
    s = clickSelection(s, order, 'a', { range: true })
    expect(ids(s)).toEqual(['a', 'b', 'c'])
  })

  it('replaces the selection with Shift, and adds to it with Cmd/Ctrl-Shift', () => {
    let s = clickSelection(emptySelection(), order, 'a')
    s = clickSelection(s, order, 'd', { toggle: true })
    expect(ids(clickSelection(s, order, 'e', { range: true }))).toEqual(['d', 'e'])
    expect(ids(clickSelection(s, order, 'e', { range: true, toggle: true }))).toEqual(['a', 'd', 'e'])
  })

  it('selects just the asset on Shift-click with nothing selected yet', () => {
    const s = clickSelection(emptySelection(), order, 'c', { range: true })
    expect(ids(s)).toEqual(['c'])
    expect(s.anchor).toBe('c')
  })
})

describe('toggleSelection and selectAll', () => {
  it('toggles one asset', () => {
    const s = toggleSelection(toggleSelection(emptySelection(), 'b'), 'c')
    expect(ids(s)).toEqual(['b', 'c'])
    expect(ids(toggleSelection(s, 'b'))).toEqual(['c'])
  })

  it('selects every asset shown', () => {
    expect(ids(selectAll(order))).toEqual(order)
  })
})

describe('pruneSelection', () => {
  it('empties when other assets are shown (a new page, filter or search)', () => {
    const s = pruneSelection(selectAll(order), ['x', 'y'])
    expect(s.ids.size).toBe(0)
    expect(s.anchor).toBeNull()
  })

  it('keeps the selection when the same assets reload', () => {
    const s = clickSelection(emptySelection(), order, 'b')
    expect(pruneSelection(s, order)).toBe(s)
  })

  it('drops assets that are gone, such as deleted ones', () => {
    const s = pruneSelection({ ids: new Set(['a', 'c']), anchor: 'c' }, ['a', 'b'])
    expect(ids(s)).toEqual(['a'])
    expect(s.anchor).toBeNull()
  })
})
