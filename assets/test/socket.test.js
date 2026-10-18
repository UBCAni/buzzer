import { beforeEach, describe, expect, it } from 'vitest'
import * as socket from '@/socket'
import { joinGame, reset, state } from '@/store'
import { FakeSocket, snapshot } from './helpers'

let fake

function connect () {
  fake = new FakeSocket()
  return socket.connect(fake)
}

beforeEach(() => {
  window.sessionStorage.clear()
  reset()
})

describe('connect', () => {
  it('joins the game and resolves with the first snapshot', async () => {
    const connected = connect()

    expect(fake.connect).toHaveBeenCalled()
    expect(fake.joined.topic).toBe('game:default')

    const game = snapshot({ version: 3 })
    fake.joined.joinPush.trigger('ok', { state: game })

    await expect(connected).resolves.toEqual(game)
    expect(state.game).toEqual(game)
  })

  it('rejoins as the saved player', () => {
    connect()
    expect(fake.joined.params()).toEqual({})

    joinGame('red', 'ann', 'token')
    expect(fake.joined.params()).toEqual({ team: 'red', name: 'ann', token: 'token' })
  })

  it('forgets the player when they could not rejoin', async () => {
    joinGame('red', 'ann', 'token')
    const connected = connect()

    fake.joined.joinPush.trigger('ok', { state: snapshot({ teams: { red: ['ann'] } }), error: 'name_taken' })
    await connected

    expect(state.user.joined).toBe(false)
    expect(state.removed).toBe('name_taken')
  })

  it('rejects when the join fails', async () => {
    const connected = connect()
    fake.joined.joinPush.trigger('error', { reason: 'unknown_game' })
    await expect(connected).rejects.toEqual({ reason: 'unknown_game' })
  })

  it('rejects when the join times out', async () => {
    const connected = connect()
    fake.joined.joinPush.trigger('timeout')
    await expect(connected).rejects.toThrow('timeout')
  })

  it('applies pushed snapshots', () => {
    connect()
    fake.joined.handlers.state(snapshot({ version: 7, status: 'open' }))
    expect(state.game.status).toBe('open')
  })
})

describe('requests', () => {
  beforeEach(() => {
    connect()
    fake.joined.joinPush.trigger('ok', { state: snapshot({ version: 1 }) })
  })

  it('apply and resolve with the new state', async () => {
    const result = socket.open()
    const game = snapshot({ version: 2, status: 'open' })
    fake.joined.lastPush().push.trigger('ok', { state: game })

    await expect(result).resolves.toEqual(game)
    expect(state.game.status).toBe('open')
  })

  it('reject with the reason the server gave', async () => {
    const result = socket.buzz()
    fake.joined.lastPush().push.trigger('error', { reason: 'not_open' })
    await expect(result).rejects.toThrow('not_open')
  })

  it('reject when they time out', async () => {
    const result = socket.resetGame()
    fake.joined.lastPush().push.trigger('timeout')
    await expect(result).rejects.toThrow('timeout')
  })

  it.each([
    ['buzz', [], 'buzz', {}],
    ['open', [], 'open', {}],
    ['resetQuestion', [], 'reset:question', {}],
    ['resetGame', [], 'reset:game', {}],
    ['changeScore', ['red', -1], 'change:score', { team: 'red', points: -1 }],
    ['kick', ['ann'], 'kick', { name: 'ann' }],
    ['addTeam', ['green'], 'add:team', { team: 'green' }],
    ['removeTeam', ['red'], 'remove:team', { team: 'red' }]
  ])('%s sends %s', (fn, args, event, payload) => {
    socket[fn](...args).catch(() => {})
    expect(fake.joined.lastPush()).toMatchObject({ event, payload })
  })

  it('join claims the player with a fresh token', async () => {
    const result = socket.join('red', 'ann')
    const { event, payload, push } = fake.joined.lastPush()

    expect(event).toBe('join:team')
    expect(payload).toMatchObject({ team: 'red', name: 'ann' })
    expect(payload.token).toMatch(/^[0-9a-f-]{36}$/)
    expect(state.user.joined).toBe(false)

    push.trigger('ok', { state: snapshot({ version: 2, teams: { red: ['ann'] } }) })
    await result

    expect(state.user).toEqual({ team: 'red', name: 'ann', token: payload.token, joined: true })
  })

  it('join leaves the user out when it fails', async () => {
    const result = socket.join('red', 'ann')
    fake.joined.lastPush().push.trigger('error', { reason: 'name_taken' })

    await expect(result).rejects.toThrow('name_taken')
    expect(state.user.joined).toBe(false)
  })

  it('leave forgets the player straight away', () => {
    joinGame('red', 'ann', 'token')
    socket.leave().catch(() => {})

    expect(state.user.joined).toBe(false)
    expect(fake.joined.lastPush().event).toBe('leave')
  })
})
