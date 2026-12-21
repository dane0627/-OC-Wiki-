package app.ocwiki.android;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.Gravity;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import androidx.browser.customtabs.CustomTabsCallback;
import androidx.browser.customtabs.CustomTabsIntent;
import androidx.browser.trusted.TrustedWebActivityIntentBuilder;
import com.google.androidbrowserhelper.trusted.TwaLauncher;

public final class MainActivity extends Activity {
    private static final String TAG = "OCWikiLauncher";
    private static final Uri HOME = Uri.parse("https://oc-wiki-a4c.pages.dev/?platform=android#home");
    private final Handler handler = new Handler(Looper.getMainLooper());
    private TwaLauncher launcher;
    private TextView status;
    private Button retry;
    private boolean opening;
    private int generation;

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        if (android.os.Build.VERSION.SDK_INT >= 29) getWindow().getDecorView().setForceDarkAllowed(false);
        getWindow().setStatusBarColor(Color.BLACK);
        getWindow().setNavigationBarColor(Color.BLACK);
        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setGravity(Gravity.CENTER);
        content.setPadding(dp(28),dp(48),dp(28),dp(48));
        content.setBackgroundColor(Color.WHITE);
        ImageView logo = new ImageView(this);
        logo.setImageResource(R.drawable.ocwiki_icon);
        logo.setContentDescription("자캐위키");
        content.addView(logo,new LinearLayout.LayoutParams(dp(88),dp(88)));
        TextView title = new TextView(this);
        title.setText("자캐위키");
        title.setTextSize(26);
        title.setGravity(Gravity.CENTER);
        title.setTextColor(Color.rgb(20,25,24));
        content.addView(title,new LinearLayout.LayoutParams(-1,-2));
        status = new TextView(this);
        status.setGravity(Gravity.CENTER);
        status.setTextColor(Color.rgb(73,89,84));
        status.setTextSize(15);
        status.setPadding(0,dp(18),0,dp(22));
        status.setText("자캐위키에 연결할 준비가 되었습니다.");
        content.addView(status,new LinearLayout.LayoutParams(-1,-2));
        retry = new Button(this);
        retry.setText("자캐위키 열기");
        retry.setTextColor(Color.WHITE);
        retry.setBackgroundTintList(ColorStateList.valueOf(Color.rgb(23,110,94)));
        retry.setAllCaps(false);
        retry.setOnClickListener(v -> launchWiki());
        content.addView(retry,new LinearLayout.LayoutParams(-1,dp(54)));
        Button fallback = new Button(this);
        fallback.setText("브라우저에서 열기");
        fallback.setAllCaps(false);
        fallback.setOnClickListener(v -> { generation++; opening=false; releaseLauncher(); openCompatibleBrowser(); });
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1,dp(51));
        lp.topMargin=dp(8);
        content.addView(fallback,lp);
        setContentView(content);
        if (state == null) handler.post(this::launchWiki);
    }

    private void releaseLauncher() {
        if (launcher != null) {
            try { launcher.destroy(); }
            catch (RuntimeException e) { Log.w(TAG,"Browser service cleanup",e); }
            launcher=null;
        }
    }

    private void launchWiki() {
        if (opening || isFinishing() || isDestroyed()) return;
        final int attempt=++generation;
        opening=true;
        retry.setEnabled(false);
        status.setText("자캐위키에 연결하고 있습니다…");
        releaseLauncher();
        try {
            launcher=new TwaLauncher(this);
            launcher.launch(new TrustedWebActivityIntentBuilder(HOME).setColorScheme(CustomTabsIntent.COLOR_SCHEME_LIGHT),
                    new CustomTabsCallback(),null,
                    () -> {
                        if (generation==attempt) finishOpening("자캐위키가 열렸습니다. 다시 열려면 아래 버튼을 눌러 주세요.");
                    },
                    (context,builder,provider,completion) -> {
                        if (generation==attempt && !isFinishing() && !isDestroyed()) openCompatibleBrowser();
                    });
            handler.postDelayed(() -> {
                if(generation==attempt && opening && !isDestroyed()) {
                    opening=false;
                    generation++;
                    releaseLauncher();
                    retry.setEnabled(true);
                    status.setText("연결이 지연되고 있습니다. 다시 시도하거나 브라우저에서 열어 주세요.");
                }
            },10000);
        } catch (RuntimeException | LinkageError e) {
            Log.e(TAG,"TWA startup failed; trying compatible browser",e);
            releaseLauncher();
            openCompatibleBrowser();
        }
    }

    private void openCompatibleBrowser() {
        if (isFinishing() || isDestroyed()) return;
        try {
            new CustomTabsIntent.Builder().setColorScheme(CustomTabsIntent.COLOR_SCHEME_LIGHT).build().launchUrl(this, HOME);
            finishOpening("자캐위키가 열렸습니다.");
        } catch (RuntimeException | LinkageError first) {
            Log.w(TAG,"Custom tabs unavailable",first);
            try {
                startActivity(new Intent(Intent.ACTION_VIEW, HOME));
                finishOpening("브라우저에서 자캐위키를 열었습니다.");
            } catch (RuntimeException second) {
                Log.w(TAG,"No available browser",second);
                finishOpening("브라우저를 열 수 없습니다. Chrome 등 브라우저가 활성화되어 있는지 확인한 뒤 다시 시도해 주세요.");
            }
        }
    }

    private void finishOpening(String message) {
        opening=false;
        status.setText(message);
        retry.setEnabled(true);
    }

    @Override protected void onDestroy() {
        generation++;
        handler.removeCallbacksAndMessages(null);
        releaseLauncher();
        super.onDestroy();
    }
}
