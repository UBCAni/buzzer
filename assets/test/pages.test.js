import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { enableAutoUnmount, flushPromises, mount } from '@vue/test-utils'
import { createMemoryHistory } from 'vue-router'
import App from '@/App.vue'
import { createAppRouter } from '@/router'
import * as socket from '@/socket'
import { applyState, joinGame, leaveGame, reset, state } from '@/store'
import { snapshot } from './helpers'

vi.mock('@/socket', () => ({
  join: vi.fn(),
  leave: vi.fn(),
  buzz: vi.fn(),
  open: vi.fn(),
  resetQuestion: vi.fn(),
  resetGame: vi.fn(),
  changeScore: vi.fn(),
  kick: vi.fn(),
  addTeam: vi.fn(),
  removeTeam: vi.fn()
}))

enableAutoUnmount(afterEach)

let version = 0

function setGame (options) {
  applyState(snapshot({ ...options, version: ++version }))
}

async function visit (path) {
  const router = createAppRouter(createMemoryHistory())
  await router.push(path)
  const wrapper = mount(App, { global: { plugins: [router] }, attachTo: document.body })
  await flushPromises()
  return { wrapper, router }
}

beforeEach(() => {
  window.sessionStorage.clear()
  reset()
  for (const fn of Object.values(socket)) {
    fn.mockReset().mockResolvedValue({})
  }
  setGame({ teams: { red: ['cat'], blue: [] } })
})

describe('Lobby', () => {
  it('lists the teams', async () => {
    const { wrapper } = await visit('/')
    const options = wrapper.findAll('option').map((o) => o.text())

    expect(options).toEqual(['Choose your team', 'red (1 players)', 'blue (0 players)'])
  })

  it('needs a name and a team before joining', async () => {
    const { wrapper } = await visit('/')
    const button = wrapper.find('button[type="submit"]')
    expect(button.element.disabled).toBe(true)

    await wrapper.find('#user').setValue('   ')
    await wrapper.find('#team').setValue('red')
    expect(button.element.disabled).toBe(true)

    await wrapper.find('#user').setValue('ann')
    expect(button.element.disabled).toBe(false)
  })

  it('joins the team and goes to the game', async () => {
    socket.join.mockImplementation(async (team, name) => joinGame(team, name, 'token'))
    const { wrapper, router } = await visit('/')

    await wrapper.find('#user').setValue(' ann ')
    await wrapper.find('#team').setValue('blue')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(socket.join).toHaveBeenCalledWith('blue', 'ann')
    expect(router.currentRoute.value.name).toBe('Game')
  })

  it('explains why joining failed', async () => {
    socket.join.mockRejectedValue(new Error('name_taken'))
    const { wrapper, router } = await visit('/')

    await wrapper.find('#user').setValue('cat')
    await wrapper.find('#team').setValue('red')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(wrapper.find('[role="alert"]').text()).toBe('This name is already in use.')
    expect(router.currentRoute.value.name).toBe('Lobby')
    expect(wrapper.find('button[type="submit"]').element.disabled).toBe(false)
  })

  it('explains why the player was removed', async () => {
    leaveGame('kicked')
    const { wrapper } = await visit('/')
    expect(wrapper.find('[role="alert"]').text()).toBe('You were removed from the game.')
  })

  it('forgets the chosen team if it is removed', async () => {
    const { wrapper } = await visit('/')
    await wrapper.find('#team').setValue('blue')

    setGame({ teams: { red: [] } })
    await flushPromises()

    expect(wrapper.find('#team').element.value).toBe('')
  })

  it('links to the host page', async () => {
    const { wrapper, router } = await visit('/')

    await wrapper.find('a.btn').trigger('click')
    await flushPromises()

    expect(router.currentRoute.value.name).toBe('Host')
  })
})

