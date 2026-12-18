# متابع عمر — النسخة ٢ (Firebase)

النسخة دي من متابع عمر بقت متعددة المستخدمين: حساب لكل واحد، وبيانات معزولة،
ومزامنة بين الأجهزة. الشكل اللي بتشوفه زي ما هو؛ اللي اتغيّر هو الطبقة اللي
بتحفظ البيانات.

المستودع ده نسخة مستقلة. النسخة القديمة (GitHub Pages + APK + Apps Script + Google Sheet)
ما اتلمستش وبتشتغل زي ما هي.

## إيه اللي اتغير

| قبل | بعد |
| --- | --- |
| رابط Apps Script مفتوح لأي حد | Firebase Authentication: بريد وكلمة سر، أو حساب Google |
| كل البيانات JSON في خلية شيت واحدة | مستند Firestore واحد لكل مستخدم على `users/{uid}` |
| مفيش تحقق من الهوية | قواعد أمان: كل مستخدم يقرأ ويكتب مستنده هو بس |
| نسخة واحدة على الجهاز لكل الناس | كاش محلي مربوط بـ uid، فحسابين على نفس المتصفح مايشوفوش بعض |
| خمس عادات ثابتة في الكود | كل حساب بيعرّف عاداته: إضافة، اسم، ترتيب، حذف، تكرار، إيقاف |
| نتيجة اليوم من العادات الثابتة | نتيجة اليوم من عادات المستخدم نفسه، مهما كان عددها |

الصلوات لسه خمسة ثابتين زي ما هي.

## شكل البيانات

مستند واحد لكل مستخدم: `users/{uid}`

```
habits:   [ { id, name, category, frequency, unit, active } ]
tracking: { "2026-12-18": { "habitId": { completed, value, note, loggedAt } } }
prayers:  { "2026-12-18": { Fajr, Dhuhr, Asr, Maghrib, Isha } }
goals:    [ { id, name, value, target } ]
reviews:  { "2026-12-18": { mood, proud } }
journal:  [ { id, title, date, createdAt, text, mood } ]
settings: { name, theme, language }
```

الحساب الجديد بيبدأ من غير عادات: التطبيق بيسأله أول مرة: قائمة عادات جاهزة
ولا قائمة فاضية. أي عادة بعد كده بتاعته هو.

## التشغيل محليًا

الصفحة ملف واحد + إعدادات Firebase، مفيش build.

```bash
python3 -m http.server 8080
# افتح http://localhost:8080
```

لازم تفتحها من سيرفر مش من الملف مباشرة، لأن Firebase Authentication بيفرض
نطاق مصرّح بيه. `localhost` مضاف تلقائيًا في Firebase.

## إعداد Firebase

المشروع: `omar-tracker-v2` (خطة Spark، من غير فاتورة).

1. **Authentication → Sign-in method**: Email/Password و Google مفعّلين.
2. **Firestore**: قاعدة بيانات في `eur3`، ووضع الإنتاج (مقفول افتراضيًا).
3. **Rules**: محتوى `firestore.rules` في المستودع ده هو المنشور.
4. **Authentication → Settings → Authorized domains**: نطاق النشر مضاف.

نشر القواعد من الـ CLI (اختياري):

```bash
firebase deploy --only firestore:rules --project omar-tracker-v2
```

## قواعد الأمان

```js
match /users/{uid} {
  allow get: if request.auth != null && request.auth.uid == uid;
  allow list: if false;
  allow create, update: if request.auth != null && request.auth.uid == uid && validState(request.resource.data);
  allow delete: if false;
}
```

- مفيش قراءة لقائمة المستخدمين (`list` مقفول)، فمستندات حد تاني مش بتتقرأ.
- كل مسار غير `/users/{uid}` مقفول.
- `validState` بتتحقق من شكل المستند وحجمه قبل أي كتابة.

## حدود معروفة

- **التسجيلات الصوتية في اليوميات مش مفعّلة**: محتاجة Firebase Storage، والـ Storage
  مش داخل الخطة المجانية بالشكل اللي التطبيق بيستخدمه. اليوميات النصية شغالة عادي.
- **المدرّب الذكي** (`askGemini` و`getDailyWelcome`) كان متوقف من ١٤ أكتوبر 2026 في
  النسخة القديمة، ولسه مش موصول في النسخة دي.
- **خطة Spark**: ١ جيجا تخزين، ٥٠ ألف قراءة و٢٠ ألف كتابة في اليوم. كفاية لمستخدم
  واحد أو عشرة، ومش كفاية لمنتج كبير من غير ترقية.
- **آخر كتابة تفوز**: مستند واحد لكل مستخدم، فلو نفس الحساب مفتوح على جهازين في نفس
  اللحظة، آخر كتابة هي اللي تثبت.
