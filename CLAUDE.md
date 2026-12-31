# CLAUDE.md

Ce fichier guide Claude Code dans le développement de **myConnectedCar**, une application iOS (SwiftUI) qui présente les données d'un véhicule connecté — véhicule de test : Citroën C5 PHEV 2021 (plateforme Stellantis) — avec un design moderne, sobre et animé, inspiré de l'application Tesla.

## Objectif

Application iOS sobre et animée qui rend lisibles d'un coup d'œil les informations du véhicule :

- Niveau de batterie et état de charge (SoC, en %)
- Autonomie électrique et temps restant estimé (fin de charge, etc.)
- État de santé de la batterie (SoH)
- Actions à distance : préconditionnement / chauffage, démarrage et arrêt de charge
- Programmation de la charge et du chauffage

## Source de données

- Données issues de l'API Stellantis **Connected Car v4** (ancienne API Groupe PSA).
- Références de fonctionnement :
  - https://github.com/andreadegiovine/homeassistant-stellantis-vehicles (intégration Home Assistant de référence)
  - `psa_car_controller` / `pydostellantis` (flobz) : librairie de référence pour l'API v4
- Authentification **OAuth2** via l'identité Stellantis (compte Citroën).
- **Attention** : API non officielle (rétro-ingénierie de l'app MyCitroën). Les `client_id`/`client_secret` sont ceux de l'app officielle. Lecture seule = discret ; commandes à distance (OTP + MQTT) = risque accru (détection/ban). À signaler à l'utilisateur.

## Référence API (confirmée — Citroën / FR)

**OAuth2** :
- Authorize : `https://idpcvs.citroen.com/am/oauth2/authorize`
- Token : `https://idpcvs.citroen.com/am/oauth2/access_token`
- realm / client_id : `clientsB2CCitroen` · scheme de redirection : `mymacsdk` (`mymacsdk://oauth2redirect/{cc}`)
- Scopes : `openid profile email` · login page Gigya (JS) + consent ForgeRock
- Refresh : `grant_type=refresh_token` (rate limit 6/30 min)
- Headers API : `Authorization: Bearer {access_token}`, `x-introspect-realm: clientsB2CCitroen`, `Accept: application/hal+json`
- Les client_id/client_secret proviennent du repo HA (`client/psa/configs.json`) ; **ne pas les committer**, les injecter via config.

**REST (lecture seule)** — base `https://api.groupe-psa.com/connectedcar/v4` :
- `GET /user/vehicles` → id, vin, motorization, image
- `GET /user/vehicles/{id}/status` → `energies[]` (type Electric/Fuel : `level` %, `autonomy` km, `residual` kWh, `extension.electric.charging.{status,plugged,chargingMode,chargingRate,remainingTime,nextDelayedTime}`, `extension.electric.battery.health.{capacity,resistance}` = SoH), `preconditioning.airConditioning.{status,programs}`, `environment`, `odometer`, `kinetic`, `ignition`, `doorsState`, `alarm`, `privacy`, `lastPosition`
- `GET /user/vehicles/{id}/maintenance` → `mileageBeforeMaintenance`, `daysBeforeMaintenance`
- `GET /user/vehicles/{id}/trips` → historique de trajets

**Commandes à distance (Phase 2, MQTT + OTP InWebo)** :
- OTP : `POST /applications/cvs/v4/mobile/smsCode` (envoi SMS), puis flux crypto RSA-OAEP/AES contre `https://otp.mpsa.com` (PIN utilisateur, limite 6 OTP/jour)
- Token remote : `POST /connectedcar/v4/virtualkey/remoteaccess/token` (`grant_type=password`, password = OTP)
- MQTT : `mwa.mpsa.com:8885` (TLS), username `IMA_OAUTH_ACCESS_TOKEN`, topics `psa/RemoteServices/from/cid/{customer_id}/{service}`
- Services : `/VehCharge` (charge immédiate/différée, heure), `/VehCharge/state` (wakeup), `/ThermalPrecond` (préconditionnement asap + programs), `/Doors`, `/Horn`, `/Lights`

## Architecture

- **SwiftUI** uniquement. Swift 6 : isolation `MainActor` par défaut, `async/await`, `@Observable`.
- Cible **iOS 27.0**, projet au format « synchronized folders » (Xcode 26).
- Pattern **MVVM** : `Model` (Codable) → `ViewModel` (`@Observable`) → `View`.
- Couche réseau isolée derrière un protocole `APIClient`, découplée de SwiftUI → testable et mockable (un **mode démo** sans API doit exister pour développer l'UI).
- Concurrence : `actor` pour le client API et le gestionnaire de tokens OAuth2.

## Sécurité (non négociable)

- **Aucun secret** (client secret, token) en dur dans le code ni dans git.
- Tokens OAuth2 (access + refresh) stockés dans le **Keychain** (`Security`), jamais dans `UserDefaults`.
- Client ID / secret injectés via configuration (`xcconfig` / secrets), ignorés par `.gitignore`.
- Commandes distantes (chauffage, charge) : déclenchement explicite, confirmation utilisateur, gestion d'erreur claire.

## Design (référence Tesla / Apple « Liquid Glass »)

- Thème **sombre** par défaut, fond quasi noir, accent unique, forte hiérarchie typographique.
- Lecture directe : grand chiffre central (batterie / autonomie), informations secondaires discrètes.
- Cartes translucides (verre), coins arrondis généreux, espacement 16–20 pt.
- Animations fluides et **utiles** (barres de progression, transitions d'état), jamais gratuites ; respecter l'option « réduire les animations ».
- États visuels explicites : branché / en charge / chargé / erreur / hors ligne.

## Règles de codage Swift / SwiftUI

- Petites vues composables, une responsabilité par vue.
- `@Observable` plutôt que `ObservableObject` (iOS 17+).
- Textes localisés (String Catalog), pas de chaîne en dur dans les vues.
- Unités et formats centralisés (km, %, kWh, minutes) — pas de formatage éparpillé.
- Préviews SwiftUI pour chaque écran, alimentées par des données de démo.
- Pas de force-unwrap (`!`) ; gestion d'erreur explicite (`throws` / `Result`).
- **Toujours qualifier `@SwiftUI.Environment(...)`** (pas `@Environment(...)`) : ce projet active `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY`, ce qui rend `Environment` ambigu → « struct 'Environment' cannot be used as an attribute ».
- Annoter explicitement le type des `@Environment` (ex. `private var reduceMotion: Bool`), sinon erreur « type annotation missing in pattern ».

## Structure cible

```
myConnectedCarApp/
  myConnectedCarApp/
    MyApp.swift
    App/                # point d'entrée, scènes
    Models/             # Codable + types métier (Vehicle, Battery, Charge, SoH…)
    Networking/         # APIClient, OAuth2, Keychain
    ViewModels/
    Views/
    DesignSystem/       # couleurs, typo, composants réutilisables
    Resources/
```

## Conventions Git

- Commits atomiques et descriptifs.
- Ne jamais committer de secrets, tokens, `xcuserdata/` (déjà ignoré) ou fichiers de config de secrets.

## Configuration manuelle requise (à faire une fois dans Xcode)

- **Déclarer l'URL scheme `mymacsdk`** : cible `myConnectedCarApp` → Info → URL Types → ajouter un scheme `mymacsdk`. Indispensable pour le retour de `ASWebAuthenticationSession` (redirect `mymacsdk://oauth2redirect/fr`).
- **Secrets** : `Support/Secrets.plist` (gitignoré) contient déjà le `client_id`/`client_secret` Citroën FR ; `Support/Secrets.example.plist` (versionné) sert de modèle. Ne jamais committer `Secrets.plist`.
- **App Group `group.app.vizualy.myConnectedCarApp`** : partagé entre l'app et l'extension widget pour l'instantané `WidgetSnapshot`. Les deux cibles ont déjà `CODE_SIGN_ENTITLEMENTS` (fichiers `.entitlements`) ; au premier build sur appareil, Xcode (signature automatique) doit provisionner ce groupe. Si l'App Group n'apparaît pas, l'activer dans Signing & Capabilities pour les deux cibles.

## État d'avancement

- ✅ Phase 1 (lecture seule) : `App/AppConfig` + `Secrets`, `Models/` (Vehicle, VehicleStatus avec énergie/charge/SoH/préconditionnement), `Networking/` (Keychain, OAuth2 `ASWebAuthenticationSession`, client REST), `ViewModels/DashboardModel`, `ContentView` minimal. **Compile (`xcodebuild build`, simulator).**
- ⏳ Phase 2 (commandes) : préconditionnement écrit (`InWeboOTP`, `RemoteTokenManager`, `RemoteCommandClient`, `ClimateModel` avec confirmation par relecture du statut) mais **jamais validé sur véhicule réel** (OTP, format des programmes). La charge (démarrage, arrêt, programmation) reste à faire.
- ✅ Tests unitaires : target `myConnectedCarAppTests` (Swift Testing), schéma partagé lancé en `-demo parked`.
- ✅ Localisation : String Catalogs (`Localizable.xcstrings`) pour l'app et le widget, langue source `fr`.
- ℹ️ Images du README dans `docs/` : uniquement des captures du mode démo (dépôt public, jamais de données réelles).
- ✅ Phase 3 (UI lecture) : dashboard animé (anneau batterie + %, autonomie, carte de charge, SoH/température/kilométrage/énergie, préconditionnement), Liquid Glass + thème sombre. `Views/`, `DesignSystem/` (Theme, GlassCard, Formatting).
- ✅ Widgets (petit / moyen / grand) : target `myConnectedCarWidget`, instantané partagé via App Group (`WidgetSnapshotStore` écrit par `DashboardModel.load()`), jauge « liquide » statique (batterie/essence), état de charge, autonomie. **Compile (`xcodebuild build`, simulator).**
