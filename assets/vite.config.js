import { fileURLToPath, URL } from 'node:url'
import { defineConfig } from 'vitest/config'
import vue from '@vitejs/plugin-vue'

export default defineConfig({
  plugins: [vue()],
  resolve: {
    alias: {
      '@': fileURLToPath(new URL('./src', import.meta.url))
    }
  },
  build: {
    // Served by Phoenix (see ReachWeb.Endpoint and ReachWeb.PageController)
    outDir: '../priv/static',
    emptyOutDir: true
  },
  server: {
    proxy: {
      '/socket': { target: 'ws://localhost:4000', ws: true }
    }
  },
  test: {
    environment: 'jsdom',
    restoreMocks: true,
    coverage: {
      include: ['src/**'],
      exclude: ['src/main.js'],
      reporter: ['text', 'html']
    }
  }
})
