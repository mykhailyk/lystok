#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: hide Settings entries that do nothing in the container (ro.koa3.container=1).
#  - Wi-Fi: Android shares the Kindle's network ("hostnet"); the Kindle owns Wi-Fi.
#  - VPN: netd changes to interfaces/routes are no-ops in hostnet mode, a VPN cannot come up.
#  - Screen timeout: the Kindle (powerd) decides when the device sleeps; Android follows it.
#  - Factory reset: there is no recovery in the container; delete data.img on the Kindle instead.
# Mobile network, data plan and airplane mode go away with ro.radio.noril=yes (koa3ct-apps-edits.sh),
# the screensaver entry with config_dreamsSupported=false (device overlay).
# Usage (inside the overlay, cwd = AOSP root): python3 koa3ct-settings-edits.py
import sys

S = "packages/apps/Settings/src/com/android/settings/"
C = 'android.os.SystemProperties.getBoolean("ro.koa3.container", false)'
EDITS = [
    (S + "wifi/WifiMasterSwitchPreferenceController.java",
     "    public boolean isAvailable() {\n        return true;\n    }\n",
     "    public boolean isAvailable() {\n        return !" + C + ";  // koa3ct: the Kindle owns Wi-Fi\n    }\n"),
    # a hidden preference is never bound: without this onStart() hands WifiEnabler a null switch
    # and the Network & internet page crashes (build 22, NPE in MasterSwitchController)
    (S + "wifi/WifiMasterSwitchPreferenceController.java",
     "    public void onStart() {\n        mWifiEnabler = new WifiEnabler(",
     "    public void onStart() {\n        if (mWifiPreference == null) return;  // koa3ct: entry hidden\n"
     "        mWifiEnabler = new WifiEnabler("),
    (S + "network/VpnPreferenceController.java",
     "    public boolean isAvailable() {\n        return !RestrictedLockUtils",
     "    public boolean isAvailable() {\n        if (" + C + ") return false;  // koa3ct: hostnet, no VPN\n"
     "        return !RestrictedLockUtils"),
    (S + "display/TimeoutPreferenceController.java",
     "    public boolean isAvailable() {\n        return true;\n    }\n",
     "    public boolean isAvailable() {\n        return !" + C + ";  // koa3ct: the Kindle decides sleep\n    }\n"),
    (S + "system/FactoryResetPreferenceController.java",
     "    public boolean isAvailable() {\n        return mUm.isAdminUser()",
     "    public boolean isAvailable() {\n        if (" + C + ") return false;  // koa3ct: no recovery\n"
     "        return mUm.isAdminUser()"),
]
for rel, old, new in EDITS:
    s = open(rel, encoding="utf-8").read()
    if new in s:
        print("already:", rel); continue
    if s.count(old) != 1:
        sys.exit("ERROR: anchor not found in " + rel)
    open(rel, "w", encoding="utf-8").write(s.replace(old, new)); print("patched:", rel)
