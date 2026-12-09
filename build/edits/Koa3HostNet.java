// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * koa3ct "hostnet": Android 8.1 runs in a container on the stock Kindle Oasis 3 kernel, which has no
 * network namespaces, so Android shares the Kindle's own network stack. It must never run DHCP or change
 * the interface (that would take the Kindle's Wi-Fi address away). The host launcher writes
 * /dev/koa3/hostnet before Android starts:
 *
 *   iface=wlan0
 *   dns=192.0.2.1
 *
 * EthernetNetworkFactory then tracks only that interface and registers a connected network with the
 * address and gateway the Kindle itself has (read from the kernel). netd's matching patches make every
 * interface / route / rule / iptables change a no-op (koa3ct-net-edits.py).
 * Adapted from VeraDroid's VdHostNet.java (GPL-3.0-or-later).
 */
package com.android.server.ethernet;

import android.net.IpPrefix;
import android.net.LinkAddress;
import android.net.LinkProperties;
import android.net.NetworkUtils;
import android.net.RouteInfo;
import android.os.SystemProperties;
import android.util.Log;

import java.io.BufferedReader;
import java.io.FileReader;
import java.io.IOException;

final class Koa3HostNet {
    private static final String TAG = "Koa3HostNet";
    private static final String FILE = "/dev/koa3/hostnet";

    private Koa3HostNet() {}

    static boolean enabled() {
        return "1".equals(SystemProperties.get("ro.koa3.container", "0"));
    }

    /** The Kindle interface to track, or null when hostnet mode is off. */
    static String iface() {
        if (!enabled()) return null;
        String[] v = read();
        return v[0] != null ? v[0] : "wlan0";
    }

    /** Link properties of {@code iface} as the Kindle has them now, or null without an IPv4 address. */
    static LinkProperties linkProperties(String iface) {
        if (!enabled() || iface == null) return null;
        String addr = kernelAddr(iface), gw = kernelGateway(iface);
        if (addr == null) return null;
        String[] v = read();
        try {
            LinkProperties lp = new LinkProperties();
            lp.setInterfaceName(iface);
            lp.addLinkAddress(new LinkAddress(addr));
            if (gw != null) {
                lp.addRoute(new RouteInfo((IpPrefix) null, NetworkUtils.numericToInetAddress(gw), iface));
            }
            String dns = v[1] != null ? v[1] : gw;
            if (dns != null) {
                for (String d : dns.split(",")) {
                    if (!d.isEmpty()) lp.addDnsServer(NetworkUtils.numericToInetAddress(d));
                }
            }
            Log.i(TAG, "using the Kindle's network as-is: " + lp);
            return lp;
        } catch (IllegalArgumentException e) {
            Log.e(TAG, "bad network data: " + e);
            return null;
        }
    }

    /** Waits until the Kindle has an address on {@code iface}; null only when interrupted. */
    static LinkProperties waitForKindle(String iface) {
        int n = 0;
        while (!Thread.currentThread().isInterrupted()) {
            LinkProperties lp = linkProperties(iface);
            if (lp != null) return lp;
            if (n++ % 20 == 0) Log.i(TAG, "waiting for the Kindle to configure " + iface + " (no DHCP from Android)");
            try {
                Thread.sleep(3000);
            } catch (InterruptedException e) {
                return null;
            }
        }
        return null;
    }

    private static String kernelAddr(String iface) {
        try {
            java.net.NetworkInterface ni = java.net.NetworkInterface.getByName(iface);
            if (ni == null) return null;
            for (java.net.InterfaceAddress ia : ni.getInterfaceAddresses()) {
                if (ia.getAddress() instanceof java.net.Inet4Address) {
                    return ia.getAddress().getHostAddress() + "/" + ia.getNetworkPrefixLength();
                }
            }
        } catch (Exception e) {
            Log.w(TAG, "kernel address of " + iface + ": " + e);
        }
        return null;
    }

    /** Default gateway on the interface from /proc/net/route (hex, little endian), or null. */
    private static String kernelGateway(String iface) {
        try (BufferedReader r = new BufferedReader(new FileReader("/proc/net/route"))) {
            String line;
            while ((line = r.readLine()) != null) {
                String[] f = line.trim().split("\\s+");
                if (f.length < 3 || !f[0].equals(iface) || !f[1].equals("00000000")) continue;
                long g = Long.parseLong(f[2], 16);
                if (g == 0) continue;
                return (g & 0xff) + "." + ((g >> 8) & 0xff) + "." + ((g >> 16) & 0xff) + "." + ((g >> 24) & 0xff);
            }
        } catch (IOException | NumberFormatException e) {
            Log.w(TAG, "kernel gateway of " + iface + ": " + e);
        }
        return null;
    }

    /** {iface, comma-separated dns}; entries are null when the host wrote nothing. */
    private static String[] read() {
        String iface = null;
        StringBuilder dns = new StringBuilder();
        try (BufferedReader r = new BufferedReader(new FileReader(FILE))) {
            String line;
            while ((line = r.readLine()) != null) {
                int eq = line.indexOf('=');
                if (eq <= 0) continue;
                String k = line.substring(0, eq).trim(), val = line.substring(eq + 1).trim();
                if (val.isEmpty()) continue;
                if (k.equals("iface")) iface = val;
                else if (k.equals("dns")) { if (dns.length() > 0) dns.append(','); dns.append(val); }
            }
        } catch (IOException e) {
            // no file: defaults
        }
        return new String[] { iface, dns.length() > 0 ? dns.toString() : null };
    }
}
