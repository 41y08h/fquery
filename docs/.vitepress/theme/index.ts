import DefaultTheme from 'vitepress/theme'
import type { Theme } from 'vitepress'
import Layout from './Layout.vue'
import './custom.css'
import './demos.css'

import FlutterLiveDemo from './demos/FlutterLiveDemo.vue'
import FlutterPlayground from './demos/FlutterPlayground.vue'

export default {
  extends: DefaultTheme,
  Layout,
  enhanceApp({ app }) {
    app.component('FlutterLiveDemo', FlutterLiveDemo)
    app.component('FlutterPlayground', FlutterPlayground)
  },
} satisfies Theme
