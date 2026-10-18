<template>
  <div class="collapsible">
    <button type="button" class="collapsible-header" :aria-expanded="expanded" @click="expanded = !expanded">
      [{{ team.name }}] | Score: {{ team.score }} | Players: {{ team.players.length }} |
      <span v-if="team.buzzed" class="red-text">&nbsp;Buzzed</span>
    </button>
    <ul v-show="expanded" class="collapsible-body">
      <li v-for="player in team.players" :key="player">
        {{ player }}
        <button
          v-if="admin"
          type="button"
          class="link red-text"
          :aria-label="`Remove ${player}`"
          @click="emit('kick', player)"
        >
          remove
        </button>
      </li>
    </ul>
  </div>
</template>

<script setup>
import { ref } from 'vue'

const props = defineProps({
  team: { type: Object, required: true },
  admin: { type: Boolean, default: false },
  open: { type: Boolean, default: false }
})

const emit = defineEmits(['kick'])

const expanded = ref(props.open)
</script>
