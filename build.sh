#!/usr/bin/env bash
# Build the Tracker Life APK on a GitHub runner.
# Everything the Android project needs is generated here, because the app's web
# build lives at the repository root and this keeps a single copy of it.
set -euo pipefail

set -euo pipefail
mkdir -p app/src/main/java/com/omarsaleh/lifetracker/v2 \
         app/src/main/res/values app/src/main/res/values-ar app/src/main/res/values-night \
         app/src/main/res/drawable app/src/main/res/mipmap-hdpi app/src/main/res/mipmap-xhdpi \
         app/src/main/res/mipmap-xxhdpi app/src/main/assets/firebase-sdk
cat > app/src/main/java/com/omarsaleh/lifetracker/v2/MainActivity.java <<'JAVA_EOF'
package com.omarsaleh.lifetracker.v2;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.res.Configuration;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.text.InputType;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.webkit.JavascriptInterface;
import android.webkit.JsPromptResult;
import android.webkit.JsResult;
import android.webkit.PermissionRequest;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.EditText;
import android.widget.FrameLayout;

import com.google.android.gms.auth.api.identity.BeginSignInRequest;
import com.google.android.gms.auth.api.identity.BeginSignInResult;
import com.google.android.gms.auth.api.identity.Identity;
import com.google.android.gms.auth.api.identity.SignInClient;
import com.google.android.gms.auth.api.identity.SignInCredential;
import com.google.android.gms.common.ConnectionResult;
import com.google.android.gms.common.GoogleApiAvailability;
import com.google.android.gms.common.api.ApiException;
import com.google.android.gms.tasks.OnFailureListener;
import com.google.android.gms.tasks.OnSuccessListener;

import org.json.JSONObject;

import java.io.ByteArrayOutputStream;

import java.io.IOException;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Map;

/**
 * AKP — self-contained build.
 *
 * The whole web app (index.html, firebase-config.js, the Firebase SDK, the manifest,
 * icons and the service worker) ships inside the APK and is served to the WebView
 * from the app's own assets over a private https origin. Nothing is fetched from a
 * remote URL to start the app; only Firebase API calls leave the device, and they
 * fail quietly when there is no connection while Firestore serves its local cache.
 */
public class MainActivity extends Activity {

    private static final String ASSET_HOST = "appassets.androidplatform.net";
    private static final String START_URL = "https://" + ASSET_HOST + "/index.html";
    private static final int FILE_CHOOSER_REQUEST = 4101;
    private static final int GOOGLE_SIGN_IN_REQUEST = 4102;

    /** Web OAuth client of the Firebase project. The ID token comes back for this audience. */
    private static final String WEB_CLIENT_ID =
            "1078036596057-sojjbdb5tm85d3ecv81o2dj5dddtr5jk.apps.googleusercontent.com";

    private WebView webView;
    private ValueCallback<Uri[]> fileCallback;

    private boolean isDark() {
        int mode = getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK;
        return mode == Configuration.UI_MODE_NIGHT_YES;
    }

