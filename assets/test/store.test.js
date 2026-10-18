import { beforeEach, describe, expect, it, vi } from 'vitest'
import { applyState, canBuzz, isAnswering, joinGame, leaveGame, reset, state, teamOf } from '@/store'
import { snapshot } from './helpers'

beforeEach(() => {
  window.sessionStorage.clear()
  reset()
})

describe('applyState', () => {
  it('applies newer snapshots', () => {
    expect(applyState(snapshot({ version: 1 }))).toBe(true)
    expect(applyState(snapshot({ version: 2, status: 'open' }))).toBe(true)
    expect(state.game.status).toBe('open')
  })

  it('ignores snapshots that arrive out of order', () => {
    applyState(snapshot({ version: 5, status: 'open' }))

    expect(applyState(snapshot({ version: 4 }))).toBe(false)
    expect(applyState(snapshot({ version: 5 }))).toBe(false)
    expect(state.game.status).toBe('open')
    expect(state.game.version).toBe(5)
  })

  it('accepts any version from a restarted game', () => {
    applyState(snapshot({ id: 'old', version: 40 }))

    expect(applyState(snapshot({ id: 'new', version: 0 }))).toBe(true)
    expect(state.game.id).toBe('new')
  })

  it('notices when the player has been kicked', () => {
    joinGame('red', 'ann', 'token')
    applyState(snapshot({ version: 1, teams: { red: ['ann'] } }))
    expect(state.user.joined).toBe(true)

    applyState(snapshot({ version: 2, teams: { red: [] } }))

    expect(state.user.joined).toBe(false)
    expect(state.removed).toBe('kicked')
  })

  it("notices when the player's team has been removed", () => {
    joinGame('red', 'ann', 'token')
    applyState(snapshot({ version: 1, teams: { red: ['ann'] } }))

    applyState(snapshot({ version: 2, teams: { blue: [] } }))

    expect(state.user.joined).toBe(false)
    expect(state.removed).toBe('team_removed')
  })

  it('does not treat a stale snapshot as a kick', () => {
    applyState(snapshot({ version: 1, teams: { red: [] } }))
    joinGame('red', 'ann', 'token')
    applyState(snapshot({ version: 2, teams: { red: ['ann'] } }))

    // A broadcast from before the join, delivered after its reply
    applyState(snapshot({ version: 1, teams: { red: [] } }))

    expect(state.user.joined).toBe(true)
  })

  it('vibrates when the player starts answering', () => {
    navigator.vibrate = vi.fn()
    joinGame('red', 'ann', 'token')
    const answering = { status: 'answering', answering: { team: 'red', name: 'ann' }, teams: { red: ['ann'] } }

    applyState(snapshot({ version: 1, status: 'open', teams: { red: ['ann'] } }))
    applyState(snapshot({ ...answering, version: 2 }))
    applyState(snapshot({ ...answering, version: 3 }))

    expect(navigator.vibrate).toHaveBeenCalledTimes(1)
    expect(navigator.vibrate).toHaveBeenCalledWith(500)
  })

  it('does not vibrate when someone else answers', () => {
    navigator.vibrate = vi.fn()
    joinGame('red', 'ann', 'token')

    applyState(snapshot({ status: 'answering', answering: { team: 'blue', name: 'bob' }, teams: { red: ['ann'], blue: ['bob'] } }))

    expect(navigator.vibrate).not.toHaveBeenCalled()
  })
})

describe('identity', () => {
  it('survives a page reload', () => {
    joinGame('red', 'ann', 'token')
    reset()

    expect(state.user).toEqual({ team: 'red', name: 'ann', token: 'token', joined: true })
  })

  it('is forgotten after leaving', () => {
    joinGame('red', 'ann', 'token')
    leaveGame('kicked')
    reset()

    expect(state.user.joined).toBe(false)
    expect(window.sessionStorage.length).toBe(0)
  })

  it('keeps the name after leaving so it can be reused', () => {
    joinGame('red', 'ann', 'token')
    leaveGame()

    expect(state.user).toEqual({ team: 'red', name: 'ann', token: '', joined: false })
    expect(state.removed).toBe(null)
  })

  it('ignores corrupt saved identities', () => {
    window.sessionStorage.setItem('reach:user', '{not json')
    reset()
    expect(state.user.joined).toBe(false)

    window.sessionStorage.setItem('reach:user', JSON.stringify({ name: 'ann' }))
    reset()
    expect(state.user.joined).toBe(false)
  })

  it('works when storage is unavailable', () => {
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => { throw new Error('denied') })
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => { throw new Error('denied') })

    reset()
    expect(state.user.joined).toBe(false)

    joinGame('red', 'ann', 'token')
    expect(state.user.joined).toBe(true)
  })
})

describe('queries', () => {
  it('teamOf finds the team a player is on', () => {
    applyState(snapshot({ teams: { red: ['ann'], blue: ['bob'] } }))

    expect(teamOf('bob').name).toBe('blue')
    expect(teamOf('cat')).toBeUndefined()
  })

  it('isAnswering is only true for the answering player', () => {
    const game = snapshot({ status: 'answering', answering: { team: 'red', name: 'ann' }, teams: { red: ['ann'] } })
    expect(isAnswering(game)).toBe(false)

    joinGame('red', 'ann', 'token')
    expect(isAnswering(game)).toBe(true)
    expect(isAnswering(snapshot({ teams: { red: ['ann'] } }))).toBe(false)
  })

  it('canBuzz requires a joined player, open buzzing and a team that has not buzzed', () => {
    const open = snapshot({ status: 'open', teams: { red: ['ann'] } })
    expect(canBuzz(open)).toBe(false)

    joinGame('red', 'ann', 'token')
    expect(canBuzz(open)).toBe(true)
    expect(canBuzz(snapshot({ status: 'closed', teams: { red: ['ann'] } }))).toBe(false)
    expect(canBuzz(snapshot({ status: 'open', teams: { red: ['ann'] }, buzzed: ['red'] }))).toBe(false)
    expect(canBuzz(snapshot({ status: 'open', teams: { blue: [] } }))).toBe(false)
  })
})
