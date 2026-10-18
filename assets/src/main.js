import { createApp } from 'vue'
import App from './App.vue'
import router from './router'
import { connect } from './socket'
import './style.css'

// Wait for the first snapshot so pages never render an empty game.
await connect()

createApp(App).use(router).mount('#app')
