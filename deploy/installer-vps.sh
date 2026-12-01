#!/usr/bin/env bash
# Installe ou met à jour tfek sur le VPS, en une commande (depuis le terminal du VPS dans hPanel) :
#   curl -fsSL https://raw.githubusercontent.com/LViogeat/tfek/main/deploy/installer-vps.sh | bash
# Idempotent : relancer met à jour. Voir docs/DEPLOIEMENT.md.
set -euo pipefail

DIR=/opt/tfek
DOMAINE=tfek.govetia.com
SW=/opt/sweet-waters
SW_EXTRA=$SW/compose.sirh.yaml
PHP=sweet-waters-backend-php-1
etape() { printf '\n== %s\n' "$*"; }

etape "Code"
if [ -d "$DIR/.git" ]; then
  git -C "$DIR" pull -q --ff-only
else
  git clone -q https://github.com/LViogeat/tfek.git "$DIR"
fi
cd "$DIR"
git log -1 --format='%h %s'

etape "Secrets"
if [ ! -f deploy/.env ]; then
  cp deploy/.env.example deploy/.env
  chmod 600 deploy/.env
  docker run --rm -v "$PWD/deploy:/d" node:22-alpine node /d/generer-secrets.mjs >> deploy/.env
  echo "deploy/.env créé"
else
  echo "deploy/.env déjà là, gardé"
fi
# Réseau du Caddy de sweet-waters (celui du SIRH), sinon le premier réseau du conteneur php
RESEAU=sweet-waters-backend_default
docker network inspect "$RESEAU" > /dev/null 2>&1 \
  || RESEAU=$(docker inspect "$PHP" --format '{{range $k, $v := .NetworkSettings.Networks}}{{println $k}}{{end}}' | head -1)
sed -i "s|^RESEAU_PROXY=.*|RESEAU_PROXY=$RESEAU|" deploy/.env
echo "réseau du proxy : $RESEAU"

etape "Construction et démarrage (quelques minutes la première fois)"
docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d --build
for i in $(seq 60); do
  [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8002/)" = 200 ] && break
  sleep 2
done
docker compose -f deploy/docker-compose.yml --env-file deploy/.env logs migrate | tail -1
curl -s -o /dev/null -w 'app locale : %{http_code}\n' http://127.0.0.1:8002/

etape "Caddy de sweet-waters"
if grep -q "$DOMAINE" "$SW_EXTRA" 2>/dev/null; then
  echo "$DOMAINE déjà déclaré"
else
  [ -f "$SW_EXTRA" ] || { echo "Introuvable : $SW_EXTRA (voir docs/DEPLOIEMENT.md, étape 3)" >&2; exit 1; }
  # Le bloc du SIRH doit être la fin du fichier (bloc littéral CADDY_EXTRA_CONFIG) : on ajoute le nôtre après
  if [ "$(grep -v '^[[:space:]]*$' "$SW_EXTRA" | tail -1)" != "        }" ]; then
    echo "Forme inattendue de $SW_EXTRA : ajouter le bloc à la main (docs/DEPLOIEMENT.md, étape 3)" >&2
    exit 1
  fi
  cp "$SW_EXTRA" "$SW_EXTRA.avant-tfek"
  printf '        %s {\n            reverse_proxy tfek-web:80\n        }\n' "$DOMAINE" >> "$SW_EXTRA"
  echo "bloc ajouté (copie : $SW_EXTRA.avant-tfek)"
  # Recrée le seul conteneur php : une trentaine de secondes d'interruption pour sweet-waters
  (cd "$SW" && docker compose --env-file .env.prod -f compose.prod.yaml -f compose.sirh.yaml up -d --no-build --no-deps php)
fi
docker exec "$PHP" printenv CADDY_EXTRA_CONFIG

etape "Vérification"
echo "DNS de $DOMAINE : $(getent hosts "$DOMAINE" | awk '{print $1}' || true) (attendu : l'adresse du VPS)"
curl -s -o /dev/null -w "https://$DOMAINE : %{http_code}\n" "https://$DOMAINE/" || echo "https://$DOMAINE pas encore joignable (DNS ou certificat)"
echo "Fini."
