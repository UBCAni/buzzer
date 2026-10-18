import { beforeEach, describe, expect, it } from 'vitest'
import { createMemoryHistory } from 'vue-router'
import { createAppRouter, guard } from '@/router'
import { joinGame, reset } from '@/store'

beforeEach(() => {
  window.sessionStorage.clear()
  reset()
})

describe('guard', () => {
  it('keeps spectators out of the game page', () => {
    expect(guard({ name: 'Game' })).toEqual({ name: 'Lobby' })
    expect(guard({ name: 'Lobby' })).toBeUndefined()
    expect(guard({ name: 'Host' })).toBeUndefined()
  })

  it('sends players from the lobby to the game page', () => {
    joinGame('red', 'ann', 'token')

    expect(guard({ name: 'Lobby' })).toEqual({ name: 'Game' })
    expect(guard({ name: 'Game' })).toBeUndefined()
    expect(guard({ name: 'Host' })).toBeUndefined()
  })
})

describe('createAppRouter', () => {
  it('applies the guard to navigation', async () => {
    const router = createAppRouter(createMemoryHistory())

    await router.push('/game')
    expect(router.currentRoute.value.name).toBe('Lobby')

    await router.push('/admin')
    expect(router.currentRoute.value.name).toBe('Host')
  })
})
