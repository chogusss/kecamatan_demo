import { createApp } from 'vue'
import { createPinia } from 'pinia'
import App from './App.vue'
import { router, installAuthGuards } from './router'
import './style.css'
import './icon-refinement.css'
import './apple-ui.css'
import { initializePwa } from './pwa'

void initializePwa()

const app = createApp(App)
const pinia = createPinia()

app.use(pinia)
installAuthGuards(pinia)
app.use(router)

router.isReady().then(() => {
  app.mount('#app')
})
