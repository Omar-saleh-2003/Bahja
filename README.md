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
| كل البيانات JSON في خلية شيت واحدة | مستند بروفايل + مجموعات فرعية لكل مستخدم تحت `users/{uid}` |
| مفيش تحقق من الهوية | قواعد أمان: كل مستخدم يقرأ ويكتب شجرته هو بس |
| نسخة واحدة على الجهاز لكل الناس | كاش محلي مربوط بـ uid، فحسابين على نفس المتصفح مايشوفوش بعض |
| خمس عادات ثابتة في الكود | كل حساب بيعرّف عاداته: إضافة، اسم، ترتيب، حذف، تكرار، إيقاف |
| نتيجة اليوم من العادات الثابتة | نتيجة اليوم من عادات المستخدم نفسه، مهما كان عددها |

الصلوات لسه خمسة ثابتين زي ما هي.

## شكل البيانات

مستند بروفايل لكل مستخدم، وبعده مجموعات فرعية (subcollections) لكل نوع بيانات:

```
users/{uid}
  schemaVersion: 2
  displayName, locale, timezone, prayerMethod, theme, tone

users/{uid}/habits/{habitId}
  name, category, frequency, unit, active, order

users/{uid}/checkins/{YYYY-MM-DD}
  date, prayers{Fajr..Isha}, habits{habitId:{completed,value,note,loggedAt}},
  mood, proud, weight, prayerMarks{Fajr..Isha: وقت ما اتسجّلت الصلاة}

users/{uid}/journals/{entryId}
  title, date, createdAt, text, mood, audioUrl?

users/{uid}/goals/{goalId}
  name, value, target, order

users/{uid}/reviews/{weekId}
  weekId, score, note, createdAt
```

- **مفتاح التاريخ يوم محلي** عند المستخدم (`YYYY-MM-DD` من تقويم جهازه)، مش UTC.
- **السلاسل (streaks) بتتحسب في التطبيق** من مستندات الأيام، ومش متخزنة في أي حقل
  ممكن الكتابة فيه.
- **نوافذ الصلاة بتتحسب في التطبيق** من `prayerMarks` ووقت تسجيل كل عادة (`loggedAt`)،
  ومفيش أي نسبة متخزنة: الفجر→الضهر، الضهر→المغرب، المغرب→آخر اليوم، ولو اليوم مفيهوش
  تسجيلات بترجع لساعات ثابتة بالتوقيت المحلي (٥-١١، ١١-١٦، ١٦-٢٢).
- الكتابة تفاضلية: أي تغيير بيكتب المستند اللي اتغير بس (يوم واحد، عادة واحدة، إدخال
  يومية واحد)، مش كل البيانات.
- ترتيب العادات والأهداف محفوظ في حقل `order`، فالسحب والترتيب بيفضل زي ما هو.

### الترقية من النسخة الأولى

أي مستخدم اتفتح له مستند بالشكل القديم (كل البيانات في مستند واحد) بيتحوّل تلقائيًا
أول مرة يدخل بعد الترقية: التطبيق يقرأ المستند القديم، يكتب الشجرة الجديدة، ويستبدل
المستند القديم بالبروفايل الجديد. الحسابات اللي اتعملت في البيتا بتتحول بنفس الطريقة.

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
  allow get: if request.auth.uid == uid;      // البروفايل بس، ومفيش list
  allow create, update: if request.auth.uid == uid && okProfile(request.resource.data);

  match /habits/{habitId}   { allow read, create, update, delete: if owner(uid) && okHabit(...); }
  match /checkins/{day}     { allow read, create, update, delete: if owner(uid) && okCheckin(..., day); }
  match /journals/{entryId} { allow read, create, update, delete: if owner(uid) && okJournal(...); }
  match /goals/{goalId}     { allow read, create, update, delete: if owner(uid) && okGoal(...); }
  match /reviews/{weekId}   { allow read, create, update, delete: if owner(uid) && okReview(..., weekId); }
}

match /{document=**} { allow read, write: if false; }
```

- كل مسار متحقق من `request.auth.uid`؛ مفيش كتابة بره شجرة المستخدم.
- `list` على مجموعة المستخدمين مقفول، فمستندات حد تاني مش بتتقرأ.
- كل مستند بيتحقق من شكله وحجمه قبل الكتابة، ومفتاح اليوم لازم يطابق `date`.
- أي مسار غير `/users/{uid}/...` مقفول.

## حدود معروفة

- **التسجيلات الصوتية في اليوميات مش مفعّلة**: محتاجة Firebase Storage، والـ Storage
  مش داخل الخطة المجانية بالشكل اللي التطبيق بيستخدمه. اليوميات النصية شغالة عادي.
- **المدرّب الذكي اتشال بالكامل** من النسخة دي. هيرجع بعد البيتا العامة.
- **خطة Spark**: ١ جيجا تخزين، ٥٠ ألف قراءة و٢٠ ألف كتابة في اليوم. كفاية لمستخدم
  واحد أو عشرة، ومش كفاية لمنتج كبير من غير ترقية.
- **آخر كتابة تفوز**: مستند واحد لكل مستخدم، فلو نفس الحساب مفتوح على جهازين في نفس
  اللحظة، آخر كتابة هي اللي تثبت.