    private static String mimeFor(String path) {
        String p = path.toLowerCase();
        if (p.endsWith(".html") || p.endsWith(".htm")) return "text/html";
        if (p.endsWith(".js")) return "application/javascript";
        if (p.endsWith(".json") || p.endsWith(".webmanifest")) return "application/json";
        if (p.endsWith(".css")) return "text/css";
        if (p.endsWith(".png")) return "image/png";
        if (p.endsWith(".svg")) return "image/svg+xml";
        if (p.endsWith(".woff2")) return "font/woff2";
        if (p.endsWith(".woff")) return "font/woff";
        if (p.endsWith(".ico")) return "image/x-icon";
        return "application/octet-stream";
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        setTheme(R.style.AppTheme);
        super.onCreate(savedInstanceState);

        int bg = isDark() ? Color.parseColor("#1a140e") : Color.parseColor("#fff6ea");
        Window window = getWindow();
        window.setStatusBarColor(bg);
        window.setNavigationBarColor(bg);

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(bg);

        webView = new WebView(this);
        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setUseWideViewPort(true);
        s.setLoadWithOverviewMode(true);
        s.setSupportZoom(false);
        s.setBuiltInZoomControls(false);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        s.setCacheMode(WebSettings.LOAD_DEFAULT);

        webView.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                Uri uri = request.getUrl();
                if (uri == null || !ASSET_HOST.equals(uri.getHost())) return null;
                String path = uri.getPath();
                if (path == null || path.equals("/") || path.isEmpty()) path = "/index.html";
                String assetPath = path.startsWith("/") ? path.substring(1) : path;
                try {
                    InputStream stream = getAssets().open(assetPath);
                    Map<String, String> headers = new HashMap<String, String>();
                    headers.put("Cache-Control", "no-cache");
                    WebResourceResponse response =
                            new WebResourceResponse(mimeFor(assetPath), "UTF-8", stream);
                    response.setResponseHeaders(headers);
                    return response;
                } catch (IOException e) {
                    return null;
                }
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                Uri uri = request.getUrl();
                if (uri == null) return false;
                if (ASSET_HOST.equals(uri.getHost())) return false;
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, uri));
                } catch (ActivityNotFoundException ignored) {
                }
                return true;
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                if (webView != null && webView.getVisibility() != View.VISIBLE) {
                    webView.setVisibility(View.VISIBLE);
                }
                injectBridge(view);
            }
        });

        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public void onPermissionRequest(final PermissionRequest request) {
                runOnUiThread(new Runnable() {
                    public void run() {
                        // Grant the microphone only, and only because the journal's voice
                        // recorder asks for it. Nothing in the tracker needs a camera, so any
                        // other request is refused instead of being handed over.
                        java.util.List<String> granted = new java.util.ArrayList<String>();
                        for (String resource : request.getResources()) {
                            if (PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(resource)) {
                                granted.add(resource);
                            }
                        }
                        if (granted.isEmpty()) {
                            request.deny();
                        } else {
                            request.grant(granted.toArray(new String[0]));
                        }
                    }
                });
            }

            // window.prompt() returns null and window.confirm() returns false in a WebView
            // unless the host answers them. The tracker builds its goals, habit removal and
            // confirmations on those two calls, so without this they silently do nothing.
            @Override
            public boolean onJsPrompt(WebView view, String url, String message, String defaultValue,
                                      final JsPromptResult result) {
                final EditText input = new EditText(MainActivity.this);
                input.setInputType(InputType.TYPE_CLASS_TEXT);
                if (defaultValue != null) {
                    input.setText(defaultValue);
                    input.setSelection(input.getText().length());
                }
                new AlertDialog.Builder(MainActivity.this)
                        .setMessage(message)
                        .setView(input)
                        .setPositiveButton(android.R.string.ok, new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface dialog, int which) {
                                result.confirm(input.getText().toString());
                            }
                        })
                        .setNegativeButton(android.R.string.cancel, new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface dialog, int which) {
                                result.cancel();
                            }
                        })
                        .setOnCancelListener(new DialogInterface.OnCancelListener() {
                            public void onCancel(DialogInterface dialog) {
                                result.cancel();
                            }
                        })
                        .show();
                return true;
            }

            @Override
            public boolean onJsConfirm(WebView view, String url, String message, final JsResult result) {
                new AlertDialog.Builder(MainActivity.this)
                        .setMessage(message)
                        .setPositiveButton(android.R.string.ok, new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface dialog, int which) {
                                result.confirm();
                            }
                        })
                        .setNegativeButton(android.R.string.cancel, new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface dialog, int which) {
                                result.cancel();
                            }
                        })
                        .setOnCancelListener(new DialogInterface.OnCancelListener() {
                            public void onCancel(DialogInterface dialog) {
                                result.cancel();
                            }
                        })
                        .show();
                return true;
            }

            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback, FileChooserParams params) {
                if (fileCallback != null) fileCallback.onReceiveValue(null);
                fileCallback = callback;
                try {
                    Intent intent = new Intent(Intent.ACTION_GET_CONTENT);
                    intent.addCategory(Intent.CATEGORY_OPENABLE);
                    intent.setType("*/*");
                    startActivityForResult(Intent.createChooser(intent, "Choose file"), FILE_CHOOSER_REQUEST);
                    return true;
                } catch (ActivityNotFoundException e) {
                    fileCallback = null;
                    return false;
                }
            }
        });

        root.addView(webView, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        setContentView(root);

        webView.addJavascriptInterface(new NativeBridge(), "AndroidNative");

        webView.loadUrl(START_URL);
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode == FILE_CHOOSER_REQUEST) {
            Uri[] result = null;
            if (resultCode == Activity.RESULT_OK && data != null && data.getData() != null) {
                result = new Uri[]{data.getData()};
            }
            if (fileCallback != null) {
                fileCallback.onReceiveValue(result);
                fileCallback = null;
            }
            return;
        }
        if (requestCode == GOOGLE_SIGN_IN_REQUEST) {
            handleGoogleResult(resultCode, data);
            return;
        }
        super.onActivityResult(requestCode, resultCode, data);
    }

    @Override
    public void onBackPressed() {
        if (webView != null && webView.canGoBack()) {
            webView.goBack();
            return;
        }
        super.onBackPressed();
    }

    @Override
    protected void onDestroy() {
        if (webView != null) webView.destroy();
        super.onDestroy();
    }

    /** Called from the page: the Google button now starts the native account picker. */
    private class NativeBridge {
        @JavascriptInterface
        public void googleSignIn() {
            try {
                runOnUiThread(new Runnable() {
                    public void run() {
                        try {
                            startNativeGoogleSignIn();
                        } catch (Throwable t) {
                            deliverGoogleError(-5, describe(t));
                        }
                    }
                });
            } catch (Throwable ignored) {
            }
        }
    }

    private void startNativeGoogleSignIn() {
        try {
            int status = GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(this);
            if (status != ConnectionResult.SUCCESS) {
                deliverGoogleError(status, "Google Play services unavailable");
                return;
            }
            SignInClient client = Identity.getSignInClient(this);
            BeginSignInRequest request = BeginSignInRequest.builder()
                    .setGoogleIdTokenRequestOptions(
                            BeginSignInRequest.GoogleIdTokenRequestOptions.builder()
                                    .setSupported(true)
                                    .setServerClientId(WEB_CLIENT_ID)
                                    .setFilterByAuthorizedAccounts(false)
                                    .build())
                    .setAutoSelectEnabled(false)
                    .build();
            client.beginSignIn(request)
                    .addOnSuccessListener(new OnSuccessListener<BeginSignInResult>() {
                        @Override
                        public void onSuccess(BeginSignInResult result) {
                            try {
                                startIntentSenderForResult(
                                        result.getPendingIntent().getIntentSender(),
                                        GOOGLE_SIGN_IN_REQUEST, null, 0, 0, 0);
                            } catch (Throwable t) {
                                deliverGoogleError(-3, describe(t));
                            }
                        }
                    })
                    .addOnFailureListener(new OnFailureListener() {
                        @Override
                        public void onFailure(Exception e) {
                            if (e instanceof ApiException) {
                                deliverGoogleError(((ApiException) e).getStatusCode(), e.getMessage());
                            } else {
                                deliverGoogleError(-6, describe(e));
                            }
                        }
                    });
        } catch (Throwable t) {
            deliverGoogleError(-2, describe(t));
        }
    }

    private static String describe(Throwable t) {
        String message = t.getMessage();
        String name = t.getClass().getSimpleName();
        return message == null ? name : name + ": " + message;
    }

    private void handleGoogleResult(int resultCode, Intent data) {
        try {
            if (data == null) {
                deliverGoogleError(12501, "no result from the Google sign-in screen");
                return;
            }
            SignInCredential credential = Identity.getSignInClient(this).getSignInCredentialFromIntent(data);
            String idToken = credential == null ? null : credential.getGoogleIdToken();
            if (idToken == null) {
                deliverGoogleError(-1, "no id token returned");
            } else {
                deliverGoogleToken(idToken);
            }
        } catch (ApiException e) {
            deliverGoogleError(e.getStatusCode(), e.getMessage());
        } catch (Throwable t) {
            deliverGoogleError(-4, describe(t));
        }
    }

    private void deliverGoogleToken(String idToken) {
        if (webView == null) return;
        try {
            webView.evaluateJavascript(
                    "window.__nativeGoogleToken && window.__nativeGoogleToken(" + JSONObject.quote(idToken) + ");",
                    null);
        } catch (Throwable ignored) {
        }
    }

    private void deliverGoogleError(int code, String message) {
        if (webView == null) return;
        try {
            webView.evaluateJavascript(
                    "window.__nativeGoogleError && window.__nativeGoogleError(" + code + ","
                            + JSONObject.quote(message == null ? "" : message) + ");",
                    null);
        } catch (Throwable ignored) {
        }
    }

    /** Put the Google-button hook into the page without editing the page's own scripts. */
    private void injectBridge(WebView view) {
        try {
            InputStream in = getAssets().open("native-bridge.js");
            ByteArrayOutputStream buffer = new ByteArrayOutputStream();
            byte[] chunk = new byte[4096];
            int read;
            while ((read = in.read(chunk)) > 0) buffer.write(chunk, 0, read);
            in.close();
            view.evaluateJavascript(new String(buffer.toByteArray(), "UTF-8"), null);
        } catch (IOException ignored) {
        }
    }
}
JAVA_EOF
cat > app/src/main/assets/native-bridge.js <<'BRIDGE_EOF'
(function () {
  if (window.__trackerNativeGoogle) return;
  window.__trackerNativeGoogle = true;

  function errEl() { return document.getElementById('authError'); }
  function say(msg) {
    var e = errEl();
    if (!e) return;
    e.textContent = msg || '';
    e.hidden = !msg;
  }

  window.__nativeGoogleToken = function (idToken) {
    say('');
    try {
      var cred = firebase.auth.GoogleAuthProvider.credential(idToken);
      firebase.auth().signInWithCredential(cred).catch(function (err) {
        say('تعذّر الدخول بحساب Google (' + ((err && (err.code || err.message)) || '') + '). جرّب البريد وكلمة السر.');
      });
    } catch (err) {
      say('تعذّر الدخول بحساب Google. جرّب البريد وكلمة السر.');
    }
  };

  window.__nativeGoogleError = function (code, message) {
    say('تعذّر فتح حساب Google على الجهاز ده (' + code + '). استخدم البريد وكلمة السر.');
  };

  document.addEventListener('click', function (ev) {
    var t = ev.target;
    while (t && t.nodeType === 1 && t.id !== 'googleBtn') t = t.parentElement;
    if (!t || t.id !== 'googleBtn') return;
    ev.preventDefault();
    ev.stopPropagation();
    if (ev.stopImmediatePropagation) ev.stopImmediatePropagation();
    say('');
    try {
      if (window.AndroidNative && window.AndroidNative.googleSignIn) {
        window.AndroidNative.googleSignIn();
      }
    } catch (err) {
      say('تعذّر فتح حساب Google. استخدم البريد وكلمة السر.');
    }
  }, true);
})();
BRIDGE_EOF
cat > app/src/main/res/values/strings.xml <<'RES_VALUES_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">Tracker Life</string>
</resources>
RES_VALUES_EOF
cat > app/src/main/res/values/colors.xml <<'RES_VALUES_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="splash_bg">#fff6ea</color>
</resources>
RES_VALUES_EOF
cat > app/src/main/res/values/styles.xml <<'RES_VALUES_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="AppTheme" parent="@android:style/Theme.Material.Light.NoActionBar">
        <item name="android:windowBackground">@color/splash_bg</item>
        <item name="android:statusBarColor">@color/splash_bg</item>
        <item name="android:navigationBarColor">@color/splash_bg</item>
    </style>
    <style name="SplashTheme" parent="@android:style/Theme.Material.Light.NoActionBar">
        <item name="android:windowBackground">@drawable/splash</item>
        <item name="android:statusBarColor">@color/splash_bg</item>
        <item name="android:navigationBarColor">@color/splash_bg</item>
    </style>
