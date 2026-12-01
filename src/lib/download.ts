import { Capacitor } from '@capacitor/core'

/**
 * Enregistre un fichier texte : lien de téléchargement sur le web, feuille de partage en natif
 * (les WebViews ignorent les liens blob: + download).
 */
export async function downloadFile(filename: string, content: string, type: string, title = filename) {
  if (Capacitor.isNativePlatform()) {
    const [{ Filesystem, Directory, Encoding }, { Share }] = await Promise.all([
      import('@capacitor/filesystem'),
      import('@capacitor/share'),
    ])
    const { uri } = await Filesystem.writeFile({
      path: filename,
      data: content,
      directory: Directory.Cache,
      encoding: Encoding.UTF8,
    })
    await Share.share({ title, files: [uri] })
    return
  }

  const blob = new Blob([content], { type })
  const a = document.createElement('a')
  a.href = URL.createObjectURL(blob)
  a.download = filename
  a.click()
  setTimeout(() => URL.revokeObjectURL(a.href), 1000)
}
