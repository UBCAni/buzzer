import { vi } from 'vitest'

/**
 * Builds a game snapshot as the server would send it.
 */
export function snapshot ({ id = 'game', version = 1, status = 'closed', answering = null, teams = { red: [], blue: [] }, buzzed = [] } = {}) {
  return {
    id,
    version,
    status,
    answering,
    teams: Object.fromEntries(Object.entries(teams).map(([name, players]) => [
      name,
      { name, players, score: 0, buzzed: buzzed.includes(name) }
    ]))
  }
}

/**
 * A stand-in for a Phoenix push: callbacks are registered with `receive` and
 * fired by the test with `trigger`.
 */
export class FakePush {
  constructor () {
    this.callbacks = {}
  }

  receive (status, callback) {
    this.callbacks[status] = callback
    return this
  }

  trigger (status, payload) {
    this.callbacks[status](payload)
  }
}

export class FakeChannel {
  constructor (topic, params) {
    this.topic = topic
    this.params = params
    this.handlers = {}
    this.pushes = []
  }

  on (event, callback) {
    this.handlers[event] = callback
  }

  join () {
    this.joinPush = new FakePush()
    return this.joinPush
  }

  push (event, payload) {
    const push = new FakePush()
    this.pushes.push({ event, payload, push })
    return push
  }

  lastPush () {
    return this.pushes[this.pushes.length - 1]
  }
}

export class FakeSocket {
  constructor () {
    this.connect = vi.fn()
  }

  channel (topic, params) {
    this.joined = new FakeChannel(topic, params)
    return this.joined
  }
}
