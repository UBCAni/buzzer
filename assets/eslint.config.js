import neostandard from 'neostandard'
import pluginVue from 'eslint-plugin-vue'
import globals from 'globals'

export default [
  { ignores: ['coverage/**', 'node_modules/**'] },
  ...neostandard(),
  ...pluginVue.configs['flat/essential'],
  {
    files: ['**/*.{js,vue}'],
    languageOptions: {
      globals: { ...globals.browser }
    },
    rules: {
      'vue/multi-word-component-names': 'off'
    }
  }
]
