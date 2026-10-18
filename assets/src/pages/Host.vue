<template>
  <container>
    <div class="row">
      <timer />
    </div>
    <answering />
    <div v-if="error" class="row red-text" role="alert">
      {{ error }}
    </div>
    <div class="row">
      <button type="button" class="btn" @click="run(open)">
        Unfreeze
      </button>
      <button type="button" class="btn" @click="run(resetQuestion)">
        Reset Timer
      </button>
      <button type="button" class="btn" @click="confirmResetGame">
        Reset Game
      </button>
    </div>
    <div v-for="(team, key) in state.game.teams" :key="key">
      <team-list :team="team" :admin="true" @kick="(player) => run(() => kick(player))" />
      <button type="button" class="btn" @click="run(() => changeScore(key, 1))">
        +1
      </button>
      <button type="button" class="btn" @click="run(() => changeScore(key, -1))">
        -1
      </button>
      <button type="button" class="btn red" @click="confirmRemoveTeam(key)">
        Delete
      </button>
    </div>
    <form class="row field" @submit.prevent="createTeam">
      <label for="team">New team</label>
      <input id="team" v-model="team" type="text" maxlength="32">
      <button type="submit" class="btn" :disabled="!canAdd">
        Add
      </button>
    </form>
  </container>
</template>

<script setup>
import { computed, ref } from 'vue'
import Container from '@/layouts/Container.vue'
import Timer from '@/components/Timer.vue'
import Answering from '@/components/Answering.vue'
import TeamList from '@/components/TeamList.vue'
import { describe } from '@/messages'
import { addTeam, changeScore, kick, open, removeTeam, resetGame, resetQuestion } from '@/socket'
import { state } from '@/store'

const team = ref('')
const error = ref('')

const canAdd = computed(() => {
  const name = team.value.trim()
  return name !== '' && !(name in state.game.teams)
})

async function run (action) {
  error.value = ''
  try {
    await action()
  } catch (reason) {
    error.value = describe(reason)
  }
}

function confirmResetGame () {
  if (window.confirm('Reset score?')) {
    run(resetGame)
  }
}

function confirmRemoveTeam (name) {
  if (window.confirm('Remove this team?')) {
    run(() => removeTeam(name))
  }
}

async function createTeam () {
  if (!canAdd.value) return

  const name = team.value.trim()
  team.value = ''
  await run(() => addTeam(name))
}
</script>