</resources>
RES_VALUES_EOF
cat > app/src/main/res/values-ar/strings.xml <<'RES_VALUES_AR_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">تراكر لايف</string>
</resources>
RES_VALUES_AR_EOF
cat > app/src/main/res/values-night/colors.xml <<'RES_VALUES_NIGHT_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="splash_bg">#1a140e</color>
</resources>
RES_VALUES_NIGHT_EOF
cat > app/src/main/res/values-night/styles.xml <<'RES_VALUES_NIGHT_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="AppTheme" parent="@android:style/Theme.Material.NoActionBar">
        <item name="android:windowBackground">@color/splash_bg</item>
        <item name="android:statusBarColor">@color/splash_bg</item>
        <item name="android:navigationBarColor">@color/splash_bg</item>
    </style>
    <style name="SplashTheme" parent="@android:style/Theme.Material.NoActionBar">
        <item name="android:windowBackground">@drawable/splash</item>
        <item name="android:statusBarColor">@color/splash_bg</item>
        <item name="android:navigationBarColor">@color/splash_bg</item>
    </style>
</resources>
RES_VALUES_NIGHT_EOF
cat > app/src/main/res/drawable/splash.xml <<'RES_DRAWABLE_EOF'
<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/splash_bg" />
    <item android:gravity="center">
        <bitmap android:src="@mipmap/ic_launcher" android:gravity="center" />
    </item>
