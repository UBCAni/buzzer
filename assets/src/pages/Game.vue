<template>
  <container>
    <div class="row">
      <div class="row">
        Hello, {{ state.user.name }}!
      </div>
      <div class="row">
        <button type="button" class="buzzer" :disabled="!buzzable" aria-label="Buzz" @click="press">
          <svg>
            <circle cx="50%" cy="50%" r="125" :stroke="colour" stroke-width="16" fill="white" />
          </svg>
        </button>
      </div>
    </div>
    <answering />
    <team-list
      v-for="(team, key) in state.game.teams"
      :key="key"
      :team="team"
      :open="key === state.user.team"
    />
    <button type="button" class="link" @click="quit">
      Leave game
    </button>
  </container>
</template>

<script setup>
import { computed, watch } from 'vue'
import { useRouter } from 'vue-router'
import Container from '@/layouts/Container.vue'
import Answering from '@/components/Answering.vue'
import TeamList from '@/components/TeamList.vue'
import { buzz, leave } from '@/socket'
import { state, canBuzz, isAnswering } from '@/store'

const colours = {
  waiting: '#FFCD6B',
  open: '#4EBBB7',
  answering: '#7962C9'
}

const router = useRouter()

const buzzable = computed(() => canBuzz())

const colour = computed(() => {
  if (isAnswering()) return colours.answering
  if (buzzable.value) return colours.open
  return colours.waiting
})

// Return to the lobby if the player is removed from the game
watch(() => state.user.joined, (joined) => {
  if (!joined) {
    router.replace('/')
  }
})

function press () {
  // Another player may have buzzed first. Ignore the error, since the next
  // snapshot shows who won.
  buzz().catch(() => {})
}

function quit () {
  leave().catch(() => {})
}
</script>

<style>
.buzzer {
  position: relative;
  width: 100%;
  padding: 0;
  border: none;
  background: none;
  cursor: pointer;
}

.buzzer:disabled {
  cursor: default;
}

.buzzer svg {
  position: relative;
  width: 100%;
  height: 20rem;
}
</style>
