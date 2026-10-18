import { Socket } from 'phoenix'
import { state, applyState, joinGame, leaveGame } from './store'

let channel = null

/**
 * Connects to the game and resolves once the first snapshot has arrived.
 */
export function connect (socket = new Socket('/socket')) {
  socket.connect()

  // Params are read again on every rejoin. A player who reconnects or
  // refreshes the page goes back on their team.
  channel = socket.channel('game:default', () => {
    const { team, name, token, joined } = state.user
    return joined ? { team, name, token } : {}
  })

  channel.on('state', applyState)

  return new Promise((resolve, reject) => {
    channel.join()
      .receive('ok', (reply) => {
        if (reply.error) {
          leaveGame(reply.error)
        }
        applyState(reply.state)
        resolve(reply.state)
      })
      .receive('error', reject)
      .receive('timeout', () => reject(new Error('timeout')))
  })
}

/**
 * Sends a request to the game.
 *
 * Resolves with the new state and applies it without waiting for the
 * broadcast. Rejects with the reason the server gave.
 */
export function push (event, payload = {}) {
  return new Promise((resolve, reject) => {
    channel.push(event, payload)
      .receive('ok', (reply) => {
        applyState(reply.state)
        resolve(reply.state)
      })
      .receive('error', (reply) => reject(new Error(reply.reason)))
      .receive('timeout', () => reject(new Error('timeout')))
  })
}

export async function join (team, name) {
  const token = crypto.randomUUID()
  const game = await push('join:team', { team, name, token })
  joinGame(team, name, token)
  return game
}

export async function leave () {
  leaveGame()
  return push('leave')
}

export const buzz = () => push('buzz')
export const open = () => push('open')
export const resetQuestion = () => push('reset:question')
export const resetGame = () => push('reset:game')
export const changeScore = (team, points) => push('change:score', { team, points })
export const kick = (name) => push('kick', { name })
export const addTeam = (team) => push('add:team', { team })
export const removeTeam = (team) => push('remove:team', { team })
