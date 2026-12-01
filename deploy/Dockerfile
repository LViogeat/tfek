# Images de tfek pour le VPS. Contexte : la racine du dépôt.
#   web     : Caddy avec l'app construite (passerelle, voir deploy/Caddyfile)
#   preview : serveur Node de l'aperçu du lien (deploy/preview/server.ts)

FROM node:22-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
# Sans scripts d'installation : la CLI Supabase n'est pas utile ici
# Le secret « ca » (facultatif) sert aux builds derrière un proxy qui inspecte le TLS
RUN --mount=type=secret,id=ca,required=false \
    NODE_EXTRA_CA_CERTS=/run/secrets/ca npm ci --ignore-scripts --no-audit --no-fund
COPY . .
ARG VITE_SUPABASE_URL
ARG VITE_SUPABASE_PUBLISHABLE_KEY
ARG VITE_PUBLIC_URL
ARG VITE_AUTH_MODE=code
ENV VITE_SUPABASE_URL=$VITE_SUPABASE_URL \
    VITE_SUPABASE_PUBLISHABLE_KEY=$VITE_SUPABASE_PUBLISHABLE_KEY \
    VITE_PUBLIC_URL=$VITE_PUBLIC_URL \
    VITE_AUTH_MODE=$VITE_AUTH_MODE \
    VITE_ENABLE_GOOGLE=false
RUN npx vite build \
 && npx esbuild deploy/preview/server.ts --bundle --platform=node --format=esm --target=node22 \
      --external:@vercel/og --outfile=/out/preview/server.mjs

FROM caddy:2.10-alpine AS web
COPY deploy/Caddyfile /etc/caddy/Caddyfile
COPY --from=build /app/dist /srv/app
COPY supabase/templates /srv/email

FROM node:22-alpine AS preview
WORKDIR /srv
RUN --mount=type=secret,id=ca,required=false \
    echo '{"type":"module"}' > package.json \
 && NODE_EXTRA_CA_CERTS=/run/secrets/ca npm install --omit=dev --no-audit --no-fund @vercel/og@0.11.1 \
 && npm cache clean --force
COPY --from=build /out/preview/server.mjs ./server.mjs
COPY api/_fonts ./fonts
USER node
ENV NODE_ENV=production
CMD ["node", "server.mjs"]
