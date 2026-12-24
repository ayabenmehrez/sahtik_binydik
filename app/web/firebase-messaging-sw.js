importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');

// Valeurs de « web » dans lib/firebase_options.dart.
firebase.initializeApp({
  apiKey: 'AIzaSyBiwvoqnAFbDT0ya9I5H4zKTcJnNTsjwSo',
  appId: '1:328560303490:web:e89ca00e4562a79f4d039b',
  messagingSenderId: '328560303490',
  projectId: 'sa7tikbinydik',
});

// Reçoit les notifications quand l'onglet n'est pas au premier plan.
firebase.messaging();