/**
 * Informations des pages Confidentialité et Mentions légales.
 * À la création de la société Govetia, passer l'éditeur au nom de la société (raison sociale,
 * siège, SIREN) : voir docs/SPECS.md §5.5 et docs/RGPD.md.
 */
export const legal = {
  /** Éditeur et responsable du traitement (personne physique tant que Govetia n'existe pas) */
  editor: 'Louis-Adrien Viogeat',
  /** Adresse postale publiée : aucune pour un éditeur non professionnel (connue de l'hébergeur) */
  editorAddress: null as string | null,
  contact: 'contact@govetia.com',
  host: {
    name: 'Hostinger International Ltd',
    address: '61 Lordou Vironos Street, 6023 Larnaca, Chypre',
    website: 'https://www.hostinger.fr',
    /** Lieu du serveur (VPS), À CONFIRMER dans hPanel, en fin de phrase : « situé dans l’Union européenne » */
    location: 'dans l’Union européenne',
  },
  updatedAt: '1er décembre 2026',
}
