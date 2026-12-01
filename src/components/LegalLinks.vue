<template>
  <nav class="legal-links muted" aria-label="Informations légales">
    <slot />
    <router-link to="/confidentialite">Confidentialité</router-link>
    <router-link to="/mentions-legales">Mentions légales</router-link>
  </nav>
</template>

<style scoped>
.legal-links {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 6px 16px;
  font-size: 0.85rem;
  padding: 32px 16px 48px;
}
.legal-links :deep(a) {
  color: var(--tfek-muted);
}
</style>