</layer-list>
RES_DRAWABLE_EOF
cat > settings.gradle <<'SETTINGS_EOF'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "TrackerLife"
include ':app'
SETTINGS_EOF
cat > build.gradle <<'ROOT_EOF'
plugins {
    id 'com.android.application' version '8.5.2' apply false
}
ROOT_EOF
cat > gradle.properties <<'PROPS_EOF'
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
android.nonTransitiveRClass=false
PROPS_EOF
cat > app/build.gradle <<'APP_EOF'
plugins {
    id 'com.android.application'
}

android {
    namespace 'com.omarsaleh.lifetracker.v2'
    compileSdk 34

    defaultConfig {
        applicationId "com.omarsaleh.lifetracker.v2"
        minSdk 24
        targetSdk 34
        versionCode 14
        versionName "2.3.4"
    }

    signingConfigs {
        release {
            storeFile rootProject.file('keystore.jks')
            storePassword System.getenv('KEYSTORE_PASSWORD')
            keyAlias System.getenv('KEY_ALIAS')
            keyPassword System.getenv('KEY_PASSWORD')
        }
    }

    buildTypes {
        release {
            minifyEnabled false
            signingConfig signingConfigs.release
        }
    }

    compileOptions {
        sourceCompatibility JavaVersion.VERSION_1_8
        targetCompatibility JavaVersion.VERSION_1_8
    }
}

