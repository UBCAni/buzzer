import { describe, expect, it } from 'vitest'
import { describe as describeError } from '@/messages'

describe('describe', () => {
  it('explains known reasons', () => {
    expect(describeError('name_taken')).toBe('This name is already in use.')
  })

  it('accepts errors', () => {
    expect(describeError(new Error('timeout'))).toMatch(/Could not reach the server/)
  })

  it('has a fallback for anything else', () => {
    expect(describeError('mystery')).toMatch(/Something went wrong/)
    expect(describeError(undefined)).toMatch(/Something went wrong/)
  })
})
