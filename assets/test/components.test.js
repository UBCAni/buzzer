import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { enableAutoUnmount, mount } from '@vue/test-utils'
import { nextTick } from 'vue'
import Answering from '@/components/Answering.vue'
import TeamList from '@/components/TeamList.vue'
import Timer from '@/components/Timer.vue'
import Container from '@/layouts/Container.vue'
import { applyState, reset } from '@/store'
import { snapshot } from './helpers'

enableAutoUnmount(afterEach)

let version = 0

function setGame (options) {
  applyState(snapshot({ ...options, version: ++version }))
}

beforeEach(() => {
  window.sessionStorage.clear()
  reset()
})

describe('Answering', () => {
  it('shows who is answering', async () => {
    const wrapper = mount(Answering)
    expect(wrapper.text()).toBe('')

    setGame({ status: 'answering', answering: { team: 'red', name: 'ann' } })
    await nextTick()

    expect(wrapper.text()).toBe('Now answering: [red] ann.')
  })
})

describe('Container', () => {
  it('shows the title only when asked', () => {
    expect(mount(Container).find('h1').exists()).toBe(false)
    expect(mount(Container, { props: { show: true } }).find('h1').text()).toBe('UBCAni Reach')
  })

  it('renders its contents', () => {
    expect(mount(Container, { slots: { default: 'hello' } }).text()).toBe('hello')
  })
})

describe('TeamList', () => {
  const team = { name: 'red', players: ['ann', 'bob'], score: 3, buzzed: false }

  it('summarises the team', () => {
    const wrapper = mount(TeamList, { props: { team } })
    expect(wrapper.find('.collapsible-header').text()).toBe('[red] | Score: 3 | Players: 2 |')
  })

  it('shows when the team has buzzed', () => {
    const wrapper = mount(TeamList, { props: { team: { ...team, buzzed: true } } })
    expect(wrapper.find('.red-text').text()).toBe('Buzzed')
  })

  it('expands to list the players', async () => {
    const wrapper = mount(TeamList, { props: { team }, attachTo: document.body })
    const body = wrapper.find('.collapsible-body')
    expect(body.isVisible()).toBe(false)

    await wrapper.find('.collapsible-header').trigger('click')

    expect(body.isVisible()).toBe(true)
    expect(wrapper.findAll('li').map((li) => li.text())).toEqual(['ann', 'bob'])
  })

  it('can start expanded', () => {
    const wrapper = mount(TeamList, { props: { team, open: true } })
    expect(wrapper.find('.collapsible-body').isVisible()).toBe(true)
  })

  it('lets the host remove players', async () => {
    const wrapper = mount(TeamList, { props: { team, admin: true } })

    await wrapper.find('[aria-label="Remove bob"]').trigger('click')

    expect(wrapper.emitted('kick')).toEqual([['bob']])
  })

  it('does not let players remove each other', () => {
    const wrapper = mount(TeamList, { props: { team } })
    expect(wrapper.find('button.link').exists()).toBe(false)
  })
})

describe('Timer', () => {
  beforeEach(() => vi.useFakeTimers())
  afterEach(() => vi.useRealTimers())

  const seconds = (wrapper) => Number(wrapper.text())

  it('waits at the full duration until buzzing opens', () => {
    const wrapper = mount(Timer)
    vi.advanceTimersByTime(5000)
    expect(seconds(wrapper)).toBe(15)
  })

  it('counts down while buzzing is open', async () => {
    const wrapper = mount(Timer)
    setGame({ status: 'open' })
    await nextTick()

    vi.advanceTimersByTime(3000)
    await nextTick()

    expect(seconds(wrapper)).toBe(12)
  })

  it('pauses while someone answers and resumes afterwards', async () => {
    const wrapper = mount(Timer)
    setGame({ status: 'open' })
    await nextTick()
    vi.advanceTimersByTime(4000)

    setGame({ status: 'answering', answering: { team: 'red', name: 'ann' } })
    await nextTick()
    vi.advanceTimersByTime(10000)
    await nextTick()
    expect(seconds(wrapper)).toBe(11)

    setGame({ status: 'open' })
    await nextTick()
    vi.advanceTimersByTime(1000)
    await nextTick()
    expect(seconds(wrapper)).toBe(10)
  })

  it('stops at zero', async () => {
    const wrapper = mount(Timer, { props: { duration: 2000 } })
    setGame({ status: 'open' })
    await nextTick()

    vi.advanceTimersByTime(5000)
    await nextTick()

    expect(seconds(wrapper)).toBe(0)
    expect(vi.getTimerCount()).toBe(0)
  })

  it('starts over on the next question', async () => {
    const wrapper = mount(Timer)
    setGame({ status: 'open' })
    await nextTick()
    vi.advanceTimersByTime(6000)

    setGame({ status: 'closed' })
    await nextTick()

    expect(seconds(wrapper)).toBe(15)
    expect(vi.getTimerCount()).toBe(0)
  })

  it('does not stack intervals when opened repeatedly', async () => {
    mount(Timer)
    setGame({ status: 'open' })
    await nextTick()
    setGame({ status: 'answering', answering: { team: 'red', name: 'ann' } })
    await nextTick()
    setGame({ status: 'open' })
    await nextTick()

    expect(vi.getTimerCount()).toBe(1)
  })

  it('stops when unmounted', async () => {
    const wrapper = mount(Timer)
    setGame({ status: 'open' })
    await nextTick()

    wrapper.unmount()

    expect(vi.getTimerCount()).toBe(0)
  })
})
