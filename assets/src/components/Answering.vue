<template>
  <div v-if="answering" class="row">
    Now answering: [{{ answering.team }}] {{ answering.name }}.
  </div>
</template>

<script setup>
import { computed } from 'vue'
import { state } from '@/store'

const answering = computed(() => state.game.answering)
</script>
