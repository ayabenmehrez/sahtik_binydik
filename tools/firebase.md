# Activer les notifications push

À faire une seule fois. Durée : environ 15 minutes. Sans ces étapes, l'application marche normalement, mais sans push.

## 1. Ouvrir ou créer le projet Firebase

Ouvrez <https://console.firebase.google.com>.

- **Vous voyez déjà un projet pour l'application :** ouvrez-le. C'est sûrement celui dont la clé est déjà dans Supabase.
- **Vous n'en voyez pas :** « Créer un projet », nom `sahtek-bin-ydik`, sans Google Analytics. (Ou demandez à la personne de l'équipe qui a créé le premier de vous y ajouter.)

## 2. Android

1. Roue dentée > **Paramètres du projet** > **Général** > **Ajouter une application** > Android.
2. Nom du package, exactement : `tn.healthconnect.healthconnect`. Le reste peut rester vide.
3. Téléchargez `google-services.json` et mettez-le dans `app\android\app\`.
4. Passez les autres étapes que Firebase affiche : elles sont déjà faites dans le code.

## 3. Web

1. Même page > **Ajouter une application** > Web (`</>`), nom `sahtek web`, sans Hosting.
2. Onglet **Cloud Messaging** > **Certificats Web Push** > **Générer une paire de clés**.
3. Ajoutez ces cinq lignes dans `app\dart_defines.json`, avec les valeurs affichées par Firebase (elles sont publiques) :

```json
"FIREBASE_API_KEY": "apiKey",
"FIREBASE_APP_ID": "appId",
"FIREBASE_MESSAGING_SENDER_ID": "messagingSenderId",
"FIREBASE_PROJECT_ID": "projectId",
"FIREBASE_VAPID_KEY": "la paire de clés Web Push"
```

Il faut une virgule entre chaque ligne, et aussi après la dernière ligne qui était déjà là.

## 4. Régler Supabase

Aujourd'hui, la base et la fonction d'envoi n'ont pas le même secret : tous les envois sont refusés. Le script ci-dessous met le même des deux côtés, sans rien afficher. Il modifie le projet Supabase en ligne.

**Il faut la clé de service** (au 23 décembre, celle de Supabase est vide) :

1. Paramètres du projet > **Comptes de service** > **Générer une nouvelle clé privée**.
2. Laissez le fichier dans Téléchargements. **Cette clé est secrète** : ni dans le dossier du projet, ni dans une conversation.
3. Depuis le dossier du projet, en remplaçant le nom du fichier :

```powershell
node tools/configurer_push.mjs "$HOME\Downloads\NOM-DU-FICHIER.json"
```

4. Quand le script dit « C'est réglé », supprimez ce fichier.

**Plus tard, pour changer seulement le secret partagé :**

```powershell
node tools/configurer_push.mjs
```

## 5. Essayer

Compilez l'application, connectez-vous en client, acceptez les notifications, puis fermez l'application. Faites confirmer un rendez-vous ou une réservation : le message doit arriver en quelques secondes.

Sur iPhone, les notifications restent seulement dans l'application (cahier des charges, partie 2).
