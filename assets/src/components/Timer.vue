<template>
  <p class="seconds">{{ seconds }}</p>
</template>

<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { state } from '@/store'

const props = defineProps({
  duration: { type: Number, default: 15000 }
})

// The countdown runs while buzzing is open. It pauses while someone answers
// and resets for the next question.
const remaining = ref(props.duration)
const seconds = computed(() => Math.ceil(remaining.value / 1000))

let deadline = null
let interval = null

function tick () {
  remaining.value = Math.max(0, deadline - Date.now())
  if (remaining.value === 0) {
    stop()
  }
}

function start () {
  if (interval === null && remaining.value > 0) {
    deadline = Date.now() + remaining.value
    interval = setInterval(tick, 100)
  }
}

function stop () {
  clearInterval(interval)
  interval = null
}

function pause () {
  if (interval !== null) {
    tick()
    stop()
  }
}

watch(() => state.game.status, (status) => {
  if (status === 'open') {
    start()
  } else if (status === 'answering') {
    pause()
  } else {
    stop()
    remaining.value = props.duration
  }
}, { immediate: true })

onBeforeUnmount(stop)
</script>

<style>
.seconds {
  font-size: 5rem;
  margin: 0;
}
</style>
