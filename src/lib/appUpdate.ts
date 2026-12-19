// Mise à jour de l'appli installée (PWA) : la nouvelle version s'affiche sans avoir à vider le cache.
// Le service worker (mode autoUpdate) prend la main dès qu'une version est publiée ; on recharge alors
// la page, mais jamais pendant qu'on écrit (formulaire, champ actif) : dans ce cas, au prochain
// changement de page ou au retour dans l'appli.
import type { Router } from 'vue-router'
import { registerSW } from 'virtual:pwa-register'

// Vérifie la présence d'une nouvelle version au plus toutes les minutes
const CHECK_INTERVAL = 60_000

let reloadPending = false
let reloading = false

function isForm(path: string): boolean {
  return path === '/new' || path.endsWith('/edit')
}

function isWriting(path: string): boolean {
  if (isForm(path)) return true
  const el = document.activeElement
  return !!el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || (el as HTMLElement).isContentEditable)
}

export function setupAppUpdate(router: Router) {
  if (import.meta.env.DEV || !('serviceWorker' in navigator)) return

  const reload = (path = router.currentRoute.value.fullPath) => {
    // Un seul rechargement à la fois ; s'il n'a pas lieu (navigation annulée), on pourra réessayer
    if (reloading) return
    reloading = true
    setTimeout(() => (reloading = false), 5000)
    window.location.assign(path)
  }
  const reloadIfSafe = () => {
    if (reloadPending && !isWriting(router.currentRoute.value.path)) reload()
  }

  let registration: ServiceWorkerRegistration | undefined
  let lastCheck = Date.now()
  const checkForUpdate = () => {
    if (!registration || Date.now() - lastCheck < CHECK_INTERVAL) return
    lastCheck = Date.now()
    registration.update().catch(() => {
      // Hors ligne : on réessaiera au prochain retour dans l'appli
    })
  }

  registerSW({
    immediate: true,
    onRegisteredSW(_url, r) {
      registration = r
    },
    onNeedReload() {
      reloadPending = true
      reloadIfSafe()
    },
  })

  // Retour dans l'appli (onglet rouvert, appli ramenée au premier plan)
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState !== 'visible') return
    reloadIfSafe()
    checkForUpdate()
  })

  // Changement de page : bon moment pour passer à la nouvelle version (la page d'arrivée est rechargée).
  // Pas en quittant le formulaire : l'info à partager (pendingShare) n'est gardée qu'en mémoire.
  router.afterEach((to, from, failure) => {
    if (failure) return
    if (reloadPending && from.matched.length && !isForm(from.path)) reload(to.fullPath)
    else checkForUpdate()
  })

  // Une page chargée à la demande appartient à l'ancienne version et n'existe plus sur le serveur
  router.onError((error, to) => {
    if (/dynamically imported module|Importing a module script failed|Failed to fetch/i.test(String(error))) {
      reload(to.fullPath)
    }
  })
}
