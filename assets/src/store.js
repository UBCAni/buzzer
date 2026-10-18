import { reactive } from 'vue'

const STORAGE_KEY = 'reach:user'

/**
 * Client-side state. `game` is always a snapshot from the server. The client
 * never edits it.
 */
export const state = reactive({
  game: emptyGame(),
  user: loadUser(),
  // Why the player was last removed from the game, if they were
  removed: null
})

function emptyGame () {
  return { id: null, version: -1, status: 'closed', answering: null, teams: {} }
}

function blankUser () {
  return { team: '', name: '', token: '', joined: false }
}

// Identity is kept per tab so a refresh can rejoin as the same player.
function loadUser () {
  try {
    const saved = JSON.parse(window.sessionStorage.getItem(STORAGE_KEY))
    if (saved && saved.name && saved.team && saved.token) {
      return { ...blankUser(), ...saved, joined: true }
    }
  } catch {}

  return blankUser()
}

function saveUser () {
  try {
    if (state.user.joined) {
      const { team, name, token } = state.user
      window.sessionStorage.setItem(STORAGE_KEY, JSON.stringify({ team, name, token }))
    } else {
      window.sessionStorage.removeItem(STORAGE_KEY)
    }
  } catch {}
}

export function reset () {
  state.game = emptyGame()
  state.user = loadUser()
  state.removed = null
}

/**
 * Applies a snapshot from the server.
 *
 * Snapshots can arrive out of order, because a reply and a broadcast can race.
 * Snapshots older than the current one are ignored. A different game id means
 * the server restarted and the versions started over.
 *
 * Returns whether the snapshot was applied.
 */
export function applyState (game) {
  if (game.id === state.game.id && game.version <= state.game.version) {
    return false
  }

  const previous = state.game
  state.game = game

  if (state.user.joined && !teamOf(state.user.name)) {
    leaveGame(game.teams[state.user.team] ? 'kicked' : 'team_removed')
  }

  if (isAnswering(game) && !isAnswering(previous) && navigator.vibrate) {
    navigator.vibrate(500)
  }

  return true
}

/**
 * Records that the user has joined the game as a player.
 */
export function joinGame (team, name, token) {
  state.user = { team, name, token, joined: true }
  state.removed = null
  saveUser()
}

/**
 * Forgets the user's player, optionally recording why.
 */
export function leaveGame (reason = null) {
  state.user = { ...state.user, token: '', joined: false }
  state.removed = reason
  saveUser()
}

/**
 * Finds the team a player is on.
 */
export function teamOf (name, game = state.game) {
  return Object.values(game.teams).find((team) => team.players.includes(name))
}

/**
 * Whether the current user is the one answering in the given snapshot.
 */
export function isAnswering (game = state.game) {
  return state.user.joined && game.answering !== null && game.answering.name === state.user.name
}

/**
 * Whether the current user may buzz right now.
 */
export function canBuzz (game = state.game) {
  const team = game.teams[state.user.team]
  return state.user.joined && game.status === 'open' && team !== undefined && !team.buzzed
}
