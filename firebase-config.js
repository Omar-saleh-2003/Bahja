// إعدادات Firebase لمتابع عمر — النسخة ٢.
// القيم دي عامة بطبيعتها: بتعرّف المشروع، ومش بتدي أي صلاحية.
// الوصول بيتحكم فيه Firebase Authentication و firestore.rules.
window.FIREBASE_CONFIG = {
  apiKey: 'AIzaSyDyxKt_CKCmguQviybhtnms2BCHEpIvF_I',
  authDomain: 'omar-tracker-v2.firebaseapp.com',
  projectId: 'omar-tracker-v2',
  storageBucket: 'omar-tracker-v2.firebasestorage.app',
  messagingSenderId: '1078036596057',
  appId: '1:1078036596057:web:000ffc3099817e8c4bf848',
};

(function () {
  if (!window.firebase) {
    console.error('Firebase SDK did not load.');
    return;
  }
  firebase.initializeApp(window.FIREBASE_CONFIG);
  window.fbAuth = firebase.auth();
  window.fbDb = firebase.firestore();
})();