dependencies {
    implementation 'com.google.android.gms:play-services-auth:21.2.0'
}
APP_EOF
cat > app/src/main/AndroidManifest.xml <<'MANIFEST_EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />

    <application
        android:allowBackup="true"
        android:icon="@mipmap/ic_launcher"
        android:label="@string/app_name"
        android:supportsRtl="true"
        android:usesCleartextTraffic="false"
        android:theme="@style/SplashTheme">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:configChanges="orientation|screenSize|keyboardHidden|uiMode|smallestScreenSize|screenLayout|density|fontScale"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
MANIFEST_EOF


set -euo pipefail
A=app/src/main/assets
cp index.html firebase-config.js sw.js manifest.json offline.html "$A"/
cp icon-192.png icon-512.png maskable-512.png "$A"/
mkdir -p "$A/firebase-sdk"
for f in firebase-app-compat.js firebase-auth-compat.js firebase-firestore-compat.js; do
  curl -fsSL "https://www.gstatic.com/firebasejs/10.12.2/$f" -o "$A/firebase-sdk/$f"
done
cp icon-512.png app/src/main/res/mipmap-xxhdpi/ic_launcher.png
cp icon-192.png app/src/main/res/mipmap-xhdpi/ic_launcher.png
cp icon-192.png app/src/main/res/mipmap-hdpi/ic_launcher.png
python3 - <<'PY'
import json
BASE = 'https://www.gstatic.com/firebasejs/10.12.2/'
for name in ['index.html', 'sw.js']:
    p = 'app/src/main/assets/' + name
    s = open(p, encoding='utf-8').read()
    for k in ['firebase-app-compat.js', 'firebase-auth-compat.js', 'firebase-firestore-compat.js']:
        s = s.replace(BASE + k, './firebase-sdk/' + k)
        s = s.replace("'" + BASE + k + "'", "'./firebase-sdk/" + k + "'")
    if name == 'index.html':
        s = s.replace('<title>AKP - Omar Life Tracker</title>', '<title>Tracker Life</title>')
        s = s.replace("'AKP - Omar Life Tracker': 'متابع عمر اليومي',", "'Tracker Life': 'تراكر لايف',")
        s = s.replace("'Omar Life Tracker': 'متابع عمر اليومي',", "'Tracker Life': 'تراكر لايف',")
        s = s.replace("document.title = t('AKP - Omar Life Tracker');", "document.title = t('Tracker Life');")
        s = s.replace('<b>Omar Life Tracker</b>', '<b>Tracker Life</b>')
        s = s.replace('AKP_Backup_', 'TrackerLife_Backup_')
    open(p, 'w', encoding='utf-8').write(s)
