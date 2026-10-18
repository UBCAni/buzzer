import { createRouter, createWebHashHistory } from 'vue-router'
import { state } from './store'

import Host from '@/pages/Host.vue'
import Lobby from '@/pages/Lobby.vue'
import Game from '@/pages/Game.vue'

export const routes = [
  { path: '/', name: 'Lobby', component: Lobby },
  { path: '/admin', name: 'Host', component: Host },
  { path: '/game', name: 'Game', component: Game }
]

/**
 * Sends players to the game page and keeps everyone else off it.
 */
export function guard (to) {
  if (to.name === 'Game' && !state.user.joined) {
    return { name: 'Lobby' }
  }

  if (to.name === 'Lobby' && state.user.joined) {
    return { name: 'Game' }
  }
}

export function createAppRouter (history = createWebHashHistory()) {
  const router = createRouter({ history, routes })
  router.beforeEach(guard)
  return router
}

export default createAppRouter()
