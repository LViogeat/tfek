// Serveur de l'aperçu du lien pour le VPS : même rôle que les fonctions Vercel de api/.
//   GET /e/:slug  → balises Open Graph (le Caddy de tfek n'y envoie que les robots des messageries)
//   GET /og/:slug → image du billet 1200 × 630
// La logique est celle de api/_lib/preview.ts ; seul l'emballage HTTP change.
import http from 'node:http'
import { readFile } from 'node:fs/promises'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import path from 'node:path'
import {
  isValidSlug, loadPreview, memoizeSuccess, previewHtml, publicOrigin, renderOgImage, supabaseEnv,
} from '../../api/_lib/preview'

const here = path.dirname(fileURLToPath(import.meta.url))
const env = process.env
const port = Number(env.PORT ?? 3000)

// La version Node de @vercel/og attend require et __dirname, absents en ESM
const g = globalThis as Record<string, unknown>
g.require ??= createRequire(import.meta.url)
g.__dirname ??= here
const ogModule = memoizeSuccess(() => import('@vercel/og'))

const loadFonts = memoizeSuccess(() =>
  Promise.all(
    ([600, 700, 800] as const).map(async (weight) => ({
      name: 'JetBrains Mono',
      weight,
      style: 'normal' as const,
      data: (await readFile(path.join(here, 'fonts', `jetbrains-mono-${weight}.woff`))).buffer as ArrayBuffer,
    })),
  ),
)

async function previewPage(slug: string, requestUrl: string): Promise<Response> {
  const origin = publicOrigin(env, requestUrl)
  const headers = { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'public, max-age=60' }
  if (!isValidSlug(slug)) {
    return new Response(previewHtml({ origin, slug: '', event: null, guests: [] }), { status: 404, headers })
  }
  try {
    const { event, guests } = await loadPreview(supabaseEnv(env), slug)
    return new Response(previewHtml({ origin, slug, event, guests }), { status: event ? 200 : 404, headers })
  } catch (e) {
    console.error(e)
    return new Response(previewHtml({ origin, slug, event: null, guests: [] }), {
      headers: { ...headers, 'Cache-Control': 'no-store' },
    })
  }
}

async function ogImage(slug: string): Promise<Response> {
  if (!isValidSlug(slug)) return new Response('Not found', { status: 404 })
  try {
    const { event, guests } = await loadPreview(supabaseEnv(env), slug)
    if (!event) return new Response('Not found', { status: 404 })
    const { ImageResponse } = await ogModule()
    return await renderOgImage(ImageResponse, {
      event,
      guests,
      fonts: await loadFonts(),
      // L'URL contient une empreinte du contenu (?v=) : on peut garder l'image longtemps
      headers: { 'Cache-Control': 'public, max-age=86400, stale-while-revalidate=604800' },
    })
  } catch (e) {
    console.error(e)
    return new Response('Erreur', { status: 500, headers: { 'Cache-Control': 'no-store' } })
  }
}

async function route(url: URL): Promise<Response> {
  const [, kind, slug, ...rest] = url.pathname.split('/')
  if (rest.length === 0 && slug) {
    if (kind === 'e') return previewPage(decodeURIComponent(slug), url.href)
    if (kind === 'og') return ogImage(decodeURIComponent(slug))
  }
  if (url.pathname === '/sante') return new Response('ok')
  return new Response('Not found', { status: 404 })
}

http
  .createServer(async (req, res) => {
    const host = req.headers['x-forwarded-host'] ?? req.headers.host ?? 'localhost'
    const proto = req.headers['x-forwarded-proto'] ?? 'http'
    const response = await route(new URL(req.url ?? '/', `${proto}://${host}`))
    res.writeHead(response.status, Object.fromEntries(response.headers))
    res.end(req.method === 'HEAD' ? undefined : Buffer.from(await response.arrayBuffer()))
  })
  .listen(port, () => console.log(`Aperçu du lien sur :${port}`))
