# myConnectedCar
Application iOS pour informations sur un véhicule connecté (Citroën C5 Aircross Hybrid)

Ce projet est une application iOS qui affiche les informations du véhicule connecté (véhicule de test : Citroën C5 PHEV 2021). L'application est conçue pour être sobre et animée, avec un design inspiré de Tesla et de l'Apple "Liquid Glass".

## Fonctionnalités

- Niveau de batterie et état de charge (SoC, en %)
- Autonomie électrique et temps restant estimé
- État de santé de la batterie (SoH)
- Actions à distance : préconditionnement / chauffage, démarrage et arrêt de charge
- Programmation de la charge et du chauffage

## Source de données

- Données issues de l'API Stellantis Connected Car v4 (ancienne API Groupe PSA).
- Authentification OAuth2 via l'identité Stellantis (compte Citroën).

## Architecture

- SwiftUI uniquement. Swift 6 : isolation `MainActor` par défaut, `async/await`, `@Observable`.
- Cible iOS 27.0, projet au format « synchronized folders » (Xcode 26).
- Pattern MVVM : `Model` (Codable) → `ViewModel` (`@Observable`) → `View`.

## Installation

1. Clonez le dépôt
2. Ouvrez le projet dans Xcode
3. Configurez le client ID OAuth2 dans le fichier `Support/Secrets.plist`
4. Compilez et exécutez

## Utilisation

L'application se connecte à votre compte Citroën et affiche les informations du véhicule.

## Rendu

![Widget](myConnectedCarApp/myConnectedCarApp/Resources/Screenshots/widget.png)

![Trajets](myConnectedCarApp/myConnectedCarApp/Resources/Screenshots/trips.png)

![Détails](myConnectedCarApp/myConnectedCarApp/Resources/Screenshots/details.png)

![Tableau de bord](myConnectedCarApp/myConnectedCarApp/Resources/Screenshots/dashboard.png)
