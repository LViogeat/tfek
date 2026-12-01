// Engendre les secrets de deploy/.env : mot de passe de la base, secret JWT et clés anon / service_role.
//   node deploy/generer-secrets.mjs >> deploy/.env
import { createHmac, randomBytes } from 'node:crypto'

const b64url = (b) => Buffer.from(b).toString('base64url')
function jwt(payload, secret) {
  const head = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }))
  const body = b64url(JSON.stringify(payload))
  const sig = createHmac('sha256', secret).update(`${head}.${body}`).digest('base64url')
  return `${head}.${body}.${sig}`
}

const secret = randomBytes(48).toString('base64url')
const iat = Math.floor(Date.now() / 1000)
const exp = iat + 10 * 365 * 24 * 3600

console.log(`POSTGRES_PASSWORD=${randomBytes(24).toString('hex')}`)
console.log(`JWT_SECRET=${secret}`)
console.log(`ANON_KEY=${jwt({ iss: 'supabase', role: 'anon', iat, exp }, secret)}`)
console.log(`SERVICE_ROLE_KEY=${jwt({ iss: 'supabase', role: 'service_role', iat, exp }, secret)}`)
