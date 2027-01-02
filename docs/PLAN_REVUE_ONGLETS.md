# Plan — revue de tous les onglets

> Règle de travail : **on écrit le plan avant le code.** Pour chaque onglet :
> audit → plan validé → petites PR → tests → nouveautés. Ce document est la
> source de vérité ; on le met à jour à chaque étape (section « Suivi »).

Dernière mise à jour : 2 janv. 2027.

## 1. Pourquoi

- **Réduire le nombre de gestes** pour chaque parcours courant (« user stories »
  plus courtes), sans perdre de fonctionnalité.
- **Faciliter l'usage** : valeurs par défaut intelligentes, une seule façon de
  faire une chose, vocabulaire cohérent (« groupe musculaire », « catégorie »).
- **Préparer la publication sur le Play Store** (voir § 8).

## 2. Principes de conception

1. Un parcours courant se fait en **peu d'appuis** ; on mesure avant/après.
2. **Pré-remplir** (dernières valeurs, choix précédent, classement automatique).
3. **Un seul endroit** par information : pas deux onglets pour la même chose.
4. **Montrer d'abord ce qui compte** : progression des exercices, groupes
   musculaires, records (la régularité se regarde dans Calendrier).
5. Tout changement de comportement est **documenté ici** et dans les
   « Nouveautés » de l'app.

## 3. Méthode (par onglet)

| Étape | Contenu | Livrable |
|---|---|---|
| Audit | Captures, parcours chronométrés en nombre d'appuis, frictions | section « Constats » |
| Plan | Cible, user stories réduites, critères d'acceptation, hors périmètre | section « Cible » |
| Validation | Relecture par Medhi | case cochée dans « Suivi » |
| Réalisation | PR courtes (une idée par PR), tests, CI verte | PR fusionnées |
| Bilan | Re-mesure des parcours, ajustements | section « Bilan » |

## 4. Les onglets

### 4.1 Saisie
**Constats (à confirmer par l'audit)**
- Démarrer une séance : on choisit les exercices un par un (« Ajouter un
  exercice » → liste filtrable par groupe → carte).
- « Séance précédente » : on refait **exercice par exercice** (un appui chacun).
- Fiche « Nouvel exercice » : nom, unité, catégorie, groupes musculaires
  (proposés d'après le nom).
- Repos : puces (Sans, 1 min, 90 s, 2 min, 3 min, Auto).

**Cible**
- **Séances types** (ex. Push / Pull / Jambes) : démarrer en un appui, cartes
  pré-ouvertes avec les dernières valeurs.
- « **Refaire toute la séance précédente** » en un appui.
- Saisie d'une série en un geste : valeurs pré-remplies, + / −, « même série ».
- Écran allumé pendant la séance ; annuler après suppression.

**User stories à réduire** : démarrer une séance ; enchaîner les séries ;
refaire une séance ; créer un nouvel exercice.

**Hors périmètre** : refonte du chrono / minuteur (à traiter à part).

### 4.2 Stats
**Fait (v2.45.0, PR #90)** : 3 onglets — **Résumé** (progression par exercice,
volume par groupe musculaire, records récents, accès à tous les records),
**Détail** (« Par exercice » avec recherche, ou « Par groupe », préfiltre par
catégorie), **Poids** (+ Course si le module est actif).

**Restant** : valider à l'usage ; métrique par défaut par exercice ; réglage de
la période par défaut ; Course (si conservée).

### 4.3 Calendrier
**Constats** : à auditer. Medhi y regarde la **régularité** (séances par
semaine, jours d'affilée).

**Cible (proposition)** : vue régularité claire (semaines, série de jours),
ouverture d'un jour en un appui, lien vers l'exercice.

### 4.4 Groupes (ex-« Muscles »)
**Fait** : illustration face / dos cliquable, carte de chaleur (7 / 30 / 90 j),
classement des exercices par groupe (écran dédié et en lot), fiche d'un groupe
avec progrès, ajout d'un exercice proposé vers Saisie.

**Restant (à cadrer)** : catalogue d'exercices (ajouter plusieurs d'un coup),
lien « séance type par groupe », revue du vocabulaire.

### 4.5 Réglages
**Fait** : exercices (renommer, catégorie, groupes musculaires, classement par
groupe, **renommage / fusion de catégories**).

**Restant (à cadrer)** : regrouper les réglages par thème ; sauvegarde /
export ; compte (PIN, Google) ; suppression de compte ; aide.

## 5. Transverse

- **Premier lancement guidé** : catalogue par groupe, ajout en masse, PIN
  facultatif, connexion Google en un appui.
- **Navigation** : 5 onglets (Saisie, Stats, Calendrier, Groupes, Réglages).
- **Accessibilité** : tailles de touche, contrastes, lecteur d'écran.
- **Langue / unités** : anglais et kg / lb pour le public du store.

## 6. Mesure

Pour chaque parcours : nombre d'appuis **avant** / **après**, noté dans le
tableau ci-dessous (à remplir pendant l'audit).

| Parcours | Appuis avant | Cible | Après |
|---|---|---|---|
| Démarrer une séance de N exercices | à mesurer | 1 | |
| Refaire la séance précédente | à mesurer | 1 | |
| Saisir une série | à mesurer | 1–2 | |
| Créer un nouvel exercice | à mesurer | ≤ 3 | |
| Voir la progression d'un exercice | à mesurer | ≤ 2 | |
| Voir un groupe musculaire | à mesurer | ≤ 2 | |
| Voir les records récents | à mesurer | 0 (Résumé) | |

## 7. Règles de livraison

- Une PR = une idée ; version + « Nouveautés » + mode d'emploi mis à jour.
- Fusion dès que la CI est verte (règle validée par Medhi).
- Tests pour chaque nouveau comportement ; lint strict (analyse sans avertissement).

## 8. Préparation du Play Store

Bloquants techniques : niveau d'API cible 36 (Flutter à mettre à jour), AAB +
Play App Signing, retrait de `REQUEST_INSTALL_PACKAGES`, déclaration des
alarmes exactes, une seule variante publiée. Conformité : politique de
confidentialité publique, suppression de compte, formulaire « Sécurité des
données », fiche du store. Compte : test fermé (12 testeurs, 14 jours) pour un
compte personnel récent. À vérifier dans la Play Console avant publication.

## 9. Suivi

- [x] Stats : Résumé / Détail / Poids (PR #90)
- [ ] Plan validé par Medhi (ce document)
- [ ] Audit Saisie (parcours mesurés)
- [ ] Saisie : séances types + refaire la séance
- [ ] Audit Calendrier
- [ ] Groupes : catalogue / lien séance type
- [ ] Réglages : regroupement par thème
- [ ] Premier lancement guidé
- [ ] Play Store : API 36, AAB, confidentialité, suppression de compte

## 10. Questions ouvertes

1. Les séances types : par **exercices** ou par **groupes** (ou les deux) ?
2. Calendrier : quelle vue de régularité (semaines, série de jours, les deux) ?
3. Le module Course reste-t-il dans l'app publiée ?
4. Publier une seule app ou deux variantes ?
