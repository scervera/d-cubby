import { describe, expect, it } from 'vitest'

import { documentFoldersFromDrop } from './droppedFiles'

const drop = (...entries: { name: string; isDirectory: boolean }[]) =>
  ({ items: entries.map((entry) => ({ kind: 'file', webkitGetAsEntry: () => entry })) }) as unknown as DataTransfer

describe('documentFoldersFromDrop', () => {
  it('finds documents that are folders, and says what to do', () => {
    expect(
      documentFoldersFromDrop(
        drop({ name: 'Card.pxm', isDirectory: true }, { name: 'Talk.key', isDirectory: true }, { name: 'Letter.PAGES', isDirectory: true }),
      ),
    ).toEqual([
      { name: 'Card.pxm', message: 'upload.pixelmatorFolder' },
      { name: 'Talk.key', message: 'upload.iworkFolder' },
      { name: 'Letter.PAGES', message: 'upload.iworkFolder' },
    ])
  })

  it('leaves documents that are files, and ordinary folders, alone', () => {
    expect(documentFoldersFromDrop(drop({ name: 'Talk.key', isDirectory: false }, { name: 'Photos', isDirectory: true }))).toEqual([])
  })
})