describe('Game', () => {
  const circle = (wrapper) => wrapper.find('circle').attributes('stroke')

  beforeEach(() => {
    joinGame('red', 'ann', 'token')
    setGame({ teams: { red: ['ann', 'cat'], blue: ['bob'] } })
  })

  it('greets the player and lists the teams', async () => {
    const { wrapper } = await visit('/game')

    expect(wrapper.text()).toContain('Hello, ann!')
    expect(wrapper.findAll('.collapsible')).toHaveLength(2)
  })

  it('cannot buzz until buzzing opens', async () => {
    const { wrapper } = await visit('/game')

    expect(circle(wrapper)).toBe('#FFCD6B')
    expect(wrapper.find('.buzzer').element.disabled).toBe(true)

    setGame({ status: 'open', teams: { red: ['ann', 'cat'], blue: ['bob'] } })
    await flushPromises()

    expect(circle(wrapper)).toBe('#4EBBB7')
    await wrapper.find('.buzzer').trigger('click')
    expect(socket.buzz).toHaveBeenCalledTimes(1)
  })

  it('cannot buzz again once the team has buzzed', async () => {
    setGame({ status: 'open', teams: { red: ['ann', 'cat'], blue: ['bob'] }, buzzed: ['red'] })
    const { wrapper } = await visit('/game')

    expect(circle(wrapper)).toBe('#FFCD6B')
    expect(wrapper.find('.buzzer').element.disabled).toBe(true)
  })

  it('highlights the buzzer for the answering player', async () => {
    setGame({ status: 'answering', answering: { team: 'red', name: 'ann' }, teams: { red: ['ann'] }, buzzed: ['red'] })
    const { wrapper } = await visit('/game')

    expect(circle(wrapper)).toBe('#7962C9')
    expect(wrapper.text()).toContain('Now answering: [red] ann.')
  })

  it('ignores losing the race to buzz', async () => {
    socket.buzz.mockRejectedValue(new Error('not_open'))
    setGame({ status: 'open', teams: { red: ['ann'] } })
    const { wrapper } = await visit('/game')

    await wrapper.find('.buzzer').trigger('click')
    await flushPromises()

    expect(wrapper.find('[role="alert"]').exists()).toBe(false)
  })

  it('returns to the lobby when the player is kicked', async () => {
    const { wrapper, router } = await visit('/game')

    setGame({ teams: { red: ['cat'], blue: ['bob'] } })
    await flushPromises()

    expect(router.currentRoute.value.name).toBe('Lobby')
    expect(wrapper.find('[role="alert"]').text()).toBe('You were removed from the game.')
  })

  it('can leave the game', async () => {
    socket.leave.mockImplementation(async () => leaveGame())
    const { wrapper, router } = await visit('/game')

    await wrapper.find('button.link').trigger('click')
    await flushPromises()

    expect(socket.leave).toHaveBeenCalled()
    expect(router.currentRoute.value.name).toBe('Lobby')
  })
})

describe('Host', () => {
  const button = (wrapper, text) => wrapper.findAll('button').find((b) => b.text() === text)

  it('controls the question', async () => {
    vi.spyOn(window, 'confirm').mockReturnValue(true)
    const { wrapper } = await visit('/admin')

    await button(wrapper, 'Unfreeze').trigger('click')
    await button(wrapper, 'Reset Timer').trigger('click')
    await button(wrapper, 'Reset Game').trigger('click')

    expect(socket.open).toHaveBeenCalled()
    expect(socket.resetQuestion).toHaveBeenCalled()
    expect(socket.resetGame).toHaveBeenCalled()
  })

  it('asks before resetting the game or removing a team', async () => {
    vi.spyOn(window, 'confirm').mockReturnValue(false)
    const { wrapper } = await visit('/admin')

    await button(wrapper, 'Reset Game').trigger('click')
    await button(wrapper, 'Delete').trigger('click')

    expect(socket.resetGame).not.toHaveBeenCalled()
    expect(socket.removeTeam).not.toHaveBeenCalled()
  })

  it('manages each team', async () => {
    vi.spyOn(window, 'confirm').mockReturnValue(true)
    const { wrapper } = await visit('/admin')
    const red = wrapper.findAll('.btn').filter((b) => ['+1', '-1', 'Delete'].includes(b.text())).slice(0, 3)

    for (const b of red) {
      await b.trigger('click')
    }
    await wrapper.find('.collapsible-header').trigger('click')
    await wrapper.find('[aria-label="Remove cat"]').trigger('click')

    expect(socket.changeScore.mock.calls).toEqual([['red', 1], ['red', -1]])
    expect(socket.removeTeam).toHaveBeenCalledWith('red')
    expect(socket.kick).toHaveBeenCalledWith('cat')
  })

  it('adds teams with new names only', async () => {
    const { wrapper } = await visit('/admin')
    const add = button(wrapper, 'Add')
    expect(add.element.disabled).toBe(true)

    await wrapper.find('#team').setValue('red')
    expect(add.element.disabled).toBe(true)

    await wrapper.find('#team').setValue(' green ')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(socket.addTeam).toHaveBeenCalledWith('green')
    expect(wrapper.find('#team').element.value).toBe('')
  })

  it('shows why an action failed', async () => {
    socket.addTeam.mockRejectedValue(new Error('team_exists'))
    const { wrapper } = await visit('/admin')

    await wrapper.find('#team').setValue('green')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(wrapper.find('[role="alert"]').text()).toBe('That team already exists.')

    await button(wrapper, 'Unfreeze').trigger('click')
    await flushPromises()
    expect(wrapper.find('[role="alert"]').exists()).toBe(false)
  })

  it('shows the timer', async () => {
    const { wrapper } = await visit('/admin')
    expect(wrapper.find('.seconds').text()).toBe('15')
    expect(state.game.status).toBe('closed')
  })
})
