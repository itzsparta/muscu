# Muscu

Carnet de musculation Android en Flutter, conçu pour fonctionner **hors ligne
d'abord** : tout est écrit dans une base SQLite locale, puis synchronisé avec
mon serveur [health-mcp](https://github.com/itzsparta/health-mcp), qui met les
séances à disposition de Claude avec mes données de montre et de balance.

| Séance en cours | Conseils et fréquence | Force et poids |
|---|---|---|
| ![Séance en cours](docs/seance.png) | ![Statistiques](docs/stats.png) | ![Tendances](docs/tendances.png) |

*Captures produites par les tests, avec des données fictives.*

## Fonctionnalités

**Pendant la séance**
- Saisie série par série : charge, répétitions, répétitions en réserve,
  échauffement, dégressives, supersets.
- Charge proposée d'après la séance précédente (double progression : on monte
  les répétitions, puis la charge).
- Minuteur de repos en notification, avec « +30 s » et « Passer » utilisables
  depuis l'écran verrouillé.

**Entre les séances**
- Routines, avec suggestion de la prochaine à faire.
- Détection des plateaux et du volume par muscle hors de la cible de 10 à 20
  séries par semaine, avec l'action à faire à la prochaine séance.
- Tendances de force, de poids et de masse musculaire, estimation du potentiel
  musculaire (FFMI, formule de Casey Butt).
- Import d'un export CSV Strong et export CSV, réimportables sans doublon.

**Sur le bureau** : une extension GNOME (`desktop/`) affiche les dernières
séances dans la barre du haut, avec un jeton en lecture seule.

## Choix techniques

- **Synchronisation** : chaque ligne modifiée est marquée `dirty`, poussée par
  paquets, puis l'app tire les changements depuis un curseur serveur. La
  dernière écriture gagne, les suppressions sont logiques, et l'échange peut
  être rejoué sans risque après une coupure réseau.
- **Notifications** : quand l'app tourne, elle traite elle-même les boutons ;
  sinon un isolat en arrière-plan prend le relais, sans jamais appliquer deux
  fois la même action.
- **Calculs isolés** : progression, échauffement, supersets et statistiques
  sont dans `lib/core/utils/`, séparés de l'interface et testés à part.

| Dossier | Rôle |
|---|---|
| `lib/core/` | Base Drift, synchronisation, import et export, notifications, calculs |
| `lib/features/` | Écrans par domaine : séance, routines, historique, exercices, stats, réglages |
| `test/` | Tests unitaires, tests de widgets et parcours complets sur base en mémoire |
| `desktop/` | Extension GNOME Shell |

**Stack** : Flutter, Riverpod, Drift (SQLite), go_router,
flutter_local_notifications.

## Lancer le projet

```bash
flutter pub get
flutter run
```

L'app fonctionne sans serveur. Pour la synchronisation, déployer health-mcp puis
saisir l'URL du Worker et le jeton `APP_TOKEN` dans Réglages.

## Tests

```bash
flutter analyze
flutter test
```

182 tests, dont un qui affiche chaque écran à la taille d'un téléphone et échoue
au moindre débordement.

## Crédits

Les animations d'exercices sont © [Gym visual](https://gymvisual.com/). Elles
sont chargées à la demande depuis
[exercises-dataset](https://github.com/hasaneyldrm/exercises-dataset) et ne sont
pas copiées dans ce dépôt.