m = json.load(open('app/src/main/assets/manifest.json', encoding='utf-8'))
m['name'] = 'Tracker Life'
m['short_name'] = 'Tracker Life'
json.dump(m, open('app/src/main/assets/manifest.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
print('assets bundled')
PY


set -uo pipefail
{
  echo "### Secret check"
  echo ""
  echo "| secret | characters |"
  echo "| --- | --- |"
  echo "| KEYSTORE_BASE64 | ${#KEYSTORE_BASE64} |"
  echo "| KEYSTORE_PASSWORD | ${#KEYSTORE_PASSWORD} |"
  echo "| KEY_ALIAS | ${#KEY_ALIAS} |"
  echo "| KEY_PASSWORD | ${#KEY_PASSWORD} |"
} >> "$GITHUB_STEP_SUMMARY"
if [ -z "${KEYSTORE_BASE64:-}" ]; then
  echo "KEYSTORE_BASE64 is empty" >> "$GITHUB_STEP_SUMMARY"
  echo "::error::KEYSTORE_BASE64 secret is empty"
  exit 1
fi
if printf '%s' "$KEYSTORE_BASE64" | base64 -d > keystore.jks 2>/tmp/b64err; then
  echo "decoded keystore: $(stat -c%s keystore.jks) bytes" >> "$GITHUB_STEP_SUMMARY"
else
  echo "base64 decode failed: $(cat /tmp/b64err)" >> "$GITHUB_STEP_SUMMARY"
  echo "::error::keystore secret is not valid base64"
  exit 1
fi
if keytool -list -keystore keystore.jks -storepass "$KEYSTORE_PASSWORD" -alias "$KEY_ALIAS" >>"$GITHUB_STEP_SUMMARY" 2>&1; then
  echo "keystore opens with the stored password and alias" >> "$GITHUB_STEP_SUMMARY"
else
  echo "::error::keystore does not open with the stored password and alias"
  exit 1
fi


gradle --no-daemon assembleRelease

set -euo pipefail
APK=app/build/outputs/apk/release/app-release.apk
ls -l "$APK"
BT=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
"$BT"/apksigner verify --print-certs "$APK" | grep -i 'SHA-1'
"$BT"/aapt2 dump badging "$APK" | head -2


# A public download that needs no signed-in GitHub session.
gh release create "build-${GITHUB_RUN_NUMBER}" \
  app/build/outputs/apk/release/app-release.apk \
  --title "Tracker Life build ${GITHUB_RUN_NUMBER}" \
  --notes "APK built from ${GITHUB_SHA}." \
  --latest
