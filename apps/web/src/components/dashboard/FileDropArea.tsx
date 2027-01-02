'use client'

import type { DragEvent, ReactNode } from 'react'

/**
 * Around a dialog opened from the library: files dropped on the dialog go to onDrop, or nowhere,
 * instead of to the library behind it (React passes a dialog's events on to what rendered it)
 * or to the browser, which would open them.
 */
export default function FileDropArea({ children, onDrop }: { children: ReactNode; onDrop?: (dataTransfer: DataTransfer) => void }) {
  const keep = (e: DragEvent) => {
    e.preventDefault()
    e.stopPropagation()
  }
  return (
    <div
      onDragEnter={keep}
      onDragOver={keep}
      onDragLeave={keep}
      onDrop={(e) => {
        keep(e)
        onDrop?.(e.dataTransfer)
      }}
    >
      {children}
    </div>
  )
}
