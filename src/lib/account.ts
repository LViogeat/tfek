import { alertController } from '@ionic/vue'
import { supabase } from './supabase'
import { clearDraft } from './draft'
import { downloadFile } from './download'
import { MERGE_TOKEN_KEY } from './auth'

/**
 * Supprime le compte connecté (ou, pour un invité, ses réponses sur cet appareil), puis efface
 * la session locale. Les évènements organisés sont supprimés avec lui.
 */
export async function deleteMyAccount() {
  const { error } = await supabase.rpc('delete_my_account')
  if (error) throw error
  // La session n'existe plus côté serveur : on ne l'efface que sur l'appareil
  await supabase.auth.signOut({ scope: 'local' })
  localStorage.removeItem(MERGE_TOKEN_KEY)
  clearDraft()
}

/** Télécharge toutes ses données au format JSON (`tfek-mes-donnees.json`). */
export async function downloadMyData() {
  const { data, error } = await supabase.rpc('export_my_data')
  if (error) throw error
  await downloadFile('tfek-mes-donnees.json', JSON.stringify(data, null, 2), 'application/json;charset=utf-8')
}

/** Ouvre une confirmation et attend la réponse (rien n'est fait dans un `handler`, qui avale les erreurs). */
async function ask(header: string, message: string | undefined, confirm: string, destructive: boolean) {
  const alert = await alertController.create({
    header,
    message,
    buttons: [
      { text: 'Annuler', role: 'cancel' },
      { text: confirm, role: destructive ? 'destructive' : 'confirm' },
    ],
  })
  await alert.present()
  const { role } = await alert.onDidDismiss()
  return role === 'destructive' || role === 'confirm'
}

/**
 * Confirmation en deux temps quand des évènements à venir seront supprimés, puis suppression.
 * Renvoie `true` si le compte a été supprimé.
 */
export async function confirmDeleteAccount(opts: { header: string; confirm?: string; upcoming?: number }) {
  const confirm = opts.confirm ?? 'Supprimer'
  const n = opts.upcoming ?? 0
  if (n > 0) {
    if (!(await ask(opts.header, undefined, 'Continuer', false))) return false
    const message = n === 1 ? 'Ton évènement à venir sera supprimé.' : `Tes ${n} évènements à venir seront supprimés.`
    if (!(await ask(opts.header, message, confirm, true))) return false
  } else if (!(await ask(opts.header, undefined, confirm, true))) {
    return false
  }
  await deleteMyAccount()
  return true
}
