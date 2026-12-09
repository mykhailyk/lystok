// SPDX-License-Identifier: GPL-3.0-or-later
package org.koa3ct.kindle;

import android.app.Activity;
import android.app.AlertDialog;
import android.os.Bundle;
import android.os.PowerManager;
import android.widget.Toast;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;

/**
 * "Back to Kindle". Pause: writes /data/system/koa3ct.switch; the host launcher (koa3ct.sh) stops
 * every Android process and brings the Kindle UI back (~20 s); "Lystok: Start Android" in the Kindle
 * library resumes Android. Power off: Android shuts down and the launcher frees everything.
 */
public class BackToKindle extends Activity {
    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        new AlertDialog.Builder(this)
                .setTitle(R.string.app_name)
                .setMessage(getString(R.string.confirm) + "\n\n" + getString(R.string.about,
                        android.os.SystemProperties.get("ro.lystok.version", "dev")))
                .setPositiveButton(R.string.pause, (d, w) -> pause())
                .setNeutralButton(R.string.power_off, (d, w) -> {
                    PowerManager pm = getSystemService(PowerManager.class);
                    pm.shutdown(false, "koa3ct-back-to-kindle", false);
                })
                .setNegativeButton(R.string.no, (d, w) -> finish())
                .setOnCancelListener(d -> finish())
                .show();
    }

    private void pause() {
        try (FileOutputStream out = new FileOutputStream(new File("/data/system/koa3ct.switch"))) {
            out.write("pause\n".getBytes());
            Toast.makeText(this, R.string.pausing, Toast.LENGTH_LONG).show();
        } catch (IOException e) {
            Toast.makeText(this, e.toString(), Toast.LENGTH_LONG).show();
        }
        finish();
    }
}
