# Stock Pharmacie

Stock d'une pharmacie avec alertes (seuil, péremption à 60 jours), entrées/sorties rapides et bon de commande WhatsApp.
Connexion par lien magique, données isolées par pharmacie (RLS Supabase).

## Mise en place
1. Créez un projet sur [supabase.com](https://supabase.com).
2. **SQL Editor** : collez et exécutez `supabase/schema.sql`.
3. **Authentication > URL Configuration** : mettez l'URL de votre site (ex. `https://VOTRE-COMPTE.github.io/pharmacie-stock/`) dans *Site URL* et *Redirect URLs*.
4. **Project Settings > API** : copiez *Project URL* et la clé *anon public* dans les deux constantes en haut du script de `index.html`.
5. Poussez ce dossier sur GitHub, puis **Settings > Pages** : branche `main`, dossier `/ (root)`.

## Utilisation
- Le pharmacien ouvre le site, saisit son e-mail, clique sur le lien reçu, puis crée sa pharmacie.
- Onglet **Produits > Équipe** : il saisit l'e-mail de chaque vendeur. À sa première connexion, le vendeur rejoint la pharmacie automatiquement.
- Vendeurs : entrées, sorties, consultation. Pharmacien seul : création, prix, seuil et suppression de produits (imposé par la base, pas seulement par l'écran).

## Notes
- La clé *anon* est publique par conception : la sécurité repose sur les règles RLS du `schema.sql`.
- L'envoi d'e-mails par défaut de Supabase est très limité : configurez un SMTP (Authentication > SMTP) avant la mise en production.
- Un vendeur ne peut pas supprimer un lot ; il peut en ajuster la quantité (c'est le principe d'une sortie).
