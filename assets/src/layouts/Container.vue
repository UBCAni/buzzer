<template>
  <div class="container center-align">
    <div v-if="show" class="row">
      <h1>UBCAni Reach</h1>
    </div>
    <slot />
  </div>
</template>

<script setup>
defineProps({
  show: { type: Boolean, default: false }
})
</script>
