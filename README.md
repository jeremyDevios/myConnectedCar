# myConnectedCar

Application iOS (SwiftUI) qui affiche les informations d'un véhicule connecté Citroën (véhicule de test : C5 Aircross Hybrid rechargeable, 2021), avec un design sombre, sobre et animé, inspiré de Tesla et du « Liquid Glass » d'Apple.

<p align="center">
  <img src="docs/demo.gif" width="300" alt="Parcours de l'application : tableau de bord, détails du véhicule, trajets et statistiques">
</p>

<p align="center"><em>Captures réalisées en mode démo : véhicule, trajets et position sont fictifs.</em></p>

## Aperçu

| Tableau de bord | Détails | Trajets | Statistiques |
|:---:|:---:|:---:|:---:|
| <img src="docs/dashboard.png" width="200" alt="Tableau de bord"> | <img src="docs/details.png" width="200" alt="Santé des batteries et position"> | <img src="docs/trips.png" width="200" alt="Historique des trajets"> | <img src="docs/statistics.png" width="200" alt="Statistiques des trajets"> |

<p align="center">
  <img src="docs/widget.png" width="420" alt="Widget moyen : batterie, essence et autonomie">
</p>

### Avec un véhicule connecté

| Tableau de bord | Véhicule | Historique |
|:---:|:---:|:---:|
| <img src="docs/app-dashboard.png" width="250" alt="Autonomie, batterie et essence"> | <img src="docs/app-details.png" width="250" alt="Dernier trajet et informations du véhicule"> | <img src="docs/app-trips.png" width="250" alt="Historique complet des trajets"> |

| 7 derniers jours | Statistiques | Consommation |
|:---:|:---:|:---:|
| <img src="docs/app-trips-week.png" width="250" alt="Trajets des 7 derniers jours"> | <img src="docs/app-statistics.png" width="250" alt="Statistiques par semaine"> | <img src="docs/app-durations.png" width="250" alt="Graphiques de consommation et jours de la semaine"> |

<p align="center"><em>Captures de l'application connectée, retouchées : kilométrage, trajets, dates, heures et consommations ont été remplacés par des valeurs fictives.</em></p>

## Fonctionnalités

- Batterie et carburant (niveau, autonomie), autonomie totale
- Charge en cours : vitesse, temps restant et heure de fin estimée
- État de santé de la batterie de traction (SoH), batterie 12 V, limite de charge
- Verrouillage, moteur, alarme, kilométrage, prochain entretien, température extérieure
- Position du véhicule sur une carte, avec itinéraire
- Trajets : historique, statistiques par jour, semaine et mois, coût de l'énergie
- Widgets petit, moyen et grand
- Climatisation à distance (**expérimentale**, voir ci-dessous)

Le démarrage, l'arrêt et la programmation de la charge, ainsi que la programmation du chauffage, **ne sont pas encore implémentés**.

### Climatisation à distance

La commande passe par une activation par SMS et code PIN (OTP), puis par MQTT. Elle n'a **pas encore été validée sur un véhicule réel**. Le service limite à 6 le nombre de codes OTP par jour.

## Source de données

- API Stellantis Connected Car v4 (ancienne API Groupe PSA).
- Authentification OAuth2 via l'identité Stellantis (compte Citroën).

> [!WARNING]
> Cette API n'est pas officielle : elle vient de la rétro-ingénierie de l'application MyCitroën, dont les identifiants sont réutilisés. L'envoi de commandes à distance augmente le risque de détection et de blocage du compte.

## Installation

1. Clonez le dépôt.
2. Copiez `myConnectedCarApp/myConnectedCarApp/Support/Secrets.example.plist` en `Secrets.plist` dans le même dossier, puis renseignez `STELLANTIS_CLIENT_ID` et `STELLANTIS_CLIENT_SECRET`. Ce fichier est ignoré par git : ne le commitez jamais.
3. Ouvrez `myConnectedCarApp/myConnectedCarApp.xcodeproj` dans Xcode.
4. Vérifiez que l'App Group `group.app.vizualy.myConnectedCarApp` est activé pour l'application et le widget (Signing & Capabilities).
5. Compilez, lancez et connectez-vous à votre compte Citroën.

## Mode démo

Pour développer l'interface sans compte ni véhicule, ajoutez un argument de lancement (Edit Scheme → Run → Arguments), en configuration Debug uniquement :

| Argument | Situation simulée |
|---|---|
| `-demo parked` | Véhicule à l'arrêt, débranché |
| `-demo charging` | Charge en cours |
| `-demo empty` | Batterie vide, que le serveur annonce à 100 % |
| `-demo warnings` | Historique des trajets indisponible |
| `-demo offline` | Pas de connexion |
| `-demo slow` | Réponses lentes |

En mode démo, aucune requête n'est envoyée à Stellantis.

## Tests

```sh
xcodebuild test -project myConnectedCarApp/myConnectedCarApp.xcodeproj \
  -scheme myConnectedCarApp \
  -destination 'platform=iOS Simulator,name=iPhone 17e' \
  -parallel-testing-enabled NO
```

## Architecture

- SwiftUI uniquement, isolation `MainActor` par défaut, `async/await`, `@Observable`.
- Cible iOS 27.0, projet au format « synchronized folders ».
- Pattern MVVM : `Model` (Codable) → `ViewModel` (`@Observable`) → `View`.
