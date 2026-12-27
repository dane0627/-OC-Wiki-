package app.ocwiki.android;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.View;
import android.widget.TextView;
import androidx.browser.customtabs.CustomTabsCallback;
import androidx.browser.customtabs.CustomTabsIntent;
import androidx.browser.trusted.TrustedWebActivityIntentBuilder;
import com.google.androidbrowserhelper.trusted.TwaLauncher;

/** 자캐위키 사이트를 앱 화면으로 연다. 로그인과 문서는 휴대폰의 크롬에 저장된 것을 그대로 쓴다. */
public final class MainActivity extends Activity {
    private static final String TAG = "OCWikiLauncher";
    private static final String HOST = "oc-wiki-a4c.pages.dev";
    private static final Uri HOME = Uri.parse("https://" + HOST + "/?platform=android#home");
    private static final String OPENED = "opened";

    private final Handler handler = new Handler(Looper.getMainLooper());
    private TwaLauncher launcher;
    private boolean opening;
    private boolean opened;
    private int attempt;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        if (startAgainInOwnTask()) return;
        if (Build.VERSION.SDK_INT >= 29) getWindow().getDecorView().setForceDarkAllowed(false);
        setContentView(R.layout.launch);
        findViewById(R.id.retry).setOnClickListener(v -> open());
        findViewById(R.id.browser).setOnClickListener(v -> openInBrowser());
        if (state != null && state.getBoolean(OPENED)) finish();
        else handler.post(this::open);
    }

    /** 다른 앱 안에서 링크로 열렸을 때 자캐위키만의 창에서 다시 연다. */
    private boolean startAgainInOwnTask() {
        int flags = getIntent().getFlags();
        boolean own = (flags & Intent.FLAG_ACTIVITY_NEW_TASK) != 0;
        boolean document = (flags & Intent.FLAG_ACTIVITY_NEW_DOCUMENT) != 0;
        if (own && !document) return false;
        startActivity(new Intent(getIntent()).setFlags((flags | Intent.FLAG_ACTIVITY_NEW_TASK) & ~Intent.FLAG_ACTIVITY_NEW_DOCUMENT));
        finish();
        return true;
    }

    /** 자캐위키 주소만 열고, 그 밖의 주소는 첫 화면으로 보낸다. */
    private Uri target() {
        Uri u = getIntent().getData();
        if (u == null || !"https".equals(u.getScheme()) || !HOST.equals(u.getHost())) return HOME;
        return u.getQueryParameter("platform") == null ? u.buildUpon().appendQueryParameter("platform", "android").build() : u;
    }

    private void open() {
        if (opening || isFinishing() || isDestroyed()) return;
        final int mine = ++attempt;
        opening = true;
        show(0);
        release();
        try {
            launcher = new TwaLauncher(this);
            launcher.launch(
                    new TrustedWebActivityIntentBuilder(target()).setColorScheme(CustomTabsIntent.COLOR_SCHEME_LIGHT),
                    new CustomTabsCallback(), null,
                    () -> { if (attempt == mine) done(); },
                    (context, builder, provider, completion) -> { if (attempt == mine) openInBrowser(); });
            handler.postDelayed(() -> {
                if (attempt == mine && opening) { opening = false; attempt++; show(R.string.slow); }
            }, 10000);
        } catch (RuntimeException | LinkageError e) {
            Log.e(TAG, "TWA startup failed", e);
            openInBrowser();
        }
    }

    private void openInBrowser() {
        if (isFinishing() || isDestroyed()) return;
        attempt++;
        try {
            new CustomTabsIntent.Builder().setColorScheme(CustomTabsIntent.COLOR_SCHEME_LIGHT).build().launchUrl(this, target());
            done();
        } catch (RuntimeException | LinkageError e) {
            Log.w(TAG, "No browser", e);
            opening = false;
            show(R.string.no_browser);
        }
    }

    private void done() {
        opening = false;
        opened = true;
    }

    private void show(int message) {
        int visible = message == 0 ? View.INVISIBLE : View.VISIBLE;
        if (message != 0) ((TextView) findViewById(R.id.message)).setText(message);
        findViewById(R.id.message).setVisibility(visible);
        findViewById(R.id.retry).setVisibility(visible);
        findViewById(R.id.browser).setVisibility(visible);
    }

    private void release() {
        if (launcher == null) return;
        try { launcher.destroy(); } catch (RuntimeException e) { Log.w(TAG, "cleanup", e); }
        launcher = null;
    }

    /** 자캐위키를 닫고 돌아오면 빈 화면을 남기지 않고 앱도 닫는다. */
    @Override
    protected void onRestart() {
        super.onRestart();
        if (opened) finish();
    }

    @Override
    protected void onSaveInstanceState(Bundle out) {
        super.onSaveInstanceState(out);
        out.putBoolean(OPENED, opened);
    }

    @Override
    protected void onDestroy() {
        attempt++;
        handler.removeCallbacksAndMessages(null);
        release();
        super.onDestroy();
    }
}
