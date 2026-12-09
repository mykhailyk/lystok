// SPDX-License-Identifier: GPL-3.0-or-later
package org.koa3ct.kindle;

import android.graphics.drawable.Icon;
import android.provider.Settings;
import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

/**
 * Quick settings tile "Touch marks": switches Android's "show taps" (Settings.System.SHOW_TOUCHES).
 * On E-Ink a mark that flashes where the finger landed tells the user the tap was registered while
 * a slow app is still busy. This app runs as the system uid, so it may write the private setting.
 */
public class TouchMarksTile extends TileService {
    private boolean on() {
        return Settings.System.getInt(getContentResolver(), Settings.System.SHOW_TOUCHES, 0) != 0;
    }

    private void update() {
        final Tile tile = getQsTile();
        if (tile == null) return;
        tile.setIcon(Icon.createWithResource(this, R.drawable.ic_touch_marks));
        tile.setLabel(getString(R.string.touch_marks));
        tile.setState(on() ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE);
        tile.updateTile();
    }

    @Override
    public void onStartListening() {
        update();
    }

    @Override
    public void onClick() {
        Settings.System.putInt(getContentResolver(), Settings.System.SHOW_TOUCHES, on() ? 0 : 1);
        update();
    }
}
