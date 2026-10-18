<template>
  <container :show="true">
    <div v-if="error" class="row red-text" role="alert">
      {{ error }}
    </div>
    <form class="row" @submit.prevent="join">
      <div class="field">
        <label for="user">Username (required)</label>
        <input id="user" v-model="name" type="text" maxlength="32" autocomplete="nickname">
      </div>
      <div class="field">
        <label for="team">Team</label>
        <select id="team" v-model="team">
          <option value="" disabled>
            Choose your team
          </option>
          <option v-for="(t, key) in state.game.teams" :key="key" :value="key">
            {{ key }} ({{ t.players.length }} players)
          </option>
        </select>
      </div>
      <button type="submit" class="btn btn-large" :disabled="!ready">
        Join Game
      </button>
      <router-link to="/admin" class="btn btn-large">
        Host Game
      </router-link>
    </form>
  </container>
</template>

<script setup>
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Container from '@/layouts/Container.vue'
import { describe } from '@/messages'
import { join as joinTeam } from '@/socket'
import { state } from '@/store'

const router = useRouter()

const name = ref(state.user.name)
const team = ref('')
const pending = ref(false)
const error = ref(state.removed ? describe(state.removed) : '')

const ready = computed(() => !pending.value && name.value.trim() !== '' && team.value in state.game.teams)

// Clear the selection if the chosen team is removed
watch(() => state.game.teams, (teams) => {
  if (!(team.value in teams)) {
    team.value = ''
  }
})

async function join () {
  if (!ready.value) return

  pending.value = true
  error.value = ''

  try {
    await joinTeam(team.value, name.value.trim())
    await router.replace('/game')
  } catch (reason) {
    error.value = describe(reason)
  } finally {
    pending.value = false
  }
}
</script>
