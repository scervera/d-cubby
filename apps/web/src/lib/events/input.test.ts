import { describe, expect, it } from 'vitest'

import { invitationToken, parseEmails, toLocalInput } from './input'

describe('parseEmails', () => {
  it('takes lists however they were pasted', () => {
    expect(parseEmails('Ann@example.com, bob@example.com;\ncy@example.co.uk dee@example.com\n').valid).toEqual([
      'ann@example.com',
      'bob@example.com',
      'cy@example.co.uk',
      'dee@example.com',
    ])
  })

  it('takes names with addresses, and each address once', () => {
    expect(parseEmails('Ann Lee <ann@example.com>, ANN@example.com')).toEqual({ valid: ['ann@example.com'], invalid: [] })
  })

  it('points out what is not an address', () => {
    expect(parseEmails('ann@example.com, bob@, nonsense')).toEqual({ valid: ['ann@example.com'], invalid: ['bob@', 'nonsense'] })
    expect(parseEmails('  ')).toEqual({ valid: [], invalid: [] })
  })
})

describe('toLocalInput', () => {
  it('names the same moment when read back', () => {
    const iso = '2027-01-05T23:07:00.000Z'
    expect(toLocalInput(iso)).toMatch(/^\d{4}-\d\d-\d\dT\d\d:07$/)
    expect(new Date(toLocalInput(iso)).toISOString()).toBe(iso)
  })
})

it('finds the token in an invitation link', () => {
  expect(invitationToken('https://dam.example.org/e/abc123')).toBe('abc123')
})
